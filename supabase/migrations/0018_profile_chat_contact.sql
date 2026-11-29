-- 0018: message and contact a seller straight from their public profile (no listing needed).

-- Direct conversation with a seller. Re-uses the open one for the same pair if it exists.
create or replace function public.start_direct_conversation(p_user uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  t public.profiles;
  cid uuid;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  if p_user is null or p_user = v_uid then raise exception 'own_listing'; end if;
  select * into t from public.profiles where id = p_user and profile_completed and role = 'seller';
  if not found then raise exception 'listing_unavailable'; end if;
  if public.is_suspended(v_uid) then raise exception 'account_suspended'; end if;
  if public.account_linked(v_uid, p_user) then raise exception 'linked_account'; end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = v_uid and b.blocked_id = p_user) or (b.blocker_id = p_user and b.blocked_id = v_uid)) then
    raise exception 'blocked';
  end if;

  select id into cid from public.conversations
   where listing_id is null and buyer_id = v_uid and seller_id = p_user
   order by created_at limit 1;
  if cid is null then
    perform public.rate_limit_hit('newchat:' || v_uid::text, 30, 86400);
    insert into public.conversations (listing_id, buyer_id, seller_id)
    values (null, v_uid, p_user) returning id into cid;
  end if;
  return cid;
end $$;
grant execute on function public.start_direct_conversation(uuid) to authenticated;

-- Contact details a seller chose to share on their seller profile. Signed in only, rate limited.
create or replace function public.get_profile_contact(p_user uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare t public.profiles;
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  perform public.rate_limit_hit('contact:' || auth.uid()::text, 40, 86400);
  select * into t from public.profiles where id = p_user and profile_completed and role = 'seller';
  if not found then return null; end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = auth.uid() and b.blocked_id = p_user) or (b.blocker_id = p_user and b.blocked_id = auth.uid())) then
    raise exception 'blocked';
  end if;
  return jsonb_build_object('whatsapp', t.seller_whatsapp, 'meeting_area', t.seller_meeting_area);
end $$;
grant execute on function public.get_profile_contact(uuid) to authenticated;

-- Nobody can report themselves or their own listing (the app hides the button; this enforces it).
create or replace function public.report_self_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.target_type = 'user' and new.target_id = new.reporter_id then
    raise exception 'own_report' using errcode = '23514';
  elsif new.target_type = 'listing' and exists (select 1 from public.listings l where l.id = new.target_id and l.owner_id = new.reporter_id) then
    raise exception 'own_report' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists reports_self_guard on public.reports;
create trigger reports_self_guard before insert on public.reports
  for each row execute function public.report_self_guard();
