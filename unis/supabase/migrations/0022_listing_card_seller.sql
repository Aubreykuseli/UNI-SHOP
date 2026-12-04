-- 0022: listing cards show the seller (small avatar + name). Adds seller_name and seller_avatar to the
-- listing_card row type and to every function that returns it. Existing columns keep their order.

alter type public.listing_card add attribute seller_name text;
alter type public.listing_card add attribute seller_avatar text;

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


create or replace function public.favorite_listings(
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20
) returns setof public.listing_card
language sql stable security definer set search_path = public as $$
  select l.id, l.title, l.price, l.currency, l.negotiable, l.type, l.image_paths, l.thumb_paths, l.created_at,
         (pr.verification_status = 'verified'), true, null::double precision,
         (-(extract(epoch from f.created_at)))::double precision,
         coalesce(nullif(pr.seller_display_name, ''), pr.full_name, pr.username), pr.avatar_path
  from public.favorites f
  join public.listings l on l.id = f.listing_id
  join public.profiles pr on pr.id = l.owner_id
  where f.user_id = auth.uid() and l.status = 'active' and public.user_has_access(l.owner_id)
    and (p_after_key is null or ((-(extract(epoch from f.created_at)))::double precision, l.id) > (p_after_key, p_after_id))
  order by 13, l.id
  limit least(greatest(p_limit, 1), 50);
$$;
grant execute on function public.favorite_listings(double precision, uuid, int) to authenticated;
