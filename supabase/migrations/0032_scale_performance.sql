-- 0032: performance for thousands of people online at the same time.
--
-- 1. Live updates: conversations join the realtime publication (the app now watches only MY conversations
--    instead of every message in the app).
-- 2. The main feed (newest first) walks an index and stops after one page, instead of scoring every live
--    listing on each request.
-- 3. Category / type counts, the home carousel and top sellers are computed once (counts every minute, the
--    other two cached for a minute) instead of once per person per screen.
-- 4. Presence pings skip redundant writes and no longer write a rate-limit row each time.
-- Safe to run more than once.

-- 1. Realtime -------------------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table public.conversations;
    exception
      when duplicate_object then null;
      when undefined_table then null;
    end;
  end if;
end $$;

-- 2. Feed -----------------------------------------------------------------------------------------
-- Same order as the feed query (newest first, then id) so one index serves it, limited to live listings.
create index if not exists listings_feed_fast_idx on public.listings (created_at desc, id) where status = 'active';
-- "Is this owner within the free limit?" is asked for every listing shown.
create index if not exists listings_owner_active_idx on public.listings (owner_id) where status = 'active';
-- Active plan lookups.
create index if not exists subscriptions_user_active_idx on public.subscriptions (user_id, current_period_end) where status = 'active';

-- The feed function, with the fast path added at the top (everything else is unchanged).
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

-- 3a. Counts ---------------------------------------------------------------------------------------
-- What a buyer can see, per college / category / type. Rebuilt about once a minute (pg_cron when it is
-- installed, otherwise by the first request after two minutes), then every screen just reads it.
create table if not exists public.listing_counts (
  college_id uuid, category_id uuid, subcategory_id uuid, type text, n int not null
);
create index if not exists listing_counts_idx on public.listing_counts (college_id, category_id);
create table if not exists public.listing_counts_meta (id boolean primary key default true check (id), refreshed_at timestamptz not null default 'epoch');
insert into public.listing_counts_meta (id) values (true) on conflict do nothing;
alter table public.listing_counts enable row level security;
alter table public.listing_counts_meta enable row level security;
revoke all on public.listing_counts, public.listing_counts_meta from anon, authenticated;

create or replace function public.refresh_listing_counts() returns void
language plpgsql security definer set search_path = public as $$
begin
  if not pg_try_advisory_xact_lock(hashtext('refresh_listing_counts')) then return; end if;
  delete from public.listing_counts;
  insert into public.listing_counts (college_id, category_id, subcategory_id, type, n)
  select l.college_id, l.category_id, l.subcategory_id, l.type, count(*)::int
  from public.listings l
  where l.status = 'active' and public.user_has_access(l.owner_id)
  group by l.college_id, l.category_id, l.subcategory_id, l.type;
  update public.listing_counts_meta set refreshed_at = now();
end $$;
revoke all on function public.refresh_listing_counts() from public, anon, authenticated;

create or replace function public.ensure_listing_counts() returns void
language plpgsql security definer set search_path = public as $$
begin
  if (select refreshed_at from public.listing_counts_meta) < now() - interval '2 minutes' then
    perform public.refresh_listing_counts();
  end if;
end $$;
revoke all on function public.ensure_listing_counts() from public, anon, authenticated;

drop function if exists public.category_listing_counts(uuid);
create or replace function public.category_listing_counts(p_college uuid default null)
returns table (category_id uuid, products int, services int)
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.ensure_listing_counts();
  return query
  select c.category_id,
         (sum(c.n) filter (where c.type = 'product'))::int,
         (sum(c.n) filter (where c.type = 'service'))::int
  from public.listing_counts c
  where c.category_id is not null and (p_college is null or c.college_id = p_college)
  group by c.category_id;
end $$;
grant execute on function public.category_listing_counts(uuid) to anon, authenticated;

