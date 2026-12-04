-- 0037: put back the latest version of every function that 0011 overwrote.
-- Running 0011 again after later migrations replaces functions that 0012 to 0033 had improved (the feed function
-- returned 13 columns instead of 15, which broke search_listings). This file restores the newest version of each.
-- Safe to run more than once.

-- 0011 recreated the old 3 argument submit_review next to the current 5 argument one.
drop function if exists public.submit_review(uuid, int, text);
-- Same return shape, but the function is recreated cleanly below.
drop function if exists public.seller_reviews(uuid, timestamptz, int);

-- account_linked (from 0024_chat_fixes.sql)
create or replace function public.account_linked(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_a is not null and p_b is not null and p_a <> p_b
    and not exists (select 1 from public.link_check_exempt e where e.user_id in (p_a, p_b))
    and (
    exists (select 1 from public.user_devices x join public.user_devices y on y.device_hash = x.device_hash and y.user_id = p_b where x.user_id = p_a)
    or exists (
      select 1 from public.profiles a join public.profiles b on b.id = p_b
      where a.id = p_a and (
        (public.phone_key(a.phone) is not null and public.phone_key(a.phone) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp)))
        or (public.phone_key(a.seller_whatsapp) is not null and public.phone_key(a.seller_whatsapp) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp)))
      )
    )
  );
$$;

-- enforce_clean_text_cols (from 0017_fix_storage_and_reports.sql)
create or replace function public.enforce_clean_text_cols() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'reviews' then
    if not public.text_is_clean(new.comment) then
      raise exception 'content_not_allowed' using errcode = '23514';
    end if;
    perform public.rate_limit_hit('review:' || new.reviewer_id::text, 10, 86400);
  elsif tg_table_name = 'reports' then
    if not public.text_is_clean(new.details) then
      raise exception 'content_not_allowed' using errcode = '23514';
    end if;
    perform public.rate_limit_hit('report:' || new.reporter_id::text, 10, 86400);
  elsif tg_table_name = 'messages' then
    if not public.text_is_clean(new.body) then
      raise exception 'content_not_allowed' using errcode = '23514';
    end if;
  end if;
  return new;
end $$;

-- message_before_insert (from 0025_block_messaging.sql)
create or replace function public.message_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if exists (
    select 1 from public.conversations c
    join public.user_blocks b
      on (b.blocker_id = c.buyer_id and b.blocked_id = c.seller_id)
      or (b.blocker_id = c.seller_id and b.blocked_id = c.buyer_id)
    where c.id = new.conversation_id
  ) then
    raise exception 'blocked' using errcode = '42501';
  end if;
  if not public.text_is_clean(new.body) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  if public.is_suspended(new.sender_id) then raise exception 'account_suspended'; end if;
  if (new.image_path is not null and split_part(new.image_path, '/', 1) <> new.conversation_id::text)
     or (new.file_path is not null and split_part(new.file_path, '/', 1) <> new.conversation_id::text) then
    raise exception 'invalid_attachment' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('msg:' || new.sender_id::text, 30, 60);
  new.delivered_at := null;
  new.read_at := null;
  new.payment_warning := coalesce(new.body ~* '(advance|deposit|up-?front|pay (me )?first|send (me )?(the )?(money|cash|payment) (first|now|before)|western union|before (you )?(see|meet|collect))', false);
  if new.payment_warning then
    select count(*) into n from public.messages m
     where m.sender_id = new.sender_id and m.payment_warning and m.created_at > now() - interval '24 hours';
    if n >= 2 then
      perform public.raise_flag(new.sender_id, 'payment_pressure', 20, 'Repeated advance payment requests in chat', jsonb_build_object('conversation', new.conversation_id));
    end if;
  end if;
  return new;
end $$;

-- protect_profile_columns (from 0033_fix_verification_submit.sql)
create or replace function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
  if coalesce(auth.jwt() ->> 'role', '') = 'authenticated'
     and current_user in ('authenticated', 'anon') then
    if new.verification_status is distinct from old.verification_status
       or new.trial_ends_at is distinct from old.trial_ends_at
       or new.suspended_until is distinct from old.suspended_until
       or new.id is distinct from old.id then
      raise exception 'protected_column' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

