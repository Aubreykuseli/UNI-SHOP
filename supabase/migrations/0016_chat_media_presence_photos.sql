-- Stage 11: chat attachments (photos, documents, voice notes), online status and last seen,
-- delivery ticks for offline recipients, and the free photo limit (2 per listing, unlimited when subscribed).
-- Payments between students stay outside the app: people share payment details and proof of payment in chat.

-- 1. Message kinds -------------------------------------------------------------------------------
alter table public.messages
  add column if not exists kind text not null default 'text',
  add column if not exists file_path text,
  add column if not exists file_name text,
  add column if not exists file_size int,
  add column if not exists file_mime text,
  add column if not exists duration_ms int;

update public.messages set kind = 'image' where image_path is not null and kind = 'text';

do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
     where conrelid = 'public.messages'::regclass and contype = 'c'
       and pg_get_constraintdef(oid) ilike '%body IS NOT NULL%image_path IS NOT NULL%'
  loop
    execute format('alter table public.messages drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.messages drop constraint if exists messages_content_check;
alter table public.messages drop constraint if exists messages_kind_check;
alter table public.messages drop constraint if exists messages_file_check;
alter table public.messages add constraint messages_content_check check (body is not null or image_path is not null or file_path is not null);
alter table public.messages add constraint messages_kind_check check (kind in ('text', 'image', 'file', 'voice'));
alter table public.messages add constraint messages_file_check check (
  (kind = 'text' and image_path is null and file_path is null)
  or (kind = 'image' and image_path is not null)
  or (kind in ('file', 'voice') and file_path is not null)
);
alter table public.messages drop constraint if exists messages_media_limits;
alter table public.messages add constraint messages_media_limits check (
  (file_size is null or file_size between 0 and 10485760)
  and (duration_ms is null or duration_ms between 0 and 900000)
  and (file_name is null or char_length(file_name) <= 200)
);

-- 2. Attachments must live in the conversation's own storage folder; payment warning no longer
--    fires for the names of mobile wallets, because people are meant to share payment details in chat.
create or replace function public.message_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.text_is_clean(new.body) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  if public.is_suspended(new.sender_id) then raise exception 'account_suspended'; end if;
  if (new.image_path is not null and split_part(new.image_path, '/', 1) <> new.conversation_id::text)
     or (new.file_path is not null and split_part(new.file_path, '/', 1) <> new.conversation_id::text) then
    raise exception 'invalid_attachment' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('msg:' || new.sender_id::text, 30, 60);
  new.delivered_at := null;
  new.read_at := null;
  new.payment_warning := coalesce(new.body ~* '(advance|deposit|up-?front|pay (me )?first|send (me )?(the )?(money|cash|payment) (first|now|before)|western union|before (you )?(see|meet|collect))', false);
  if new.payment_warning then
    select count(*) into n from public.messages m
     where m.sender_id = new.sender_id and m.payment_warning and m.created_at > now() - interval '24 hours';
    if n >= 2 then
      perform public.raise_flag(new.sender_id, 'payment_pressure', 20, 'Repeated advance payment requests in chat', jsonb_build_object('conversation', new.conversation_id));
    end if;
  end if;
  return new;
end $$;

create or replace function public.message_after_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  c public.conversations;
  recipient uuid;
  sender_name text;
  preview text := case
    when new.body is not null and btrim(new.body) <> '' then left(new.body, 80)
    when new.kind = 'voice' then 'Voice message'
    when new.kind = 'file' then coalesce(left(new.file_name, 60), 'Document')
    else 'Photo'
  end;
begin
  update public.conversations
     set last_message_at = new.created_at, last_message_preview = preview, last_sender_id = new.sender_id
   where id = new.conversation_id
  returning * into c;

  recipient := case when new.sender_id = c.buyer_id then c.seller_id else c.buyer_id end;
  select coalesce(case when id = c.seller_id then seller_display_name end, full_name, 'New message')
    into sender_name from public.profiles where id = new.sender_id;

  delete from public.notifications
   where user_id = recipient and type = 'message' and read_at is null
     and data ->> 'conversation_id' = c.id::text;
  perform public.notify_user(recipient, 'message', sender_name, preview,
    jsonb_build_object('route', 'conversation', 'conversation_id', c.id));
  return new;
end $$;

-- 3. Chat storage: photos, documents and voice notes up to 10 MB --------------------------------------
update storage.buckets
   set file_size_limit = 10485760,
       allowed_mime_types = array[
         'image/jpeg', 'image/png', 'image/webp',
         'application/pdf', 'text/plain',
         'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
         'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
         'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
         'audio/mp4', 'audio/aac', 'audio/mpeg', 'audio/ogg', 'audio/webm', 'audio/x-m4a', 'audio/m4a', 'audio/wav', 'audio/x-wav',
         'video/webm'
       ]
 where id = 'chat';

-- 4. Delivery: everything waiting for me counts as delivered once my app is open --------------------
create or replace function public.mark_all_delivered() returns void
language sql security definer set search_path = public as $$
  update public.messages m
     set delivered_at = now()
    from public.conversations c
   where c.id = m.conversation_id
     and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
     and m.sender_id <> auth.uid()
     and m.delivered_at is null;
$$;
grant execute on function public.mark_all_delivered() to authenticated;

-- 5. Online status and last seen --------------------------------------------------------------------
create table if not exists public.user_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  online boolean not null default false,
  last_seen_at timestamptz not null default now(),
  share boolean not null default true
);
alter table public.user_presence enable row level security;