drop function if exists public.listing_type_totals(uuid, uuid);
create or replace function public.listing_type_totals(p_college uuid default null, p_category uuid default null)
returns table (products int, services int)
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.ensure_listing_counts();
  return query
  select coalesce(sum(c.n) filter (where c.type = 'product'), 0)::int,
         coalesce(sum(c.n) filter (where c.type = 'service'), 0)::int
  from public.listing_counts c
  where (p_college is null or c.college_id = p_college)
    and (p_category is null or c.category_id = p_category or c.subcategory_id = p_category);
end $$;
grant execute on function public.listing_type_totals(uuid, uuid) to anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('refresh-listing-counts', '* * * * *', $job$ select public.refresh_listing_counts() $job$);
  end if;
end $$;
select public.refresh_listing_counts();

-- 3b. Home carousel, cached for a minute -------------------------------------------------------------
-- The ranking is the same for everyone. What differs per person (people they blocked, their own hearts) is
-- applied when reading, so the cache never shows one person's data to another.
create table if not exists public.hero_cache (key text primary key, built_at timestamptz not null, items jsonb not null);
alter table public.hero_cache enable row level security;
revoke all on public.hero_cache from anon, authenticated;

create or replace function public.hero_listings(
  p_college uuid default null,
  p_category uuid default null,
  p_limit int default 20
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_key text := coalesce(p_college::text, 'all') || ':' || coalesce(p_category::text, 'all');
  v_items jsonb;
  v_built timestamptz;
begin
  select h.items, h.built_at into v_items, v_built from public.hero_cache h where h.key = v_key;
  if v_items is null or v_built < now() - interval '60 seconds' then
    -- One person rebuilds; everyone else keeps reading the previous copy meanwhile.
    if v_items is null or pg_try_advisory_xact_lock(hashtext('hero:' || v_key)) then
      select coalesce(jsonb_agg(x.j order by x.sk, x.sid), '[]'::jsonb) into v_items
      from (
        select s.sort_key as sk, s.id as sid,
               to_jsonb(s) || jsonb_build_object(
                 'seller_name', coalesce(pr.seller_display_name, pr.full_name),
                 'campus', coalesce(ca.name, co.name)) as j
        from public.search_listings(p_college => p_college, p_category => p_category, p_sort => 'popular', p_limit => 50) s
        join public.listings l on l.id = s.id
        join public.profiles pr on pr.id = l.owner_id
        left join public.campuses ca on ca.id = l.campus_id
        left join public.colleges co on co.id = l.college_id
        where cardinality(s.image_paths) > 0
        order by s.sort_key, s.id
        limit 50
      ) x;
      insert into public.hero_cache (key, built_at, items) values (v_key, now(), v_items)
      on conflict (key) do update set built_at = excluded.built_at, items = excluded.items;
    end if;
  end if;

  return coalesce((
    select jsonb_agg(y.e order by y.ord)
    from (
      select t.e || jsonb_build_object('is_favorite',
               v_uid is not null and exists (select 1 from public.favorites f where f.user_id = v_uid and f.listing_id = l.id)) as e,
             t.ord
      from jsonb_array_elements(v_items) with ordinality t(e, ord)
      join public.listings l on l.id = (t.e ->> 'id')::uuid and l.status = 'active'
      where v_uid is null or not exists (
        select 1 from public.user_blocks ub
        where (ub.blocker_id = v_uid and ub.blocked_id = l.owner_id) or (ub.blocker_id = l.owner_id and ub.blocked_id = v_uid))
      order by t.ord
      limit least(greatest(coalesce(p_limit, 20), 1), 50)
    ) y
  ), '[]'::jsonb);
end $$;
grant execute on function public.hero_listings(uuid, uuid, int) to anon, authenticated;

-- 3c. Top sellers, cached for a minute --------------------------------------------------------------
create table if not exists public.top_sellers_cache (key text primary key, built_at timestamptz not null, items jsonb not null);
alter table public.top_sellers_cache enable row level security;
revoke all on public.top_sellers_cache from anon, authenticated;

create or replace function public.top_sellers_build(p_college uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare res jsonb;
begin
  with live as (
    select l.owner_id, count(*)::int as lst
    from public.listings l
    where l.status = 'active' and (p_college is null or l.college_id = p_college)
    group by l.owner_id
  ), cand as (
    select pr.id,
           coalesce(pr.seller_display_name, pr.full_name) as name,
           pr.avatar_path,
           (pr.verification_status = 'verified') as verified,
           live.lst
    from live
    join public.profiles pr on pr.id = live.owner_id
    where pr.role = 'seller' and pr.profile_completed
      and public.user_has_access(pr.id)
    order by (pr.verification_status = 'verified') desc, live.lst desc, pr.id
    limit 80
  ), scored as (
    select c.*, sr.average as avg, sr.total as cnt,
           (case when sr.total = 0 then 0 else sr.average * least(sr.total, 10) end) as score
    from cand c
    cross join lateral public.seller_rating(c.id) sr
  ), ranked as (
    select s.*, row_number() over (order by s.verified desc, s.score desc, s.lst desc, s.id) as rn
    from scored s
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', r.id, 'name', r.name, 'avatar_path', r.avatar_path, 'verified', r.verified,
           'rating_avg', r.avg, 'rating_count', r.cnt, 'listing_count', r.lst) order by r.rn), '[]'::jsonb)
  into res
  from ranked r
  where r.rn <= 40;
  return res;
