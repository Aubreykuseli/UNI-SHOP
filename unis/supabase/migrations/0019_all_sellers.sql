-- 0019: "Sellers" tab. Every seller people can see, searchable, with paging.
-- Same visibility rules as top_sellers: completed seller profiles on a plan or within the free limit,
-- not suspended, not blocked either way. Sellers without a live listing are included (count 0).
-- p_sort: 'top' = verified first, then most live listings; 'new' = newest first; 'rating' = best rated first.

create or replace function public.list_sellers(
  p_query text default null,
  p_college uuid default null,
  p_sort text default 'top',
  p_offset int default 0,
  p_limit int default 20
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_limit int := least(greatest(coalesce(p_limit, 20), 1), 40);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_sort text := case when p_sort in ('top', 'new', 'rating') then p_sort else 'top' end;
  res jsonb;
begin
  perform public.rate_limit_hit('sellers:' || coalesce(v_uid::text, 'ip:' || coalesce(public.client_ip(), 'unknown')),
    case when v_uid is null then 60 else 120 end, 60);
  if v_q is not null then v_q := left(replace(replace(v_q, '%', ''), '_', ''), 40); end if;

  with live as (
    select l.owner_id, count(*)::int as lst
    from public.listings l
    where l.status = 'active'
    group by l.owner_id
  ), base as (
    select pr.id,
           coalesce(nullif(pr.seller_display_name, ''), pr.full_name, pr.username) as name,
           pr.avatar_path,
           (pr.verification_status = 'verified') as verified,
           coalesce(live.lst, 0) as lst,
           pr.created_at,
           (select c.name from public.colleges c where c.id = pr.college_id and pr.show_university) as college
    from public.profiles pr
    left join live on live.owner_id = pr.id
    where pr.role = 'seller' and pr.profile_completed
      and public.user_has_access(pr.id)
      and (p_college is null or pr.college_id = p_college)
      and (v_q is null or pr.seller_display_name ilike '%' || v_q || '%' or pr.full_name ilike '%' || v_q || '%' or pr.username ilike '%' || v_q || '%')
      and (v_uid is null or not exists (
            select 1 from public.user_blocks ub
            where (ub.blocker_id = v_uid and ub.blocked_id = pr.id)
               or (ub.blocker_id = pr.id and ub.blocked_id = v_uid)))
  ), scored as (
    select b.*, sr.average as avg, sr.total as cnt,
           (case when sr.total = 0 then 0 else sr.average * least(sr.total, 10) end) as score
    from base b
    cross join lateral public.seller_rating(b.id) sr
  ), ranked as (
    select s.*, row_number() over (
      order by
        case when v_sort = 'new' then 0 end,
        case when v_sort = 'rating' then s.score end desc nulls last,
        case when v_sort = 'top' then (case when s.verified then 1 else 0 end) end desc nulls last,
        case when v_sort = 'top' then s.lst end desc nulls last,
        case when v_sort = 'new' then s.created_at end desc nulls last,
        s.verified desc, s.lst desc, s.id
    ) as rn
    from scored s
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', r.id, 'name', r.name, 'avatar_path', r.avatar_path, 'verified', r.verified,
           'rating_avg', r.avg, 'rating_count', r.cnt, 'listing_count', r.lst, 'college', r.college) order by r.rn), '[]'::jsonb)
  into res
  from ranked r
  where r.rn > v_offset and r.rn <= v_offset + v_limit;

  return res;
end $$;
grant execute on function public.list_sellers(text, uuid, text, int, int) to anon, authenticated;
