-- Stage 3: listing edit data, public profiles, recommendations, offline-friendly pieces, billing emails.

-- Profile extras: cover photo and privacy settings.
alter table public.profiles
  add column cover_path text,
  add column show_university boolean not null default true,
  add column allow_recommendations boolean not null default true;

update storage.buckets set file_size_limit = 524288 where id = 'avatars';

create or replace view public.public_profiles as
  select id, username, full_name, bio, avatar_path, cover_path,
         case when show_university then college_id end as college_id,
         case when show_university then campus_id end as campus_id,
         seller_display_name, verification_status, created_at
  from public.profiles
  where profile_completed;
grant select on public.public_profiles to anon, authenticated;

-- Listings by owner in the search RPC (public profile listings tab).
drop function if exists public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int);
create or replace function public.search_listings(
  p_query text default null, p_category uuid default null, p_college uuid default null, p_campus uuid default null,
  p_min_price numeric default null, p_max_price numeric default null, p_condition text default null, p_type text default null,
  p_verified_only boolean default false, p_sort text default 'newest',
  p_lat double precision default null, p_lng double precision default null,
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20,
  p_owner uuid default null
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

  return query
  with raw as (
    select l.id, l.title, l.price, l.currency, l.negotiable, l.type, l.image_paths, l.thumb_paths, l.created_at,
           (pr.verification_status = 'verified') as seller_verified,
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
         k.seller_verified, k.is_favorite, k.distance_km, k.sk
  from keyed k
  where p_after_key is null or (k.sk, k.id) > (p_after_key, p_after_id)
  order by k.sk, k.id
  limit v_limit;
end $$;
grant execute on function public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid) to anon, authenticated;

-- Detail now carries ids so the owner can edit.
create or replace function public.get_listing_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  l public.listings;
  s public.profiles;
  v_uid uuid := auth.uid();
  avg_r numeric;
  cnt_r int;
begin
  select * into l from public.listings where id = p_id;
  if not found then return null; end if;
  if not (l.owner_id = v_uid or (l.status = 'active' and public.user_has_access(l.owner_id))) then
    return null;
  end if;
  select * into s from public.profiles where id = l.owner_id;
  select coalesce(avg(rating), 0), count(*) into avg_r, cnt_r from public.reviews where seller_id = l.owner_id;

  return jsonb_build_object(
    'id', l.id, 'type', l.type, 'title', l.title, 'description', l.description,
    'price', l.price, 'currency', l.currency, 'negotiable', l.negotiable,
    'condition', l.condition, 'pricing_model', l.pricing_model, 'quantity', l.quantity,
    'availability', l.availability, 'status', l.status, 'created_at', l.created_at,
    'latitude', l.latitude, 'longitude', l.longitude, 'location_label', l.location_label,
    'image_paths', l.image_paths, 'thumb_paths', l.thumb_paths,
    'category_id', l.category_id, 'subcategory_id', l.subcategory_id,
    'college_id', l.college_id, 'campus_id', l.campus_id,
    'category', (select name from public.categories where id = l.category_id),
    'subcategory', (select name from public.categories where id = l.subcategory_id),
    'college', (select name from public.colleges where id = l.college_id),
    'campus', (select name from public.campuses where id = l.campus_id),
    'is_owner', (l.owner_id = v_uid),
    'is_favorite', (v_uid is not null and exists (select 1 from public.favorites where user_id = v_uid and listing_id = l.id)),
    'seller', jsonb_build_object(
      'id', s.id, 'name', coalesce(s.seller_display_name, s.full_name), 'username', s.username,
      'avatar_path', s.avatar_path, 'verified', (s.verification_status = 'verified'),
      'joined', s.created_at, 'rating_avg', round(avg_r, 1), 'rating_count', cnt_r)
  );
end $$;

-- Reviews now include the reviewer id so names can link to profiles.
drop function if exists public.seller_reviews(uuid, timestamptz, int);
create or replace function public.seller_reviews(p_seller uuid, p_after timestamptz default null, p_limit int default 10)
returns table (id uuid, reviewer_id uuid, rating int, comment text, created_at timestamptz, reviewer_name text, reviewer_verified boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.reviewer_id, r.rating, r.comment, r.created_at, coalesce(p.full_name, p.username, 'Student'),
         (p.verification_status = 'verified')
  from public.reviews r join public.profiles p on p.id = r.reviewer_id
  where r.seller_id = p_seller and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 30);
$$;
grant execute on function public.seller_reviews(uuid, timestamptz, int) to anon, authenticated;

-- Recommendations ---------------------------------------------------------------------------
create table public.recommendations (
  recommender_id uuid not null references public.profiles(id) on delete cascade,
  recommended_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (recommender_id, recommended_id),
  check (recommender_id <> recommended_id)
);
create index recommendations_target_idx on public.recommendations (recommended_id, created_at desc);
alter table public.recommendations enable row level security;

create policy recommendations_insert on public.recommendations for insert to authenticated with check (recommender_id = auth.uid());
create policy recommendations_delete on public.recommendations for delete to authenticated using (recommender_id = auth.uid());
create policy recommendations_read_own on public.recommendations for select to authenticated
  using (recommender_id = auth.uid() or recommended_id = auth.uid());

-- Abuse limits: you can only recommend someone you have chatted with, the person must allow it,
-- and each account can add 20 per day.
create or replace function public.recommendation_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce((select allow_recommendations from public.profiles where id = new.recommended_id), false) then
    raise exception 'recommendations_disabled' using errcode = '23514';
  end if;
  if not exists (
    select 1 from public.conversations c
    where (c.buyer_id = new.recommender_id and c.seller_id = new.recommended_id)
       or (c.buyer_id = new.recommended_id and c.seller_id = new.recommender_id)
  ) then
    raise exception 'recommend_requires_contact' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('recommend:' || new.recommender_id::text, 20, 86400);
  return new;
end $$;
create trigger recommendations_guard before insert on public.recommendations
  for each row execute function public.recommendation_guard();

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
  select coalesce(avg(rating), 0), count(*) into avg_r, cnt_r from public.reviews where seller_id = p_user;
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
    'can_recommend', (v_uid is not null and not me and s.allow_recommendations and exists (
      select 1 from public.conversations c
      where (c.buyer_id = v_uid and c.seller_id = p_user) or (c.buyer_id = p_user and c.seller_id = v_uid))),
    'i_blocked', (v_uid is not null and exists (select 1 from public.user_blocks where blocker_id = v_uid and blocked_id = p_user))
  );