-- user_has_access (from 0013_free_listings.sql)
create or replace function public.user_has_access(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select not coalesce((select suspended_until > now() from public.profiles where id = uid), false)
     and (public.has_paid_plan(uid)
          or not exists (select 1 from public.listings l where l.owner_id = uid and l.status = 'active' offset 4));
$$;

-- seller_rating (from 0027_open_reviews_recommendations.sql)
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

-- seller_reviews (from 0012_finish_trust.sql)
create or replace function public.seller_reviews(p_seller uuid, p_after timestamptz default null, p_limit int default 10)
returns table (id uuid, reviewer_id uuid, rating int, comment text, created_at timestamptz, reviewer_name text, reviewer_verified boolean, verified_purchase boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.reviewer_id, r.rating, r.comment, r.created_at, coalesce(p.full_name, p.username, 'Student'),
         (p.verification_status = 'verified'), (r.deal_id is not null)
  from public.reviews r join public.profiles p on p.id = r.reviewer_id
  where r.seller_id = p_seller and r.status = 'published' and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 30);
$$;

-- public_profile (from 0027_open_reviews_recommendations.sql)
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

-- recommendation_guard (from 0027_open_reviews_recommendations.sql)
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

-- register_device (from 0012_finish_trust.sql)
create or replace function public.register_device(p_device text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  h text;
  o record;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  if p_device is null or char_length(p_device) not between 16 and 128 then raise exception 'invalid_device'; end if;
  perform public.rate_limit_hit('device:' || v_uid::text, 20, 86400);
  h := encode(sha256(convert_to(p_device, 'utf8')), 'hex');
  insert into public.user_devices (user_id, device_hash) values (v_uid, h)
  on conflict (user_id, device_hash) do update set last_seen = now();
  for o in select distinct user_id from public.user_devices where device_hash = h and user_id <> v_uid limit 10 loop
    perform public.raise_flag(v_uid, 'linked_account', 15, 'Shares a device with another account', jsonb_build_object('other', o.user_id));
    perform public.raise_flag(o.user_id, 'linked_account', 15, 'Shares a device with another account', jsonb_build_object('other', v_uid));
    perform public.purge_linked_activity(v_uid, o.user_id);
  end loop;
end $$;

-- run_abuse_scan (from 0012_finish_trust.sql)
create or replace function public.run_abuse_scan() returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  -- Accounts that used up a daily cap on contact reveals, new chats or posting.
  for r in
    select split_part(key, ':', 1) as kind, split_part(key, ':', 2) as uid, hits
    from public.rate_limits
    where bucket > now() - interval '1 day'
      and split_part(key, ':', 1) in ('contact', 'newchat', 'post')
      and split_part(key, ':', 2) ~ '^[0-9a-f-]{36}$'
      and hits >= case split_part(key, ':', 1) when 'contact' then 40 when 'newchat' then 30 else 20 end
  loop
    perform public.raise_flag(r.uid::uuid,
      case r.kind when 'contact' then 'contact_scraping' when 'newchat' then 'chat_spam' else 'listing_spam' end,
      25, 'Reached the daily limit', jsonb_build_object('hits', r.hits));
  end loop;
  -- Listings or people reported by several different users in a day.
  for r in
    select coalesce(l.owner_id, case when rp.target_type = 'user' then rp.target_id end) as uid, count(distinct rp.reporter_id) as n
    from public.reports rp left join public.listings l on rp.target_type = 'listing' and l.id = rp.target_id
    where rp.created_at > now() - interval '1 day' and rp.target_type in ('listing', 'user')
    group by 1 having count(distinct rp.reporter_id) >= 3
  loop
    perform public.raise_flag(r.uid, 'reported_often', 25, 'Reported by several people in 24 hours', jsonb_build_object('reporters', r.n));
  end loop;
  -- Accounts sharing a phone or WhatsApp number.
  for r in
    select a.id as a, b.id as b from public.profiles a join public.profiles b on a.id < b.id
    where public.phone_key(a.phone) is not null
      and public.phone_key(a.phone) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp))
    limit 200
  loop
    perform public.raise_flag(r.a, 'linked_account', 15, 'Shares a phone number with another account', jsonb_build_object('other', r.b));
    perform public.raise_flag(r.b, 'linked_account', 15, 'Shares a phone number with another account', jsonb_build_object('other', r.a));
    perform public.purge_linked_activity(r.a, r.b);
  end loop;
