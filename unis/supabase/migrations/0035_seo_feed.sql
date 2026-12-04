-- 0035: public read-only feed for the website's server rendered pages (search engines).
-- Only public facts, only active listings of sellers who currently have access.
-- Granted to service_role ONLY: the Cloudflare functions call these with the service key kept as a
-- secret, so crawlers never share the guest rate limits of the app and nobody else can bulk read.

create or replace function public.seo_listing(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', l.id, 'type', l.type, 'title', l.title, 'description', l.description,
    'price', l.price, 'currency', l.currency, 'negotiable', l.negotiable,
    'condition', l.condition, 'quantity', l.quantity,
    'created_at', l.created_at, 'updated_at', l.updated_at,
    'image_paths', l.image_paths, 'location_label', l.location_label,
    'category', c.name, 'category_slug', c.slug, 'college', co.name, 'campus', ca.name,
    'seller', jsonb_build_object(
      'id', s.id, 'name', coalesce(s.seller_display_name, s.full_name, s.username),
      'verified', (s.verification_status = 'verified')))
  from public.listings l
  join public.profiles s on s.id = l.owner_id
  left join public.categories c on c.id = l.category_id
  left join public.colleges co on co.id = l.college_id
  left join public.campuses ca on ca.id = l.campus_id
  where l.id = p_id and l.status = 'active' and public.user_has_access(l.owner_id);
$$;

create or replace function public.seo_listings(
  p_category uuid default null, p_owner uuid default null, p_limit int default 24, p_offset int default 0
) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb) from (
    select l.id, l.type, l.title, l.price, l.currency, l.image_paths[1:1] as image_paths, l.created_at,
           c.name as category, c.slug as category_slug
    from public.listings l
    left join public.categories c on c.id = l.category_id
    where l.status = 'active' and public.user_has_access(l.owner_id)
      and (p_category is null or l.category_id = p_category)
      and (p_owner is null or l.owner_id = p_owner)
    order by l.created_at desc, l.id desc
    limit least(greatest(coalesce(p_limit, 24), 1), 100) offset greatest(coalesce(p_offset, 0), 0)
  ) t;
$$;

create or replace function public.seo_categories() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(row_to_json(t)::jsonb order by t.sort_order), '[]'::jsonb) from (
    select c.id, c.name, c.slug, c.sort_order,
           (select count(*) from public.listings l
             where l.category_id = c.id and l.status = 'active' and public.user_has_access(l.owner_id)) as listing_count
    from public.categories c
    where c.parent_id is null and c.is_active
  ) t where t.listing_count > 0;
$$;

create or replace function public.seo_profile(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', s.id,
    'name', case when s.role = 'seller' and s.seller_display_name is not null then s.seller_display_name else coalesce(s.full_name, s.username) end,
    'bio', s.bio, 'avatar_path', s.avatar_path, 'verified', (s.verification_status = 'verified'),
    'is_seller', (s.role = 'seller'), 'joined', s.created_at,
    'college', case when s.show_university then (select name from public.colleges where id = s.college_id) end,
    'listing_count', (select count(*) from public.listings l where l.owner_id = s.id and l.status = 'active' and public.user_has_access(s.id)))
  from public.profiles s
  where s.id = p_user and s.profile_completed and s.role = 'seller';
$$;

-- Sitemap pages: ids with their last change, newest first.
create or replace function public.seo_sitemap_listings(p_offset int default 0, p_limit int default 5000)
returns table (id uuid, lastmod timestamptz)
language sql stable security definer set search_path = public as $$
  select l.id, l.updated_at from public.listings l
  where l.status = 'active' and public.user_has_access(l.owner_id)
  order by l.created_at desc, l.id desc
  limit least(greatest(coalesce(p_limit, 5000), 1), 10000) offset greatest(coalesce(p_offset, 0), 0);
$$;

create or replace function public.seo_sitemap_profiles(p_offset int default 0, p_limit int default 5000)
returns table (id uuid, lastmod timestamptz)
language sql stable security definer set search_path = public as $$
  select s.id, s.updated_at from public.profiles s
  where s.profile_completed and s.role = 'seller'
    and exists (select 1 from public.listings l where l.owner_id = s.id and l.status = 'active' and public.user_has_access(s.id))
  order by s.created_at desc, s.id desc
  limit least(greatest(coalesce(p_limit, 5000), 1), 10000) offset greatest(coalesce(p_offset, 0), 0);
$$;

create or replace function public.seo_counts() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'listings', (select count(*) from public.listings l where l.status = 'active' and public.user_has_access(l.owner_id)),
    'profiles', (select count(*) from public.profiles s where s.profile_completed and s.role = 'seller'
                   and exists (select 1 from public.listings l where l.owner_id = s.id and l.status = 'active' and public.user_has_access(s.id))));
$$;

revoke all on function public.seo_listing(uuid) from public, anon, authenticated;
revoke all on function public.seo_listings(uuid, uuid, int, int) from public, anon, authenticated;
revoke all on function public.seo_categories() from public, anon, authenticated;
revoke all on function public.seo_profile(uuid) from public, anon, authenticated;
revoke all on function public.seo_counts() from public, anon, authenticated;
revoke all on function public.seo_sitemap_listings(int, int) from public, anon, authenticated;
revoke all on function public.seo_sitemap_profiles(int, int) from public, anon, authenticated;
grant execute on function public.seo_listing(uuid) to service_role;
grant execute on function public.seo_listings(uuid, uuid, int, int) to service_role;
grant execute on function public.seo_categories() to service_role;
grant execute on function public.seo_profile(uuid) to service_role;
grant execute on function public.seo_counts() to service_role;
grant execute on function public.seo_sitemap_listings(int, int) to service_role;
grant execute on function public.seo_sitemap_profiles(int, int) to service_role;
