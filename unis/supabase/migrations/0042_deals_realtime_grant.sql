-- Live updates watch the deals table filtered to my own rows (seller_id / buyer_id). Realtime refuses a filter on
-- a column the signed in role cannot SELECT ("invalid column for filter seller_id"), and one refused filter drops
-- the whole live channel. Every app read of deals goes through functions, so the table had no direct SELECT grant
-- for signed in people. Row security (deals_read_own) already limits what that grant can see to the person's own
-- deals, so granting SELECT does not expose anyone else's rows. Writes stay revoked.
grant select on public.deals to authenticated;

-- Reviewer photos: seller_reviews and social_proof also return the reviewer's avatar path, so review cards show the
-- photo when there is one and the person's initials when there is not.
drop function if exists public.seller_reviews(uuid, timestamptz, int);
create or replace function public.seller_reviews(p_seller uuid, p_after timestamptz default null, p_limit int default 10)
returns table (id uuid, reviewer_id uuid, rating int, comment text, created_at timestamptz, reviewer_name text, reviewer_verified boolean, verified_purchase boolean, reviewer_avatar text)
language sql stable security definer set search_path = public as $$
  select r.id, r.reviewer_id, r.rating, r.comment, r.created_at, coalesce(p.full_name, p.username, 'Student'),
         (p.verification_status = 'verified'), (r.deal_id is not null), p.avatar_path
  from public.reviews r join public.profiles p on p.id = r.reviewer_id
  where r.seller_id = p_seller and r.status = 'published' and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 30);
$$;
grant execute on function public.seller_reviews(uuid, timestamptz, int) to anon, authenticated;