end $$;

-- moderate_issue_strike (from 0012_finish_trust.sql)
create or replace function public.moderate_issue_strike(p_user uuid, p_level text, p_reason text, p_days int default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare s uuid;
begin
  if p_level not in ('warning', 'content_removed', 'suspension') then raise exception 'invalid_level'; end if;
  insert into public.strikes (user_id, level, reason, issued_by, expires_at)
  values (p_user, p_level, p_reason, auth.uid(), case when p_days is null then null else now() + make_interval(days => p_days) end)
  returning id into s;
  if p_level = 'suspension' then
    update public.profiles set suspended_until = coalesce(now() + make_interval(days => p_days), 'infinity'::timestamptz) where id = p_user;
  end if;
  update public.risk_flags set status = 'actioned', reviewed_at = now(), updated_at = now() where user_id = p_user and status in ('open', 'reviewing');
  perform public.notify_user(p_user,
    case p_level when 'warning' then 'Warning on your account' when 'content_removed' then 'Content removed' else 'Account suspended' end,
    p_reason || ' You can appeal from your account.', jsonb_build_object('route', 'standing', 'kind', 'strike', 'strike_id', s), 'strike:' || s::text);
  perform public.audit_event(auth.uid(), 'strike_' || p_level, 'profile', p_user::text, jsonb_build_object('strike', s, 'reason', p_reason, 'days', p_days));
  return s;
end $$;

-- moderate_decide_appeal (from 0012_finish_trust.sql)
create or replace function public.moderate_decide_appeal(p_strike uuid, p_overturn boolean) returns void
language plpgsql security definer set search_path = public as $$
declare s public.strikes;
begin
  select * into s from public.strikes where id = p_strike and appeal_status = 'submitted';
  if not found then raise exception 'appeal_not_found'; end if;
  update public.strikes set appeal_status = case when p_overturn then 'overturned' else 'upheld' end, decided_at = now() where id = s.id;
  if p_overturn and s.level = 'suspension' then
    update public.profiles set suspended_until = null where id = s.user_id;
  end if;
  perform public.notify_user(s.user_id, 'Appeal decided', case when p_overturn then 'Your appeal was accepted.' else 'Your appeal was reviewed and the decision stands.' end,
    jsonb_build_object('route', 'standing', 'kind', 'strike', 'strike_id', s.id), 'appeal:' || s.id::text);
  perform public.audit_event(auth.uid(), 'appeal_decided', 'strike', s.id::text, jsonb_build_object('overturned', p_overturn));
end $$;

-- search_listings_core (from 0032_scale_performance.sql)
create or replace function public.search_listings_core(
  p_query text default null, p_category uuid default null, p_college uuid default null, p_campus uuid default null,
  p_min_price numeric default null, p_max_price numeric default null, p_condition text default null, p_type text default null,
  p_verified_only boolean default false, p_sort text default 'newest',
  p_lat double precision default null, p_lng double precision default null,
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20,
  p_owner uuid default null,
  p_negotiable boolean default false, p_posted_within int default null
) returns setof public.listing_card
language plpgsql stable security definer set search_path = public as $$
declare
  v_sort text := case when p_sort in ('newest', 'price_asc', 'price_desc', 'popular', 'nearest') then p_sort else 'newest' end;
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_like text;
  v_limit int := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_uid uuid := auth.uid();
begin
  if v_sort = 'nearest' and (p_lat is null or p_lng is null) then v_sort := 'newest'; end if;
  if v_q is not null then
    v_like := '%' || replace(replace(replace(v_q, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  end if;

  -- Fast path for the main feed (newest first). The ordering is on the plain created_at column, so the
  -- database walks the index from the newest listing and stops after one page, instead of scoring every
  -- live listing on every request. The result and the paging keys are identical to the general path below.
  if v_sort = 'newest' then
    return query
  with raw as (
    select l.id, l.title, l.price, l.currency, l.negotiable, l.type, l.image_paths, l.thumb_paths, l.created_at,
           (pr.verification_status = 'verified') as seller_verified,
           coalesce(nullif(pr.seller_display_name, ''), pr.full_name, pr.username) as seller_name,
           pr.avatar_path as seller_avatar,
           (v_uid is not null and exists (select 1 from public.favorites f where f.user_id = v_uid and f.listing_id = l.id)) as is_favorite,
           case when p_lat is not null and p_lng is not null and l.latitude is not null then
             6371 * 2 * asin(sqrt(least(1, power(sin(radians(l.latitude - p_lat) / 2), 2)
               + cos(radians(p_lat)) * cos(radians(l.latitude)) * power(sin(radians(l.longitude - p_lng) / 2), 2))))
           end as distance_km,
           coalesce(c.views, 0) + 4 * coalesce(c.favorites, 0) + 6 * coalesce(c.contacts, 0) as popularity
    from public.listings l
    join public.profiles pr on pr.id = l.owner_id
    left join public.listing_counters c on c.listing_id = l.id
    where l.status = 'active'
      and (p_after_key is null or l.created_at <= to_timestamp(-p_after_key) + interval '2 microseconds')
      and public.user_has_access(l.owner_id)
      and (p_category is null or l.category_id = p_category or l.subcategory_id = p_category)
      and (p_college is null or l.college_id = p_college)
      and (p_campus is null or l.campus_id = p_campus)
      and (p_min_price is null or l.price >= p_min_price)
      and (p_max_price is null or l.price <= p_max_price)
      and (p_condition is null or l.condition = p_condition)
      and (p_type is null or l.type = p_type)
      and (p_owner is null or l.owner_id = p_owner)
      and (auth.uid() is null or not exists (
            select 1 from public.user_blocks ub
            where (ub.blocker_id = auth.uid() and ub.blocked_id = l.owner_id)
               or (ub.blocker_id = l.owner_id and ub.blocked_id = auth.uid())))
      and (not coalesce(p_negotiable, false) or l.negotiable)
      and (p_posted_within is null or l.created_at >= now() - make_interval(days => least(greatest(p_posted_within, 1), 365)))
      and (not coalesce(p_verified_only, false) or pr.verification_status = 'verified')
      and (v_q is null
           or l.title ilike v_like escape '\'
           or l.title % v_q
           or word_similarity(v_q, l.title) > 0.4
           or to_tsvector('simple', l.title || ' ' || coalesce(l.description, '')) @@ plainto_tsquery('simple', v_q))
  ), keyed as (
    select raw.*,
      case v_sort
        when 'newest' then -(extract(epoch from raw.created_at))::double precision
        when 'price_asc' then coalesce(raw.price, 1e12)::double precision
        when 'price_desc' then -(coalesce(raw.price, -1))::double precision
        when 'popular' then -(raw.popularity)::double precision
        else coalesce(raw.distance_km, 1e9)
      end as sk
    from raw
  )
  select k.id, k.title, k.price, k.currency, k.negotiable, k.type, k.image_paths, k.thumb_paths, k.created_at,
         k.seller_verified, k.is_favorite, k.distance_km, k.sk, k.seller_name, k.seller_avatar
  from keyed k
  where p_after_key is null or (k.sk, k.id) > (p_after_key, p_after_id)
  order by k.created_at desc, k.id
  limit v_limit;
    return;
  end if;

  return query
  with raw as (
    select l.id, l.title, l.price, l.currency, l.negotiable, l.type, l.image_paths, l.thumb_paths, l.created_at,
           (pr.verification_status = 'verified') as seller_verified,
           coalesce(nullif(pr.seller_display_name, ''), pr.full_name, pr.username) as seller_name,
           pr.avatar_path as seller_avatar,
           (v_uid is not null and exists (select 1 from public.favorites f where f.user_id = v_uid and f.listing_id = l.id)) as is_favorite,
           case when p_lat is not null and p_lng is not null and l.latitude is not null then
             6371 * 2 * asin(sqrt(least(1, power(sin(radians(l.latitude - p_lat) / 2), 2)
               + cos(radians(p_lat)) * cos(radians(l.latitude)) * power(sin(radians(l.longitude - p_lng) / 2), 2))))
           end as distance_km,
           coalesce(c.views, 0) + 4 * coalesce(c.favorites, 0) + 6 * coalesce(c.contacts, 0) as popularity
    from public.listings l
    join public.profiles pr on pr.id = l.owner_id
    left join public.listing_counters c on c.listing_id = l.id
    where l.status = 'active'
      and public.user_has_access(l.owner_id)
      and (p_category is null or l.category_id = p_category or l.subcategory_id = p_category)
      and (p_college is null or l.college_id = p_college)
      and (p_campus is null or l.campus_id = p_campus)
      and (p_min_price is null or l.price >= p_min_price)
      and (p_max_price is null or l.price <= p_max_price)
      and (p_condition is null or l.condition = p_condition)
      and (p_type is null or l.type = p_type)
      and (p_owner is null or l.owner_id = p_owner)
      and (auth.uid() is null or not exists (
            select 1 from public.user_blocks ub
            where (ub.blocker_id = auth.uid() and ub.blocked_id = l.owner_id)
               or (ub.blocker_id = l.owner_id and ub.blocked_id = auth.uid())))
      and (not coalesce(p_negotiable, false) or l.negotiable)
      and (p_posted_within is null or l.created_at >= now() - make_interval(days => least(greatest(p_posted_within, 1), 365)))
      and (not coalesce(p_verified_only, false) or pr.verification_status = 'verified')
      and (v_q is null
           or l.title ilike v_like escape '\'
           or l.title % v_q
           or word_similarity(v_q, l.title) > 0.4
           or to_tsvector('simple', l.title || ' ' || coalesce(l.description, '')) @@ plainto_tsquery('simple', v_q))
  ), keyed as (
    select raw.*,
      case v_sort
        when 'newest' then -(extract(epoch from raw.created_at))::double precision
        when 'price_asc' then coalesce(raw.price, 1e12)::double precision
        when 'price_desc' then -(coalesce(raw.price, -1))::double precision
        when 'popular' then -(raw.popularity)::double precision
        else coalesce(raw.distance_km, 1e9)
      end as sk
    from raw
  )
  select k.id, k.title, k.price, k.currency, k.negotiable, k.type, k.image_paths, k.thumb_paths, k.created_at,
         k.seller_verified, k.is_favorite, k.distance_km, k.sk, k.seller_name, k.seller_avatar
  from keyed k
  where p_after_key is null or (k.sk, k.id) > (p_after_key, p_after_id)
  order by k.sk, k.id
  limit v_limit;
end $$;

grant execute on function public.seller_reviews(uuid, timestamptz, int) to anon, authenticated;
grant execute on function public.public_profile(uuid) to anon, authenticated;
grant execute on function public.submit_review(uuid, int, text, uuid, uuid) to authenticated;
grant execute on function public.register_device(text) to authenticated;
grant execute on function public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid, boolean, int) to anon, authenticated;

-- Internal functions stay out of the API.
revoke all on function public.search_listings_core(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid, boolean, int) from public, anon, authenticated;
revoke all on function public.seller_rating(uuid) from public, anon, authenticated;
revoke all on function public.run_abuse_scan() from public, anon, authenticated;
revoke all on function public.account_linked(uuid, uuid) from public, anon, authenticated;
revoke all on function public.moderate_issue_strike(uuid, text, text, int) from public, anon, authenticated;
revoke all on function public.moderate_decide_appeal(uuid, boolean) from public, anon, authenticated;

notify pgrst, 'reload schema';