end $$;
grant execute on function public.public_profile(uuid) to anon, authenticated;

create or replace function public.profile_recommendations(p_user uuid, p_after timestamptz default null, p_limit int default 20)
returns table (user_id uuid, name text, username text, avatar_path text, verified boolean, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.recommender_id, coalesce(p.full_name, p.username, 'Student'), p.username, p.avatar_path,
         (p.verification_status = 'verified'), r.created_at
  from public.recommendations r join public.profiles p on p.id = r.recommender_id
  where r.recommended_id = p_user and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 50);
$$;
grant execute on function public.profile_recommendations(uuid, timestamptz, int) to anon, authenticated;

-- Billing emails ------------------------------------------------------------------------------
alter table public.notifications add column emailed_at timestamptz;
alter table public.notification_preferences add column email_billing boolean not null default true;

create or replace function public.pending_billing_emails()
returns table (id uuid, email text, title text, body text)
language sql stable security definer set search_path = public, auth as $$
  select n.id, u.email::text, n.title, n.body
  from public.notifications n
  join auth.users u on u.id = n.user_id
  left join public.notification_preferences p on p.user_id = n.user_id
  where n.type in ('reminder', 'billing') and n.emailed_at is null
    and n.created_at > now() - interval '3 days'
    and coalesce(p.billing, true) and coalesce(p.email_billing, true)
  order by n.created_at limit 200;
$$;
create or replace function public.mark_notifications_emailed(p_ids uuid[]) returns void
language sql security definer set search_path = public as $$
  update public.notifications set emailed_at = now() where id = any(p_ids);
$$;
revoke all on function public.pending_billing_emails() from public, anon, authenticated;
revoke all on function public.mark_notifications_emailed(uuid[]) from public, anon, authenticated;
grant execute on function public.pending_billing_emails() to service_role;
grant execute on function public.mark_notifications_emailed(uuid[]) to service_role;
