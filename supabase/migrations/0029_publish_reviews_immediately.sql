-- Reviews are published the moment they are posted. The earlier risk check that put some reviews on
-- hold (and showed "will show after a quick check") is removed. Every other safety rule stays:
-- sign in required, no self reviews, no linked or blocked accounts, no suspended accounts,
-- one review per pair without a deal, and the limit of 3 reviews per pair.

create or replace function public.submit_review(
  p_seller uuid, p_rating int, p_comment text default null, p_deal uuid default null, p_listing uuid default null
) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_status text := 'published';
  v_comment text := nullif(btrim(coalesce(p_comment, '')), '');
  v_listing uuid := null;
  v_deal uuid := null;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  if p_seller is null or not exists (select 1 from public.profiles where id = p_seller) then raise exception 'seller_not_found'; end if;
  if p_seller = v_uid then raise exception 'self_action'; end if;
  if p_rating is null or p_rating not between 1 and 5 then raise exception 'invalid_rating'; end if;
  if public.account_linked(v_uid, p_seller) then raise exception 'linked_account'; end if;
  if public.is_suspended(v_uid) then raise exception 'account_suspended'; end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = v_uid and b.blocked_id = p_seller) or (b.blocker_id = p_seller and b.blocked_id = v_uid)) then
    raise exception 'blocked';
  end if;

  if p_deal is not null then
    select d.id, d.listing_id into v_deal, v_listing from public.deals d
     where d.id = p_deal and d.buyer_id = v_uid and d.seller_id = p_seller and d.status = 'confirmed';
    if v_deal is null then raise exception 'review_requires_deal'; end if;
    if exists (select 1 from public.reviews where deal_id = v_deal) then raise exception 'already_reviewed'; end if;
  else
    if exists (select 1 from public.reviews where reviewer_id = v_uid and seller_id = p_seller and deal_id is null) then
      raise exception 'already_reviewed';
    end if;
    if p_listing is not null then
      select l.id into v_listing from public.listings l where l.id = p_listing and l.owner_id = p_seller;
    end if;
  end if;

  if (select count(*) from public.reviews where reviewer_id = v_uid and seller_id = p_seller) >= 3 then
    raise exception 'review_pair_limit';
  end if;

  insert into public.reviews (seller_id, reviewer_id, listing_id, deal_id, rating, comment, status)
  values (p_seller, v_uid, v_listing, v_deal, p_rating, v_comment, v_status);
  return v_status;
end $$;
grant execute on function public.submit_review(uuid, int, text, uuid, uuid) to authenticated;