end $$;
revoke all on function public.top_sellers_build(uuid) from public, anon, authenticated;

create or replace function public.top_sellers(p_college uuid default null, p_limit int default 10) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_limit int := least(greatest(coalesce(p_limit, 10), 1), 20);
  v_key text := coalesce(p_college::text, 'all');
  v_items jsonb;
  v_built timestamptz;
begin
  select c.items, c.built_at into v_items, v_built from public.top_sellers_cache c where c.key = v_key;
  if v_items is null or v_built < now() - interval '60 seconds' then
    if v_items is null or pg_try_advisory_xact_lock(hashtext('top_sellers:' || v_key)) then
      v_items := public.top_sellers_build(p_college);
      insert into public.top_sellers_cache (key, built_at, items) values (v_key, now(), v_items)
      on conflict (key) do update set built_at = excluded.built_at, items = excluded.items;
    end if;
  end if;

  -- People I blocked, or who blocked me, are left out when reading (the cache is the same for everyone).
  return coalesce((
    select jsonb_agg(y.e order by y.ord)
    from (
      select t.e, t.ord
      from jsonb_array_elements(v_items) with ordinality t(e, ord)
      where v_uid is null or not exists (
        select 1 from public.user_blocks ub
        where (ub.blocker_id = v_uid and ub.blocked_id = (t.e ->> 'id')::uuid)
           or (ub.blocker_id = (t.e ->> 'id')::uuid and ub.blocked_id = v_uid))
      order by t.ord
      limit v_limit
    ) y
  ), '[]'::jsonb);
end $$;
grant execute on function public.top_sellers(uuid, int) to anon, authenticated;

-- 4. Presence ---------------------------------------------------------------------------------------
-- The app pings every 90 seconds. A ping that changes nothing important writes nothing, and the extra
-- rate-limit row per ping is gone (the app cannot ping faster than its timer, and the write is skipped).
create or replace function public.presence_ping(p_online boolean default true) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  insert into public.user_presence (user_id, online, last_seen_at)
  values (auth.uid(), coalesce(p_online, true), now())
  on conflict (user_id) do update set online = excluded.online, last_seen_at = excluded.last_seen_at
  where public.user_presence.online is distinct from excluded.online
     or public.user_presence.last_seen_at < now() - interval '30 seconds';
end $$;
grant execute on function public.presence_ping(boolean) to authenticated;
