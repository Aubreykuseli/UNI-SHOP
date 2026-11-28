-- Stage 10: Home "Top sellers".
-- Verified sellers first, then by review score (rating weighted by how many reviews, capped at 10),
-- then by number of live listings. Only sellers with at least one live listing show up, and the same
-- visibility rules as search apply (not suspended, within the free limit or on a paid plan, not blocked).
-- Rating comes from seller_rating, the same number the profile screen shows (0 means no reviews yet).

create or replace function public.top_sellers(p_college uuid default null, p_limit int default 10) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_limit int := least(greatest(coalesce(p_limit, 10), 1), 20);
  res jsonb;
begin
  perform public.rate_limit_hit('topsellers:' || coalesce(v_uid::text, 'ip:' || coalesce(public.client_ip(), 'unknown')),
    case when v_uid is null then 30 else 60 end, 60);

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
      and (v_uid is null or not exists (
            select 1 from public.user_blocks ub
            where (ub.blocker_id = v_uid and ub.blocked_id = pr.id)
               or (ub.blocker_id = pr.id and ub.blocked_id = v_uid)))
    order by (pr.verification_status = 'verified') desc, live.lst desc, pr.id
    limit 60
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
  where r.rn <= v_limit;

  return res;
end $$;
grant execute on function public.top_sellers(uuid, int) to anon, authenticated;
