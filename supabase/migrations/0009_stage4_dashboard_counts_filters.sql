-- Stage 4: category counters, premium listing filters and the seller dashboard.

-- Counters for the category chips and the Categories screen -------------------------------------
-- Products and services per top level category, for what a buyer can actually see
-- (active listings of owners whose plan or trial is still running).
create or replace function public.category_listing_counts(p_college uuid default null)
returns table (category_id uuid, products int, services int)
language sql stable security definer set search_path = public as $$
  select l.category_id,
         (count(*) filter (where l.type = 'product'))::int,
         (count(*) filter (where l.type = 'service'))::int
  from public.listings l
  where l.status = 'active'
    and l.category_id is not null
    and public.user_has_access(l.owner_id)
    and (p_college is null or l.college_id = p_college)
  group by l.category_id;
$$;
grant execute on function public.category_listing_counts(uuid) to anon, authenticated;

-- Totals for the All / Products / Services switch on the Listings screen.
create or replace function public.listing_type_totals(p_college uuid default null, p_category uuid default null)
returns table (products int, services int)
language sql stable security definer set search_path = public as $$
  select (count(*) filter (where l.type = 'product'))::int,
         (count(*) filter (where l.type = 'service'))::int
  from public.listings l
  where l.status = 'active'
    and public.user_has_access(l.owner_id)
    and (p_college is null or l.college_id = p_college)
    and (p_category is null or l.category_id = p_category or l.subcategory_id = p_category);
$$;
grant execute on function public.listing_type_totals(uuid, uuid) to anon, authenticated;

-- Premium filters: negotiable only and posted within N days ------------------------------------
drop function if exists public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid);
create or replace function public.search_listings(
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
         k.seller_verified, k.is_favorite, k.distance_km, k.sk
  from keyed k
  where p_after_key is null or (k.sk, k.id) > (p_after_key, p_after_id)
  order by k.sk, k.id
  limit v_limit;
end $$;
grant execute on function public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid, boolean, int) to anon, authenticated;

-- Seller dashboard -------------------------------------------------------------------------------
-- One call for everything the dashboard shows: this period against the one before it,
-- a daily series, listing counts by status and type, top listings and reputation.
create or replace function public.seller_dashboard(p_days int default 30) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  d int := case when p_days in (7, 30, 90) then p_days else 30 end;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => d - 1);
  v_prev_from timestamptz := date_trunc('day', now()) - make_interval(days => 2 * d - 1);
  series jsonb;
  cur jsonb;
  prev jsonb;
  counts jsonb;
  top jsonb;
  rating_avg numeric;
  rating_count bigint;
  recs bigint;
begin
  if v_uid is null then raise exception 'auth_required'; end if;

  select jsonb_agg(jsonb_build_object(
    'day', g.day::date,
    'views', coalesce(x.views, 0), 'contacts', coalesce(x.contacts, 0), 'favorites', coalesce(x.favs, 0)
  ) order by g.day)
  into series
  from generate_series(v_from, date_trunc('day', now()), interval '1 day') as g(day)
  left join (
    select date_trunc('day', created_at) as day,
           count(*) filter (where event_type = 'view') as views,
           count(*) filter (where event_type in ('message_click', 'whatsapp_click')) as contacts,
           count(*) filter (where event_type = 'favorite') as favs
    from public.listing_events where owner_id = v_uid and created_at >= v_from group by 1
  ) x on x.day = g.day;

  select
    jsonb_build_object(
      'views', count(*) filter (where event_type = 'view' and created_at >= v_from),
      'unique_viewers', count(distinct viewer_key) filter (where event_type = 'view' and created_at >= v_from),
      'contacts', count(*) filter (where event_type in ('message_click', 'whatsapp_click') and created_at >= v_from),
      'favorites', count(*) filter (where event_type = 'favorite' and created_at >= v_from),
      'conversations', count(*) filter (where event_type = 'conversation' and created_at >= v_from),
      'shares', count(*) filter (where event_type = 'share' and created_at >= v_from)
    ),
    jsonb_build_object(
      'views', count(*) filter (where event_type = 'view' and created_at < v_from),
      'unique_viewers', count(distinct viewer_key) filter (where event_type = 'view' and created_at < v_from),
      'contacts', count(*) filter (where event_type in ('message_click', 'whatsapp_click') and created_at < v_from),
      'favorites', count(*) filter (where event_type = 'favorite' and created_at < v_from),
      'conversations', count(*) filter (where event_type = 'conversation' and created_at < v_from),
      'shares', count(*) filter (where event_type = 'share' and created_at < v_from)
    )
  into cur, prev
  from public.listing_events
  where owner_id = v_uid and created_at >= v_prev_from;

  select jsonb_build_object(
    'active', count(*) filter (where status = 'active'),
    'sold', count(*) filter (where status = 'sold'),
    'archived', count(*) filter (where status = 'archived'),
    'products', count(*) filter (where type = 'product'),
    'services', count(*) filter (where type = 'service')
  ) into counts
  from public.listings where owner_id = v_uid and status <> 'draft';

  select coalesce(jsonb_agg(row_to_json(t) order by t.views desc, t.title), '[]'::jsonb) into top from (
    select l.id, l.title, l.type, l.status, l.price, l.thumb_paths[1] as thumb,
           count(e.*) filter (where e.event_type = 'view') as views,
           count(e.*) filter (where e.event_type in ('message_click', 'whatsapp_click')) as contacts,
           count(e.*) filter (where e.event_type = 'favorite') as favorites
    from public.listings l
    left join public.listing_events e on e.listing_id = l.id and e.created_at >= v_from
    where l.owner_id = v_uid and l.status in ('active', 'sold')
    group by l.id order by count(e.*) filter (where e.event_type = 'view') desc, l.title limit 5
  ) t;

  select coalesce(round(avg(r.rating), 1), 0), count(*) into rating_avg, rating_count
  from public.reviews r where r.seller_id = v_uid;
  select count(*) into recs from public.recommendations where recommended_id = v_uid;

  return jsonb_build_object(
    'days', d,
    'series', coalesce(series, '[]'::jsonb),
    'current', coalesce(cur, '{}'::jsonb),
    'previous', coalesce(prev, '{}'::jsonb),
    'listings', coalesce(counts, '{}'::jsonb),
    'top', top,
    'rating_avg', rating_avg,
    'rating_count', rating_count,
    'recommend_count', recs
  );
end $$;
grant execute on function public.seller_dashboard(int) to authenticated;
