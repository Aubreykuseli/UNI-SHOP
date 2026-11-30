-- 0027: anyone signed in can review a seller and recommend a person.
-- There are no purchases in the app, so reviews no longer need a confirmed deal and neither reviews nor
-- recommendations need a chat first. Kept: no self reviews, linked-account and suspension checks, text
-- moderation, rate limits, and a person's own switch for turning recommendations off.

-- Recommendations ---------------------------------------------------------------------------------
create or replace function public.recommendation_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.recommender_id = new.recommended_id then
    raise exception 'self_action' using errcode = '23514';
  end if;
  if not coalesce((select allow_recommendations from public.profiles where id = new.recommended_id), false) then
    raise exception 'recommendations_disabled' using errcode = '23514';
  end if;
  if public.account_linked(new.recommender_id, new.recommended_id) then
    raise exception 'linked_account' using errcode = '23514';
  end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = new.recommender_id and b.blocked_id = new.recommended_id)
                or (b.blocker_id = new.recommended_id and b.blocked_id = new.recommender_id)) then
    raise exception 'blocked' using errcode = '42501';
  end if;
  perform public.rate_limit_hit('recommend:' || new.recommender_id::text, 20, 86400);
  return new;
end $$;

create or replace function public.public_profile(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  s public.profiles;
  v_uid uuid := auth.uid();
  avg_r numeric;
  cnt_r int;
  rec int;
  lst int;
  me boolean := (v_uid is not null and v_uid = p_user);
begin
  select * into s from public.profiles where id = p_user and profile_completed;
  if not found then return null; end if;
  select sr.average, sr.total into avg_r, cnt_r from public.seller_rating(p_user) sr;
  select count(*) into rec from public.recommendations where recommended_id = p_user;
  select count(*) into lst from public.listings l where l.owner_id = p_user and l.status = 'active' and public.user_has_access(p_user);

  return jsonb_build_object(
    'id', s.id,
    'name', case when s.role = 'seller' and s.seller_display_name is not null then s.seller_display_name else coalesce(s.full_name, s.username) end,
    'username', s.username, 'bio', s.bio, 'avatar_path', s.avatar_path, 'cover_path', s.cover_path,
    'verified', (s.verification_status = 'verified'), 'joined', s.created_at, 'is_seller', (s.role = 'seller'),
    'college', case when s.show_university or me then (select name from public.colleges where id = s.college_id) end,
    'campus', case when s.show_university or me then (select name from public.campuses where id = s.campus_id) end,
    'rating_avg', round(avg_r, 1), 'rating_count', cnt_r, 'recommend_count', rec, 'listing_count', lst,
    'is_me', me,
    'i_recommend', (v_uid is not null and exists (select 1 from public.recommendations where recommender_id = v_uid and recommended_id = p_user)),
    'allow_recommendations', s.allow_recommendations,
    'can_recommend', (v_uid is not null and not me and s.allow_recommendations and not public.account_linked(v_uid, p_user)),
    'i_blocked', (v_uid is not null and exists (select 1 from public.user_blocks where blocker_id = v_uid and blocked_id = p_user))
  );
end $$;
grant execute on function public.public_profile(uuid) to anon, authenticated;

-- Ratings: every published review counts the same whether or not a deal is attached. -----------------
create or replace function public.seller_rating(p_seller uuid) returns table (average numeric, total int)
language sql stable security definer set search_path = public as $$
  with r as (
    select rv.rating::numeric as rating,
           (case when extract(epoch from (rv.created_at - p.created_at)) / 86400 < 7 then 0.4
                 when extract(epoch from (rv.created_at - p.created_at)) / 86400 < 30 then 0.7
                 else 1.0 end)
           * (case when p.verification_status = 'verified' then 1.15 else 1.0 end) as w
    from public.reviews rv join public.profiles p on p.id = rv.reviewer_id
    where rv.seller_id = p_seller and rv.status = 'published'
  )
  select case when count(*) = 0 then 0::numeric
              else round((coalesce(sum(w * rating), 0) + 3 * 4.0) / (coalesce(sum(w), 0) + 3), 1) end,
         count(*)::int
  from r;
$$;

-- Reviews: written for a seller, no purchase needed. A deal can still be attached (and then shows
-- "Verified purchase"), but it is optional.
drop function if exists public.submit_review(uuid, int, text);
create or replace function public.submit_review(
  p_seller uuid, p_rating int, p_comment text default null, p_deal uuid default null, p_listing uuid default null
) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_status text := 'published';
  v_comment text := nullif(btrim(coalesce(p_comment, '')), '');
  v_listing uuid := null;
  v_deal uuid := null;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  if p_seller is null or not exists (select 1 from public.profiles where id = p_seller) then raise exception 'seller_not_found'; end if;
  if p_seller = v_uid then raise exception 'self_action'; end if;
  if p_rating is null or p_rating not between 1 and 5 then raise exception 'invalid_rating'; end if;
  if public.account_linked(v_uid, p_seller) then raise exception 'linked_account'; end if;
  if public.is_suspended(v_uid) then raise exception 'account_suspended'; end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = v_uid and b.blocked_id = p_seller) or (b.blocker_id = p_seller and b.blocked_id = v_uid)) then
    raise exception 'blocked';
  end if;

  if p_deal is not null then
    select d.id, d.listing_id into v_deal, v_listing from public.deals d
     where d.id = p_deal and d.buyer_id = v_uid and d.seller_id = p_seller and d.status = 'confirmed';
    if v_deal is null then raise exception 'review_requires_deal'; end if;
    if exists (select 1 from public.reviews where deal_id = v_deal) then raise exception 'already_reviewed'; end if;
  else
    if exists (select 1 from public.reviews where reviewer_id = v_uid and seller_id = p_seller and deal_id is null) then
      raise exception 'already_reviewed';
    end if;
    if p_listing is not null then
      select l.id into v_listing from public.listings l where l.id = p_listing and l.owner_id = p_seller;
    end if;
  end if;

  if (select count(*) from public.reviews where reviewer_id = v_uid and seller_id = p_seller) >= 3 then
    raise exception 'review_pair_limit';
  end if;
  if public.user_risk(v_uid) >= 50 then v_status := 'held'; end if;

  insert into public.reviews (seller_id, reviewer_id, listing_id, deal_id, rating, comment, status)
  values (p_seller, v_uid, v_listing, v_deal, p_rating, v_comment, v_status);
  return v_status;
end $$;
grant execute on function public.submit_review(uuid, int, text, uuid, uuid) to authenticated;
