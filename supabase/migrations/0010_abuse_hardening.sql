-- Stage 5: abuse hardening for a marketplace where sellers also buy.

-- A real conversation: both people have written, not just one tap on Message.
create or replace function public.has_real_conversation(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversations c
    where ((c.buyer_id = p_a and c.seller_id = p_b) or (c.buyer_id = p_b and c.seller_id = p_a))
      and exists (select 1 from public.messages m where m.conversation_id = c.id and m.sender_id = p_a)
      and exists (select 1 from public.messages m where m.conversation_id = c.id and m.sender_id = p_b)
  );
$$;
revoke all on function public.has_real_conversation(uuid, uuid) from public, anon, authenticated;

-- Reviews: need a real two-way conversation, and an edit can no longer move a review to another
-- seller or slip banned words past the filter.
create or replace function public.enforce_clean_text_cols() returns trigger
language plpgsql set search_path = public as $$
declare t text;
begin
  t := case tg_table_name
    when 'reviews' then new.comment
    when 'reports' then new.details
    when 'messages' then new.body
  end;
  if not public.text_is_clean(t) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  if tg_table_name = 'reviews' then
    perform public.rate_limit_hit('review:' || new.reviewer_id::text, 10, 86400);
    if not public.has_real_conversation(new.reviewer_id, new.seller_id) then
      raise exception 'review_requires_contact' using errcode = '23514';
    end if;
  elsif tg_table_name = 'reports' then
    perform public.rate_limit_hit('report:' || new.reporter_id::text, 10, 86400);
  end if;
  return new;
end $$;

create or replace function public.review_update_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.seller_id <> old.seller_id or new.reviewer_id <> old.reviewer_id or new.listing_id is distinct from old.listing_id then
    raise exception 'review_locked' using errcode = '23514';
  end if;
  if not public.text_is_clean(new.comment) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('review_edit:' || new.reviewer_id::text, 20, 86400);
  return new;
end $$;
drop trigger if exists reviews_update_guard on public.reviews;
create trigger reviews_update_guard before update on public.reviews
  for each row execute function public.review_update_guard();

-- Recommendations use the same stronger rule.
create or replace function public.recommendation_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce((select allow_recommendations from public.profiles where id = new.recommended_id), false) then
    raise exception 'recommendations_disabled' using errcode = '23514';
  end if;
  if not public.has_real_conversation(new.recommender_id, new.recommended_id) then
    raise exception 'recommend_requires_contact' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('recommend:' || new.recommender_id::text, 20, 86400);
  return new;
end $$;

-- WhatsApp numbers: cap how many a person can reveal per day, so they cannot be scraped.
create or replace function public.get_seller_contact(p_listing uuid) returns text
language plpgsql volatile security definer set search_path = public as $$
declare w text;
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  perform public.rate_limit_hit('contact:' || auth.uid()::text, 40, 86400);
  select p.seller_whatsapp into w
    from public.listings l join public.profiles p on p.id = l.owner_id
   where l.id = p_listing and l.status = 'active' and public.user_has_access(l.owner_id);
  return w;
end $$;
grant execute on function public.get_seller_contact(uuid) to authenticated;

-- New chats: cap how many sellers one account can open conversations with per day.
create or replace function public.start_conversation(p_listing uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  l public.listings;
  v_uid uuid := auth.uid();
  cid uuid;
  v_new boolean;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into l from public.listings where id = p_listing and status = 'active' and public.user_has_access(owner_id);
  if not found then raise exception 'listing_unavailable'; end if;
  if l.owner_id = v_uid then raise exception 'own_listing'; end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = v_uid and b.blocked_id = l.owner_id) or (b.blocker_id = l.owner_id and b.blocked_id = v_uid)) then
    raise exception 'blocked';
  end if;

  insert into public.conversations (listing_id, buyer_id, seller_id, listing_title, listing_image, listing_price)
  values (l.id, v_uid, l.owner_id, l.title, l.thumb_paths[1], l.price)
  on conflict (listing_id, buyer_id) do update set listing_title = excluded.listing_title
  returning id, (xmax = 0) into cid, v_new;

  if v_new then
    perform public.rate_limit_hit('newchat:' || v_uid::text, 30, 86400);
    insert into public.listing_events (listing_id, owner_id, viewer_id, viewer_key, event_type)
    values (l.id, l.owner_id, v_uid, v_uid::text, 'conversation');
  end if;
  return cid;
end $$;
grant execute on function public.start_conversation(uuid) to authenticated;
