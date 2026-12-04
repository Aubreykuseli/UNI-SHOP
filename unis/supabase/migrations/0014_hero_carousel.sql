-- Stage 9: Home hero carousel.
-- Returns the most popular live listings that have a photo, with the seller name and campus the
-- carousel panel needs. It reuses search_listings (popular order), so the same visibility rules,
-- block rules and rate limits apply. The app picks the final five and mixes products and services.

create or replace function public.hero_listings(
  p_college uuid default null,
  p_category uuid default null,
  p_limit int default 20
) returns jsonb
language sql volatile security definer set search_path = public as $$
  select coalesce(jsonb_agg(x.j order by x.sk, x.sid), '[]'::jsonb)
  from (
    select s.sort_key as sk,
           s.id as sid,
           to_jsonb(s) || jsonb_build_object(
             'seller_name', coalesce(pr.seller_display_name, pr.full_name),
             'campus', coalesce(ca.name, co.name)
           ) as j
    from public.search_listings(p_college => p_college, p_category => p_category, p_sort => 'popular', p_limit => 50) s
    join public.listings l on l.id = s.id
    join public.profiles pr on pr.id = l.owner_id
    left join public.campuses ca on ca.id = l.campus_id
    left join public.colleges co on co.id = l.college_id
    where cardinality(s.image_paths) > 0
    order by s.sort_key, s.id
    limit least(greatest(coalesce(p_limit, 20), 1), 50)
  ) x;
$$;
grant execute on function public.hero_listings(uuid, uuid, int) to anon, authenticated;
