-- Social proof for the website home page (guests): live numbers and a few real reviews.
-- Everything comes from real rows. The app decides what is big enough to show (see social_proof.dart).
--
-- Reviews used: published, 4 or 5 stars, a real written comment (25+ characters), from a reviewer who is not
-- suspended, one per reviewer, confirmed purchases first. The reviewer is shown as first name and last initial
-- ("Grace M."). Reviews are already public on profiles and listings, so nothing new is exposed.

create or replace function public.social_proof(p_reviews int default 3) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_limit int := least(greatest(coalesce(p_reviews, 3), 0), 6);
  v_stats jsonb;
  v_reviews jsonb;
begin
  perform public.rate_limit_hit('socialproof:' || coalesce(v_uid::text, 'ip:' || coalesce(public.client_ip(), 'unknown')),
    case when v_uid is null then 20 else 60 end, 60);

  select jsonb_build_object(
    'listings', (select count(*) from public.listings l
                  where l.status = 'active' and public.user_has_access(l.owner_id)),
    'verified_sellers', (select count(*) from public.profiles pr
                          where pr.role = 'seller' and pr.profile_completed
                            and pr.verification_status = 'verified' and public.user_has_access(pr.id)),
    'universities', (select count(distinct l.college_id) from public.listings l
                      where l.status = 'active' and l.college_id is not null and public.user_has_access(l.owner_id)),
    'deals', (select count(*) from public.deals d where d.status = 'confirmed'),
    'reviews', (select count(*) from public.reviews r where r.status = 'published')
  ) into v_stats;

  with ranked as (
    select r.id, r.rating, btrim(r.comment) as comment, r.created_at, (r.deal_id is not null) as verified_purchase,
           btrim(rv.full_name) as full_name, rv.avatar_path, coalesce(c.short_name, c.name) as college,
           row_number() over (partition by r.reviewer_id
                              order by (r.deal_id is not null) desc, r.rating desc, r.created_at desc) as per_reviewer
    from public.reviews r
    join public.profiles rv on rv.id = r.reviewer_id
    left join public.colleges c on c.id = rv.college_id
    where r.status = 'published'
      and r.rating >= 4
      and char_length(btrim(coalesce(r.comment, ''))) >= 25
      and coalesce(btrim(rv.full_name), '') <> ''
      and not public.is_suspended(r.reviewer_id)
  ), picked as (
    select * from ranked where per_reviewer = 1
    order by verified_purchase desc, rating desc, created_at desc
    limit v_limit
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'rating', p.rating, 'comment', p.comment, 'created_at', p.created_at,
           'verified_purchase', p.verified_purchase, 'college', p.college, 'avatar_path', p.avatar_path,
           'reviewer_name',
             case when position(' ' in p.full_name) > 0
                  then split_part(p.full_name, ' ', 1) || ' ' || upper(left((regexp_match(p.full_name, '(\S+)$'))[1], 1)) || '.'
                  else p.full_name end
         ) order by p.verified_purchase desc, p.rating desc, p.created_at desc), '[]'::jsonb)
  into v_reviews
  from picked p;

  return jsonb_build_object('stats', v_stats, 'reviews', v_reviews);
end $$;
grant execute on function public.social_proof(int) to anon, authenticated;