create or replace function public.shares_conversation(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversations c
     where (c.buyer_id = a and c.seller_id = b) or (c.buyer_id = b and c.seller_id = a)
  );
$$;
revoke all on function public.shares_conversation(uuid, uuid) from public, anon, authenticated;

create or replace function public.presence_shared(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select p.share from public.user_presence p where p.user_id = uid), true);
$$;
revoke all on function public.presence_shared(uuid) from public, anon, authenticated;

-- Like WhatsApp: you only see someone's status if you share yours, and only people you chat with.
drop policy if exists presence_read on public.user_presence;
create policy presence_read on public.user_presence for select to authenticated
  using (
    user_id = auth.uid()
    or (share and public.presence_shared(auth.uid()) and public.shares_conversation(auth.uid(), user_id))
  );
revoke insert, update, delete on public.user_presence from authenticated, anon;
grant select on public.user_presence to authenticated;

create or replace function public.presence_ping(p_online boolean default true) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  perform public.rate_limit_hit('presence:' || auth.uid()::text, 40, 60);
  insert into public.user_presence (user_id, online, last_seen_at)
  values (auth.uid(), coalesce(p_online, true), now())
  on conflict (user_id) do update set online = excluded.online, last_seen_at = excluded.last_seen_at;
end $$;
grant execute on function public.presence_ping(boolean) to authenticated;

create or replace function public.set_presence_sharing(p_share boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  insert into public.user_presence (user_id, online, last_seen_at, share)
  values (auth.uid(), false, now(), coalesce(p_share, true))
  on conflict (user_id) do update set share = excluded.share;
end $$;
grant execute on function public.set_presence_sharing(boolean) to authenticated;

do $$
begin
  begin alter publication supabase_realtime add table public.user_presence; exception when duplicate_object then null; end;
end $$;

-- 6. Photos per listing: 2 when free, unlimited (capped at 30 for storage safety) when subscribed ---------
do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
     where conrelid = 'public.listings'::regclass and contype = 'c'
       and (pg_get_constraintdef(oid) ilike '%cardinality(image_paths) <= 4%' or pg_get_constraintdef(oid) ilike '%cardinality(thumb_paths) <= 4%')
  loop
    execute format('alter table public.listings drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.listings drop constraint if exists listings_image_paths_max;
alter table public.listings drop constraint if exists listings_thumb_paths_max;
alter table public.listings add constraint listings_image_paths_max check (cardinality(image_paths) <= 30);
alter table public.listings add constraint listings_thumb_paths_max check (cardinality(thumb_paths) <= 30);

-- A free account cannot add photos beyond 2. Listings that already have more keep them (and can drop some).
create or replace function public.listing_photo_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if cardinality(new.image_paths) > 2
     and (tg_op = 'INSERT' or cardinality(new.image_paths) > cardinality(old.image_paths))
     and not public.has_paid_plan(new.owner_id) then
    raise exception 'photo_limit' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists listings_photo_limit on public.listings;
create trigger listings_photo_limit before insert or update on public.listings
  for each row execute function public.listing_photo_guard();

create or replace function public.billing_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  s public.subscriptions;
  v_status text;
  v_live int;
  v_paid boolean;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into s from public.subscriptions where user_id = v_uid order by current_period_end desc limit 1;
  select count(*) into v_live from public.listings where owner_id = v_uid and status = 'active';
  v_paid := public.has_paid_plan(v_uid);

  if v_paid then
    v_status := 'active';
  elsif s.id is not null and s.status in ('past_due', 'canceled') then
    v_status := s.status;
  elsif s.id is not null then
    v_status := 'expired';
  else
    v_status := 'free';
  end if;

  return jsonb_build_object(
    'status', v_status,
    'has_access', public.user_has_access(v_uid),
    'can_post', v_paid or v_live < 4,
    'live_listings', v_live,
    'free_limit', 4,
    'free_photo_limit', 2,
    'plan_id', s.plan_id,
    'current_period_end', s.current_period_end
  );
end $$;
grant execute on function public.billing_summary() to authenticated;
