-- Stage 6: trust and safety. Linked accounts, confirmed deals, verified reviews, weighted ratings,
-- scraping limits, spam and payment-pressure guards, risk flags, strikes and an audit trail.
-- Run after 0010. This migration supersedes parts of 0010 (review and recommendation guards).
-- Functions that other triggers call are internal: they are revoked from the API roles, and the
-- trigger functions that call them run as security definer.

-- 1. Helpers ---------------------------------------------------------------------------------------
create or replace function public.client_ip() returns text language sql stable as $$
  select nullif(btrim(split_part(coalesce((nullif(current_setting('request.headers', true), '')::json) ->> 'x-forwarded-for', ''), ',', 1)), '');
$$;
create or replace function public.phone_key(t text) returns text language sql immutable as $$
  select nullif(right(regexp_replace(coalesce(t, ''), '\D', '', 'g'), 9), '');
$$;
create index if not exists profiles_phone_key_idx on public.profiles (public.phone_key(phone));
create index if not exists profiles_whatsapp_key_idx on public.profiles (public.phone_key(seller_whatsapp));

alter table public.profiles add column if not exists suspended_until timestamptz;

create or replace function public.is_suspended(p_uid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select suspended_until > now() from public.profiles where id = p_uid), false);
$$;

-- A suspended account has no access: its listings are hidden and it cannot post or chat.
create or replace function public.user_has_access(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select (coalesce((select trial_ends_at > now() from public.profiles where id = uid), false)
      or exists (
        select 1 from public.subscriptions s
        where s.user_id = uid and s.status = 'active' and s.current_period_end > now()
      ))
    and not coalesce((select suspended_until > now() from public.profiles where id = uid), false);
$$;

create or replace function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
  if coalesce(auth.jwt() ->> 'role', '') = 'authenticated' then
    if new.verification_status is distinct from old.verification_status
       or new.trial_ends_at is distinct from old.trial_ends_at
       or new.suspended_until is distinct from old.suspended_until
       or new.id is distinct from old.id then
      raise exception 'protected_column' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

-- 2. Audit log, risk flags, strikes ----------------------------------------------------------------
create or replace function public.audit_event(p_actor uuid, p_action text, p_entity text, p_entity_id text, p_meta jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log (actor_id, action, entity, entity_id, meta) values (p_actor, p_action, p_entity, p_entity_id, coalesce(p_meta, '{}'::jsonb));
$$;

create table if not exists public.risk_flags (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null,
  score int not null default 10 check (score between 1 and 100),
  reason text,
  details jsonb not null default '{}'::jsonb,
  status text not null default 'open' check (status in ('open', 'reviewing', 'actioned', 'dismissed')),
  reviewer_id uuid,
  reviewed_at timestamptz,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists risk_flags_open_idx on public.risk_flags (user_id, kind) where status in ('open', 'reviewing');
create index if not exists risk_flags_status_idx on public.risk_flags (status, score desc);
alter table public.risk_flags enable row level security;

create table if not exists public.strikes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  level text not null check (level in ('warning', 'content_removed', 'suspension')),
  reason text not null,
  issued_by uuid,
  issued_at timestamptz not null default now(),
  expires_at timestamptz,
  appeal_status text not null default 'none' check (appeal_status in ('none', 'submitted', 'upheld', 'overturned')),
  appeal_message text check (appeal_message is null or char_length(appeal_message) <= 1000),
  appeal_at timestamptz,
  decided_at timestamptz
);
create index if not exists strikes_user_idx on public.strikes (user_id, issued_at desc);
alter table public.strikes enable row level security;
drop policy if exists strikes_read_own on public.strikes;
create policy strikes_read_own on public.strikes for select to authenticated using (user_id = auth.uid());
-- Writes to strikes happen only through the moderation functions below.
revoke insert, update, delete on public.strikes from authenticated, anon;
revoke all on public.risk_flags from authenticated, anon;

create or replace function public.raise_flag(p_user uuid, p_kind text, p_score int, p_reason text, p_details jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  insert into public.risk_flags (user_id, kind, score, reason, details)
  values (p_user, p_kind, least(greatest(p_score, 1), 100), p_reason, coalesce(p_details, '{}'::jsonb))
  on conflict (user_id, kind) where status in ('open', 'reviewing')
  do update set score = least(100, public.risk_flags.score + greatest(excluded.score / 2, 1)),
                reason = excluded.reason, details = excluded.details, updated_at = now();
end $$;

create or replace function public.user_risk(p_user uuid) returns int language sql stable security definer set search_path = public as $$
  select least(100, coalesce(sum(score), 0))::int from public.risk_flags where user_id = p_user and status in ('open', 'reviewing');
$$;

create or replace function public.notify_user(p_user uuid, p_title text, p_body text, p_data jsonb, p_dedupe text)
returns void language sql security definer set search_path = public as $$
  insert into public.notifications (user_id, type, title, body, data, dedupe_key)
  values (p_user, 'system', p_title, p_body, coalesce(p_data, '{}'::jsonb), p_dedupe)
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
$$;

-- 3. Linked accounts ---------------------------------------------------------------------------------
create table if not exists public.user_devices (
  user_id uuid not null references public.profiles(id) on delete cascade,
  device_hash text not null,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  primary key (user_id, device_hash)
);
create index if not exists user_devices_hash_idx on public.user_devices (device_hash);
alter table public.user_devices enable row level security;
revoke all on public.user_devices from authenticated, anon;

-- Two accounts are treated as one person when they share a device, a phone number or a WhatsApp number.
create or replace function public.account_linked(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_a is not null and p_b is not null and p_a <> p_b and (
    exists (select 1 from public.user_devices x join public.user_devices y on y.device_hash = x.device_hash and y.user_id = p_b where x.user_id = p_a)
    or exists (
      select 1 from public.profiles a join public.profiles b on b.id = p_b
      where a.id = p_a and (
        (public.phone_key(a.phone) is not null and public.phone_key(a.phone) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp)))
        or (public.phone_key(a.seller_whatsapp) is not null and public.phone_key(a.seller_whatsapp) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp)))
      )
    )
  );
$$;

create or replace function public.register_device(p_device text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  h text;
  o record;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  if p_device is null or char_length(p_device) not between 16 and 128 then raise exception 'invalid_device'; end if;
  perform public.rate_limit_hit('device:' || v_uid::text, 20, 86400);
  h := encode(sha256(convert_to(p_device, 'utf8')), 'hex');
  insert into public.user_devices (user_id, device_hash) values (v_uid, h)
  on conflict (user_id, device_hash) do update set last_seen = now();
  for o in select distinct user_id from public.user_devices where device_hash = h and user_id <> v_uid limit 10 loop
    perform public.raise_flag(v_uid, 'linked_account', 15, 'Shares a device with another account', jsonb_build_object('other', o.user_id));
    perform public.raise_flag(o.user_id, 'linked_account', 15, 'Shares a device with another account', jsonb_build_object('other', v_uid));
    -- Anything the two did on each other's listings stops counting in the stats.
    delete from public.listing_events
     where (viewer_id = v_uid and owner_id = o.user_id) or (viewer_id = o.user_id and owner_id = v_uid);
  end loop;
end $$;
grant execute on function public.register_device(text) to authenticated;

-- 4. Own listings and linked accounts: saves, chats, recommendations, stats ----------------------------
create or replace function public.favorite_added() returns trigger
language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  perform public.rate_limit_hit('fav:' || new.user_id::text, 60, 60);
  select owner_id into o from public.listings where id = new.listing_id;
  if o = new.user_id then raise exception 'own_listing' using errcode = '23514'; end if;
  if public.account_linked(new.user_id, o) then raise exception 'linked_account' using errcode = '23514'; end if;
  insert into public.listing_counters (listing_id, favorites) values (new.listing_id, 1)
    on conflict (listing_id) do update set favorites = public.listing_counters.favorites + 1;
  if o is not null then
    insert into public.listing_events (listing_id, owner_id, viewer_id, viewer_key, event_type)
    values (new.listing_id, o, new.user_id, new.user_id::text, 'favorite');
  end if;
  return new;
end $$;

-- Analytics: views, clicks and shares from the owner or a linked account are ignored.
create or replace function public.track_events(p_events jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  e jsonb;
  v_uid uuid := auth.uid();
  v_key text;
  v_listing uuid;
  v_type text;
  v_owner uuid;
begin
  if jsonb_typeof(p_events) <> 'array' or jsonb_array_length(p_events) > 50 then
    raise exception 'invalid_events';
  end if;
  for e in select * from jsonb_array_elements(p_events) loop
    v_type := e ->> 'type';
    v_key := left(coalesce(v_uid::text, e ->> 'key', ''), 64);
    continue when v_key = '' or v_type not in ('view', 'message_click', 'whatsapp_click', 'share', 'map_open');
    begin
      v_listing := (e ->> 'listing_id')::uuid;
    exception when others then
      continue;
    end;
    perform public.rate_limit_hit('track:' || v_key, 300, 60);
    select owner_id into v_owner from public.listings where id = v_listing and status = 'active';
    continue when v_owner is null or v_owner = v_uid or public.account_linked(v_uid, v_owner);
    insert into public.listing_events (listing_id, owner_id, viewer_id, viewer_key, event_type)
    values (v_listing, v_owner, v_uid, v_key, v_type);
    if v_type = 'view' then
      insert into public.listing_counters (listing_id, views) values (v_listing, 1)
        on conflict (listing_id) do update set views = public.listing_counters.views + 1;
    elsif v_type in ('message_click', 'whatsapp_click') then
      insert into public.listing_counters (listing_id, contacts) values (v_listing, 1)
        on conflict (listing_id) do update set contacts = public.listing_counters.contacts + 1;
    end if;
  end loop;
end $$;
grant execute on function public.track_events(jsonb) to anon, authenticated;

-- Chats: not with yourself, a linked account, or while suspended.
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
  if public.is_suspended(v_uid) then raise exception 'account_suspended'; end if;
  if public.account_linked(v_uid, l.owner_id) then raise exception 'linked_account'; end if;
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

-- 5. Deals: the seller marks a listing sold to a chat partner, the buyer confirms ----------------------
create table if not exists public.deals (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid references public.listings(id) on delete set null,
  conversation_id uuid references public.conversations(id) on delete set null,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  listing_title text,
  price numeric(12, 2),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'declined', 'cancelled')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  check (seller_id <> buyer_id)
);
create unique index if not exists deals_listing_open_idx on public.deals (listing_id) where status in ('pending', 'confirmed');
create index if not exists deals_buyer_idx on public.deals (buyer_id, created_at desc);
create index if not exists deals_seller_idx on public.deals (seller_id, created_at desc);
alter table public.deals enable row level security;
drop policy if exists deals_read_own on public.deals;
create policy deals_read_own on public.deals for select to authenticated using (buyer_id = auth.uid() or seller_id = auth.uid());
revoke insert, update, delete on public.deals from authenticated, anon;

create or replace function public.mark_sold_to(p_listing uuid, p_buyer uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  l public.listings;
  c public.conversations;
  d uuid;
  v_name text;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into l from public.listings where id = p_listing and owner_id = v_uid;
  if not found then raise exception 'listing_unavailable'; end if;
  if l.status <> 'active' then raise exception 'listing_not_active'; end if;
  if p_buyer is null or p_buyer = v_uid then raise exception 'invalid_buyer'; end if;
  select * into c from public.conversations where listing_id = p_listing and buyer_id = p_buyer;
  if not found or not public.has_real_conversation(v_uid, p_buyer) then raise exception 'deal_requires_chat'; end if;
  if public.account_linked(v_uid, p_buyer) then raise exception 'linked_account'; end if;
  if public.is_suspended(v_uid) or public.is_suspended(p_buyer) then raise exception 'account_suspended'; end if;
  if exists (select 1 from public.user_blocks b
             where (b.blocker_id = v_uid and b.blocked_id = p_buyer) or (b.blocker_id = p_buyer and b.blocked_id = v_uid)) then
    raise exception 'blocked';
  end if;
  perform public.rate_limit_hit('deal:' || v_uid::text, 30, 86400);
  insert into public.deals (listing_id, conversation_id, seller_id, buyer_id, listing_title, price)
  values (l.id, c.id, v_uid, p_buyer, l.title, l.price) returning id into d;
  update public.listings set status = 'sold' where id = l.id;
  select coalesce(seller_display_name, full_name, 'The seller') into v_name from public.profiles where id = v_uid;
  perform public.notify_user(p_buyer, 'Confirm your purchase',
    v_name || ' marked "' || l.title || '" as sold to you. Confirm it so you can review the seller.',
    jsonb_build_object('route', 'conversation', 'kind', 'deal', 'conversation_id', c.id, 'deal_id', d), 'deal:' || d::text);
  perform public.audit_event(v_uid, 'deal_created', 'deal', d::text, jsonb_build_object('listing', l.id, 'buyer', p_buyer));
  return d;
end $$;
grant execute on function public.mark_sold_to(uuid, uuid) to authenticated;

create or replace function public.confirm_deal(p_deal uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  d public.deals;
  v_name text;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into d from public.deals where id = p_deal and buyer_id = v_uid and status = 'pending';
  if not found then raise exception 'deal_not_found'; end if;
  select coalesce(full_name, username, 'The buyer') into v_name from public.profiles where id = v_uid;
  if p_accept then
    update public.deals set status = 'confirmed', decided_at = now() where id = d.id;
    perform public.notify_user(d.seller_id, 'Purchase confirmed', v_name || ' confirmed buying "' || coalesce(d.listing_title, 'your listing') || '". They can now review you.',
      jsonb_build_object('route', 'conversation', 'kind', 'deal', 'conversation_id', d.conversation_id, 'deal_id', d.id), 'dealok:' || d.id::text);
  else
    update public.deals set status = 'declined', decided_at = now() where id = d.id;
    update public.listings set status = case when public.user_has_access(d.seller_id) then 'active' else 'archived' end
     where id = d.listing_id and status = 'sold';
    perform public.notify_user(d.seller_id, 'Purchase not confirmed', v_name || ' said they did not buy "' || coalesce(d.listing_title, 'your listing') || '". The listing is live again.',
      jsonb_build_object('route', 'conversation', 'kind', 'deal', 'conversation_id', d.conversation_id, 'deal_id', d.id), 'dealno:' || d.id::text);
  end if;
  perform public.audit_event(v_uid, case when p_accept then 'deal_confirmed' else 'deal_declined' end, 'deal', d.id::text, '{}'::jsonb);
end $$;
grant execute on function public.confirm_deal(uuid, boolean) to authenticated;

create or replace function public.cancel_deal(p_deal uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  d public.deals;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into d from public.deals where id = p_deal and seller_id = v_uid and status = 'pending';
  if not found then raise exception 'deal_not_found'; end if;
  update public.deals set status = 'cancelled', decided_at = now() where id = d.id;
  update public.listings set status = case when public.user_has_access(v_uid) then 'active' else 'archived' end
   where id = d.listing_id and status = 'sold';
  perform public.audit_event(v_uid, 'deal_cancelled', 'deal', d.id::text, '{}'::jsonb);
end $$;
grant execute on function public.cancel_deal(uuid) to authenticated;

-- Chat partners a seller can pick when marking a listing sold.
drop function if exists public.chat_partners(uuid);
create or replace function public.chat_partners(p_listing uuid)
returns table (buyer_id uuid, name text, avatar_path text, verified boolean, last_message_at timestamptz, replied boolean)
language sql stable security definer set search_path = public as $$
  select c.buyer_id, coalesce(p.full_name, p.username, 'Student'), p.avatar_path, (p.verification_status = 'verified'),
         c.last_message_at, public.has_real_conversation(c.seller_id, c.buyer_id)
  from public.conversations c
  join public.listings l on l.id = c.listing_id and l.owner_id = auth.uid()
  join public.profiles p on p.id = c.buyer_id
  where c.listing_id = p_listing and c.seller_id = auth.uid()
    and not public.account_linked(c.seller_id, c.buyer_id)
  order by c.last_message_at desc nulls last;
$$;
grant execute on function public.chat_partners(uuid) to authenticated;

-- The latest deal in a conversation, shown as a card in the chat.
drop function if exists public.deal_for_conversation(uuid);
create or replace function public.deal_for_conversation(p_conv uuid)
returns table (id uuid, status text, seller_id uuid, buyer_id uuid, listing_title text)
language sql stable security definer set search_path = public as $$
  select d.id, d.status, d.seller_id, d.buyer_id, d.listing_title
  from public.deals d
  where d.conversation_id = p_conv and (d.buyer_id = auth.uid() or d.seller_id = auth.uid())
  order by d.created_at desc limit 1;
$$;
grant execute on function public.deal_for_conversation(uuid) to authenticated;

drop function if exists public.reviewable_deals(uuid);
create or replace function public.reviewable_deals(p_seller uuid)
returns table (id uuid, listing_id uuid, listing_title text)
language sql stable security definer set search_path = public as $$
  select d.id, d.listing_id, d.listing_title from public.deals d
  where d.buyer_id = auth.uid() and d.seller_id = p_seller and d.status = 'confirmed'
    and not exists (select 1 from public.reviews r where r.deal_id = d.id)
  order by d.decided_at desc;
$$;
grant execute on function public.reviewable_deals(uuid) to authenticated;

-- 6. Reviews: only for a confirmed deal, one per deal, weighted ratings --------------------------------
alter table public.reviews add column if not exists deal_id uuid references public.deals(id) on delete set null;
alter table public.reviews add column if not exists status text not null default 'published' check (status in ('published', 'held', 'removed'));
alter table public.reviews drop constraint if exists reviews_seller_id_reviewer_id_key;
create unique index if not exists reviews_deal_key on public.reviews (deal_id) where deal_id is not null;
create index if not exists reviews_pair_idx on public.reviews (reviewer_id, seller_id);

-- Reviews are written through submit_review() only.
drop policy if exists reviews_insert on public.reviews;
drop policy if exists reviews_update_own on public.reviews;
revoke insert, update on public.reviews from authenticated, anon;

create or replace function public.enforce_clean_text_cols() returns trigger
language plpgsql security definer set search_path = public as $$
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
  elsif tg_table_name = 'reports' then
    perform public.rate_limit_hit('report:' || new.reporter_id::text, 10, 86400);
  end if;
  return new;
end $$;

create or replace function public.review_update_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.seller_id <> old.seller_id or new.reviewer_id <> old.reviewer_id
     or new.listing_id is distinct from old.listing_id or new.deal_id is distinct from old.deal_id then
    raise exception 'review_locked' using errcode = '23514';
  end if;
  if not public.text_is_clean(new.comment) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  return new;
end $$;

-- Weighted rating: newer accounts count for less, verified reviewers for a little more, and a
-- prior of 3 reviews at 4.0 stops one 5 star review from outranking forty good ones.
drop function if exists public.seller_rating(uuid);
create or replace function public.seller_rating(p_seller uuid) returns table (average numeric, total int)
language sql stable security definer set search_path = public as $$
  with r as (
    select rv.rating::numeric as rating,
           (case when extract(epoch from (rv.created_at - p.created_at)) / 86400 < 7 then 0.4
                 when extract(epoch from (rv.created_at - p.created_at)) / 86400 < 30 then 0.7
                 else 1.0 end)
           * (case when p.verification_status = 'verified' then 1.15 else 1.0 end) as w
    from public.reviews rv join public.profiles p on p.id = rv.reviewer_id
    where rv.seller_id = p_seller and rv.status = 'published'
  )
  select case when count(*) = 0 then 0::numeric
              else round((coalesce(sum(w * rating), 0) + 3 * 4.0) / (coalesce(sum(w), 0) + 3), 1) end,
         count(*)::int
  from r;
$$;

create or replace function public.submit_review(p_deal uuid, p_rating int, p_comment text default null) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  d public.deals;
  v_status text := 'published';
  v_comment text := nullif(btrim(coalesce(p_comment, '')), '');
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into d from public.deals where id = p_deal and buyer_id = v_uid and status = 'confirmed';
  if not found then raise exception 'review_requires_deal'; end if;
  if p_rating is null or p_rating not between 1 and 5 then raise exception 'invalid_rating'; end if;
  if exists (select 1 from public.reviews where deal_id = d.id) then raise exception 'already_reviewed'; end if;
  if public.account_linked(v_uid, d.seller_id) then raise exception 'linked_account'; end if;
  if public.is_suspended(v_uid) then raise exception 'account_suspended'; end if;
  if (select count(*) from public.reviews where reviewer_id = v_uid and seller_id = d.seller_id) >= 3 then
    raise exception 'review_pair_limit';
  end if;
  -- Held for checking, not shown publicly or counted until someone looks at it.
  if exists (select 1 from public.reviews where reviewer_id = d.seller_id and seller_id = v_uid) then
    v_status := 'held';
    perform public.raise_flag(v_uid, 'reciprocal_review', 20, 'Reviews each other with the same seller', jsonb_build_object('seller', d.seller_id, 'deal', d.id));
  elsif public.user_risk(v_uid) >= 50 then
    v_status := 'held';
  end if;
  insert into public.reviews (seller_id, reviewer_id, listing_id, deal_id, rating, comment, status)
  values (d.seller_id, v_uid, d.listing_id, d.id, p_rating, v_comment, v_status);
  return v_status;
end $$;
grant execute on function public.submit_review(uuid, int, text) to authenticated;

drop function if exists public.seller_reviews(uuid, timestamptz, int);
create or replace function public.seller_reviews(p_seller uuid, p_after timestamptz default null, p_limit int default 10)
returns table (id uuid, reviewer_id uuid, rating int, comment text, created_at timestamptz, reviewer_name text, reviewer_verified boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.reviewer_id, r.rating, r.comment, r.created_at, coalesce(p.full_name, p.username, 'Student'),
         (p.verification_status = 'verified')
  from public.reviews r join public.profiles p on p.id = r.reviewer_id
  where r.seller_id = p_seller and r.status = 'published' and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 30);
$$;
grant execute on function public.seller_reviews(uuid, timestamptz, int) to anon, authenticated;

create or replace function public.recommendation_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce((select allow_recommendations from public.profiles where id = new.recommended_id), false) then
    raise exception 'recommendations_disabled' using errcode = '23514';
  end if;
  if public.account_linked(new.recommender_id, new.recommended_id) then
    raise exception 'linked_account' using errcode = '23514';
  end if;
  if not public.has_real_conversation(new.recommender_id, new.recommended_id) then
    raise exception 'recommend_requires_contact' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('recommend:' || new.recommender_id::text, 20, 86400);
  return new;
end $$;

-- The functions that show ratings now use the weighted rating and hide blocked people.
create or replace function public.public_profile(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  s public.profiles;
  v_uid uuid := auth.uid();
  avg_r numeric;
  cnt_r int;
  rec int;
  lst int;
  me boolean := (v_uid is not null and v_uid = p_user);
begin
  select * into s from public.profiles where id = p_user and profile_completed;
  if not found then return null; end if;
  select sr.average, sr.total into avg_r, cnt_r from public.seller_rating(p_user) sr;
  select count(*) into rec from public.recommendations where recommended_id = p_user;
  select count(*) into lst from public.listings l where l.owner_id = p_user and l.status = 'active' and public.user_has_access(p_user);

  return jsonb_build_object(
    'id', s.id,
    'name', case when s.role = 'seller' and s.seller_display_name is not null then s.seller_display_name else coalesce(s.full_name, s.username) end,
    'username', s.username, 'bio', s.bio, 'avatar_path', s.avatar_path, 'cover_path', s.cover_path,
    'verified', (s.verification_status = 'verified'), 'joined', s.created_at, 'is_seller', (s.role = 'seller'),
    'college', case when s.show_university or me then (select name from public.colleges where id = s.college_id) end,
    'campus', case when s.show_university or me then (select name from public.campuses where id = s.campus_id) end,
    'rating_avg', round(avg_r, 1), 'rating_count', cnt_r, 'recommend_count', rec, 'listing_count', lst,
    'is_me', me,
    'i_recommend', (v_uid is not null and exists (select 1 from public.recommendations where recommender_id = v_uid and recommended_id = p_user)),
    'allow_recommendations', s.allow_recommendations,
    'can_recommend', (v_uid is not null and not me and s.allow_recommendations and public.has_real_conversation(v_uid, p_user) and not public.account_linked(v_uid, p_user)),
    'i_blocked', (v_uid is not null and exists (select 1 from public.user_blocks where blocker_id = v_uid and blocked_id = p_user))
  );
end $$;
grant execute on function public.public_profile(uuid) to anon, authenticated;

create or replace function public.get_listing_detail(p_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  l public.listings;
  s public.profiles;
  v_uid uuid := auth.uid();
  avg_r numeric;
  cnt_r int;
begin
  perform public.rate_limit_hit('detail:' || coalesce(v_uid::text, 'ip:' || coalesce(public.client_ip(), 'unknown')), case when v_uid is null then 150 else 240 end, 60);
  select * into l from public.listings where id = p_id;
  if not found then return null; end if;
  if v_uid is not null and l.owner_id <> v_uid and exists (
    select 1 from public.user_blocks ub
    where (ub.blocker_id = v_uid and ub.blocked_id = l.owner_id) or (ub.blocker_id = l.owner_id and ub.blocked_id = v_uid)) then
    return null;
  end if;
  if not (l.owner_id = v_uid or (l.status = 'active' and public.user_has_access(l.owner_id))) then
    return null;
  end if;
  select * into s from public.profiles where id = l.owner_id;
  select sr.average, sr.total into avg_r, cnt_r from public.seller_rating(l.owner_id) sr;

  return jsonb_build_object(
    'id', l.id, 'type', l.type, 'title', l.title, 'description', l.description,
    'price', l.price, 'currency', l.currency, 'negotiable', l.negotiable,
    'condition', l.condition, 'pricing_model', l.pricing_model, 'quantity', l.quantity,
    'availability', l.availability, 'status', l.status, 'created_at', l.created_at,
    'latitude', l.latitude, 'longitude', l.longitude, 'location_label', l.location_label,
    'image_paths', l.image_paths, 'thumb_paths', l.thumb_paths,
    'category_id', l.category_id, 'subcategory_id', l.subcategory_id,
    'college_id', l.college_id, 'campus_id', l.campus_id,
    'category', (select name from public.categories where id = l.category_id),
    'subcategory', (select name from public.categories where id = l.subcategory_id),
    'college', (select name from public.colleges where id = l.college_id),
    'campus', (select name from public.campuses where id = l.campus_id),
    'is_owner', (l.owner_id = v_uid),
    'is_favorite', (v_uid is not null and exists (select 1 from public.favorites where user_id = v_uid and listing_id = l.id)),
    'seller', jsonb_build_object(
      'id', s.id, 'name', coalesce(s.seller_display_name, s.full_name), 'username', s.username,
      'avatar_path', s.avatar_path, 'verified', (s.verification_status = 'verified'),
      'joined', s.created_at, 'rating_avg', round(avg_r, 1), 'rating_count', cnt_r)
  );
end $$;
grant execute on function public.get_listing_detail(uuid) to anon, authenticated;

create or replace function public.seller_dashboard(p_days int default 30) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  d int := case when p_days in (7, 30, 90) then p_days else 30 end;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => d - 1);
  v_prev_from timestamptz := date_trunc('day', now()) - make_interval(days => 2 * d - 1);
  series jsonb;
  cur jsonb;
  prev jsonb;
  counts jsonb;
  top jsonb;
  rating_avg numeric;
  rating_count bigint;
  recs bigint;
begin
  if v_uid is null then raise exception 'auth_required'; end if;

  select jsonb_agg(jsonb_build_object(
    'day', g.day::date,
    'views', coalesce(x.views, 0), 'contacts', coalesce(x.contacts, 0), 'favorites', coalesce(x.favs, 0)
  ) order by g.day)
  into series
  from generate_series(v_from, date_trunc('day', now()), interval '1 day') as g(day)
  left join (
    select date_trunc('day', created_at) as day,
           count(*) filter (where event_type = 'view') as views,
           count(*) filter (where event_type in ('message_click', 'whatsapp_click')) as contacts,
           count(*) filter (where event_type = 'favorite') as favs
    from public.listing_events where owner_id = v_uid and created_at >= v_from group by 1
  ) x on x.day = g.day;

  select
    jsonb_build_object(
      'views', count(*) filter (where event_type = 'view' and created_at >= v_from),
      'unique_viewers', count(distinct viewer_key) filter (where event_type = 'view' and created_at >= v_from),
      'contacts', count(*) filter (where event_type in ('message_click', 'whatsapp_click') and created_at >= v_from),
      'favorites', count(*) filter (where event_type = 'favorite' and created_at >= v_from),
      'conversations', count(*) filter (where event_type = 'conversation' and created_at >= v_from),
      'shares', count(*) filter (where event_type = 'share' and created_at >= v_from)
    ),
    jsonb_build_object(
      'views', count(*) filter (where event_type = 'view' and created_at < v_from),
      'unique_viewers', count(distinct viewer_key) filter (where event_type = 'view' and created_at < v_from),
      'contacts', count(*) filter (where event_type in ('message_click', 'whatsapp_click') and created_at < v_from),
      'favorites', count(*) filter (where event_type = 'favorite' and created_at < v_from),
      'conversations', count(*) filter (where event_type = 'conversation' and created_at < v_from),
      'shares', count(*) filter (where event_type = 'share' and created_at < v_from)
    )
  into cur, prev
  from public.listing_events
  where owner_id = v_uid and created_at >= v_prev_from;

  select jsonb_build_object(
    'active', count(*) filter (where status = 'active'),
    'sold', count(*) filter (where status = 'sold'),
    'archived', count(*) filter (where status = 'archived'),
    'products', count(*) filter (where type = 'product'),
    'services', count(*) filter (where type = 'service')
  ) into counts
  from public.listings where owner_id = v_uid and status <> 'draft';

  select coalesce(jsonb_agg(row_to_json(t) order by t.views desc, t.title), '[]'::jsonb) into top from (
    select l.id, l.title, l.type, l.status, l.price, l.thumb_paths[1] as thumb,
           count(e.*) filter (where e.event_type = 'view') as views,
           count(e.*) filter (where e.event_type in ('message_click', 'whatsapp_click')) as contacts,
           count(e.*) filter (where e.event_type = 'favorite') as favorites
    from public.listings l
    left join public.listing_events e on e.listing_id = l.id and e.created_at >= v_from
    where l.owner_id = v_uid and l.status in ('active', 'sold')
    group by l.id order by count(e.*) filter (where e.event_type = 'view') desc, l.title limit 5
  ) t;

  select sr.average, sr.total into rating_avg, rating_count from public.seller_rating(v_uid) sr;
  select count(*) into recs from public.recommendations where recommended_id = v_uid;

  return jsonb_build_object(
    'days', d,
    'series', coalesce(series, '[]'::jsonb),
    'current', coalesce(cur, '{}'::jsonb),
    'previous', coalesce(prev, '{}'::jsonb),
    'listings', coalesce(counts, '{}'::jsonb),
    'top', top,
    'rating_avg', rating_avg,
    'rating_count', rating_count,
    'recommend_count', recs
  );
end $$;
grant execute on function public.seller_dashboard(int) to authenticated;

-- 7. Scraping limits: search is rate limited per person (or per network address for guests) and
-- blocked people are hidden from each other. The core function is not callable from the API.
drop function if exists public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid, boolean, int);
create or replace function public.search_listings_core(
  p_query text default null, p_category uuid default null, p_college uuid default null, p_campus uuid default null,
  p_min_price numeric default null, p_max_price numeric default null, p_condition text default null, p_type text default null,
  p_verified_only boolean default false, p_sort text default 'newest',
  p_lat double precision default null, p_lng double precision default null,
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20,
  p_owner uuid default null,
  p_negotiable boolean default false, p_posted_within int default null
) returns setof public.listing_card
language plpgsql stable security definer set search_path = public as $$
declare
  v_sort text := case when p_sort in ('newest', 'price_asc', 'price_desc', 'popular', 'nearest') then p_sort else 'newest' end;
  v_q text := nullif(btrim(coalesce(p_query, '')), '');
  v_like text;
  v_limit int := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_uid uuid := auth.uid();
begin
  if v_sort = 'nearest' and (p_lat is null or p_lng is null) then v_sort := 'newest'; end if;
  if v_q is not null then
    v_like := '%' || replace(replace(replace(v_q, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  end if;

  return query
  with raw as (
    select l.id, l.title, l.price, l.currency, l.negotiable, l.type, l.image_paths, l.thumb_paths, l.created_at,
           (pr.verification_status = 'verified') as seller_verified,
           (v_uid is not null and exists (select 1 from public.favorites f where f.user_id = v_uid and f.listing_id = l.id)) as is_favorite,
           case when p_lat is not null and p_lng is not null and l.latitude is not null then
             6371 * 2 * asin(sqrt(least(1, power(sin(radians(l.latitude - p_lat) / 2), 2)
               + cos(radians(p_lat)) * cos(radians(l.latitude)) * power(sin(radians(l.longitude - p_lng) / 2), 2))))
           end as distance_km,
           coalesce(c.views, 0) + 4 * coalesce(c.favorites, 0) + 6 * coalesce(c.contacts, 0) as popularity
    from public.listings l
    join public.profiles pr on pr.id = l.owner_id
    left join public.listing_counters c on c.listing_id = l.id
    where l.status = 'active'
      and public.user_has_access(l.owner_id)
      and (p_category is null or l.category_id = p_category or l.subcategory_id = p_category)
      and (p_college is null or l.college_id = p_college)
      and (p_campus is null or l.campus_id = p_campus)
      and (p_min_price is null or l.price >= p_min_price)
      and (p_max_price is null or l.price <= p_max_price)
      and (p_condition is null or l.condition = p_condition)
      and (p_type is null or l.type = p_type)
      and (p_owner is null or l.owner_id = p_owner)
      and (auth.uid() is null or not exists (
            select 1 from public.user_blocks ub
            where (ub.blocker_id = auth.uid() and ub.blocked_id = l.owner_id)
               or (ub.blocker_id = l.owner_id and ub.blocked_id = auth.uid())))
      and (not coalesce(p_negotiable, false) or l.negotiable)
      and (p_posted_within is null or l.created_at >= now() - make_interval(days => least(greatest(p_posted_within, 1), 365)))
      and (not coalesce(p_verified_only, false) or pr.verification_status = 'verified')
      and (v_q is null
           or l.title ilike v_like escape '\'
           or l.title % v_q
           or word_similarity(v_q, l.title) > 0.4
           or to_tsvector('simple', l.title || ' ' || coalesce(l.description, '')) @@ plainto_tsquery('simple', v_q))
  ), keyed as (
    select raw.*,
      case v_sort
        when 'newest' then -(extract(epoch from raw.created_at))::double precision
        when 'price_asc' then coalesce(raw.price, 1e12)::double precision
        when 'price_desc' then -(coalesce(raw.price, -1))::double precision
        when 'popular' then -(raw.popularity)::double precision
        else coalesce(raw.distance_km, 1e9)
      end as sk
    from raw
  )
  select k.id, k.title, k.price, k.currency, k.negotiable, k.type, k.image_paths, k.thumb_paths, k.created_at,
         k.seller_verified, k.is_favorite, k.distance_km, k.sk
  from keyed k
  where p_after_key is null or (k.sk, k.id) > (p_after_key, p_after_id)
  order by k.sk, k.id
  limit v_limit;
end $$;
revoke all on function public.search_listings_core(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid, boolean, int) from public, anon, authenticated;
create or replace function public.search_listings(
  p_query text default null, p_category uuid default null, p_college uuid default null, p_campus uuid default null,
  p_min_price numeric default null, p_max_price numeric default null, p_condition text default null, p_type text default null,
  p_verified_only boolean default false, p_sort text default 'newest',
  p_lat double precision default null, p_lng double precision default null,
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20,
  p_owner uuid default null,
  p_negotiable boolean default false, p_posted_within int default null
) returns setof public.listing_card
language plpgsql volatile security definer set search_path = public as $$
declare
  v_key text := coalesce(auth.uid()::text, 'ip:' || coalesce(public.client_ip(), 'unknown'));
begin
  -- Guests share mobile network addresses, so their limit is generous but still stops scrapers.
  perform public.rate_limit_hit('search:' || v_key, case when auth.uid() is null then 60 else 120 end, 60);
  perform public.rate_limit_hit('searchday:' || v_key, case when auth.uid() is null then 1500 else 6000 end, 86400);
  return query select * from public.search_listings_core(
    p_query => p_query,
    p_category => p_category,
    p_college => p_college,
    p_campus => p_campus,
    p_min_price => p_min_price,
    p_max_price => p_max_price,
    p_condition => p_condition,
    p_type => p_type,
    p_verified_only => p_verified_only,
    p_sort => p_sort,
    p_lat => p_lat,
    p_lng => p_lng,
    p_after_key => p_after_key,
    p_after_id => p_after_id,
    p_limit => p_limit,
    p_owner => p_owner,
    p_negotiable => p_negotiable,
    p_posted_within => p_posted_within);
end $$;
grant execute on function public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int, uuid, boolean, int) to anon, authenticated;

-- 8. Spam and plan rules ------------------------------------------------------------------------------
create or replace function public.validate_listing_media() returns trigger
language plpgsql security definer set search_path = public as $$
declare p text;
begin
  foreach p in array new.image_paths || new.thumb_paths loop
    if p !~ ('^' || new.owner_id::text || '/[A-Za-z0-9._/-]+$') or p like '%..%' then
      raise exception 'invalid_media_path' using errcode = '23514';
    end if;
  end loop;
  if cardinality(new.image_paths) <> cardinality(new.thumb_paths) then
    raise exception 'invalid_media_path' using errcode = '23514';
  end if;
  if tg_op = 'INSERT' then
    perform public.rate_limit_hit('post:' || new.owner_id::text, 20, 86400);
  end if;
  return new;
end $$;

-- The same title and price from the same seller within a week is a duplicate.
create or replace function public.listing_spam_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'active' and exists (
    select 1 from public.listings l
    where l.owner_id = new.owner_id and l.id <> new.id and l.status = 'active'
      and lower(btrim(l.title)) = lower(btrim(new.title)) and l.price is not distinct from new.price
      and l.created_at > now() - interval '7 days'
  ) then
    raise exception 'duplicate_listing' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists listings_spam on public.listings;
create trigger listings_spam before insert on public.listings for each row execute function public.listing_spam_guard();

-- A seller without a running plan, or a suspended one, cannot put a listing back on sale.
create or replace function public.listing_access_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'active' and old.status is distinct from 'active' and not public.user_has_access(new.owner_id) then
    raise exception 'plan_required' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists listings_access on public.listings;
create trigger listings_access before update on public.listings for each row execute function public.listing_access_guard();

-- 9. Chat: advance payment warnings -----------------------------------------------------------------------
alter table public.messages add column if not exists payment_warning boolean not null default false;
create or replace function public.message_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.text_is_clean(new.body) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  if public.is_suspended(new.sender_id) then raise exception 'account_suspended'; end if;
  perform public.rate_limit_hit('msg:' || new.sender_id::text, 30, 60);
  new.delivered_at := null;
  new.read_at := null;
  new.payment_warning := coalesce(new.body ~* '(advance|deposit|up-?front|pay (me )?first|send (me )?(the )?(money|cash|payment)|airtel ?money|mpamba|western union|before (you )?(see|meet|collect))', false);
  if new.payment_warning then
    select count(*) into n from public.messages m
     where m.sender_id = new.sender_id and m.payment_warning and m.created_at > now() - interval '24 hours';
    if n >= 2 then
      perform public.raise_flag(new.sender_id, 'payment_pressure', 20, 'Repeated advance payment requests in chat', jsonb_build_object('conversation', new.conversation_id));
    end if;
  end if;
  return new;
end $$;

-- 10. Reports and role changes are logged ---------------------------------------------------------------
create or replace function public.report_audit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.audit_event(new.reporter_id, 'report_created', 'report', new.id::text,
    jsonb_build_object('target_type', new.target_type, 'target_id', new.target_id, 'reason', new.reason));
  return new;
end $$;
drop trigger if exists reports_audit on public.reports;
create trigger reports_audit after insert on public.reports for each row execute function public.report_audit();

create or replace function public.profile_role_audit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role or new.seller_setup_completed is distinct from old.seller_setup_completed then
    perform public.audit_event(new.id, 'role_changed', 'profile', new.id::text,
      jsonb_build_object('from', old.role, 'to', new.role, 'seller_setup', new.seller_setup_completed));
  end if;
  return new;
end $$;
drop trigger if exists profiles_role_audit on public.profiles;
create trigger profiles_role_audit after update on public.profiles for each row execute function public.profile_role_audit();

-- 11. Moderation (run in the Supabase SQL editor or with the service role) ----------------------------
create or replace function public.moderate_issue_strike(p_user uuid, p_level text, p_reason text, p_days int default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare s uuid;
begin
  if p_level not in ('warning', 'content_removed', 'suspension') then raise exception 'invalid_level'; end if;
  insert into public.strikes (user_id, level, reason, issued_by, expires_at)
  values (p_user, p_level, p_reason, auth.uid(), case when p_days is null then null else now() + make_interval(days => p_days) end)
  returning id into s;
  if p_level = 'suspension' then
    update public.profiles set suspended_until = coalesce(now() + make_interval(days => p_days), 'infinity'::timestamptz) where id = p_user;
  end if;
  update public.risk_flags set status = 'actioned', reviewed_at = now(), updated_at = now() where user_id = p_user and status in ('open', 'reviewing');
  perform public.notify_user(p_user,
    case p_level when 'warning' then 'Warning on your account' when 'content_removed' then 'Content removed' else 'Account suspended' end,
    p_reason || ' You can appeal from your account.', jsonb_build_object('route', 'notifications', 'kind', 'strike', 'strike_id', s), 'strike:' || s::text);
  perform public.audit_event(auth.uid(), 'strike_' || p_level, 'profile', p_user::text, jsonb_build_object('strike', s, 'reason', p_reason, 'days', p_days));
  return s;
end $$;

create or replace function public.moderate_remove_listing(p_listing uuid, p_reason text) returns uuid
language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  select owner_id into o from public.listings where id = p_listing;
  if o is null then raise exception 'listing_unavailable'; end if;
  update public.listings set status = 'archived' where id = p_listing;
  return public.moderate_issue_strike(o, 'content_removed', p_reason, null);
end $$;

create or replace function public.moderate_decide_flag(p_flag bigint, p_status text, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_status not in ('reviewing', 'actioned', 'dismissed') then raise exception 'invalid_status'; end if;
  update public.risk_flags set status = p_status, note = p_note, reviewer_id = auth.uid(), reviewed_at = now(), updated_at = now() where id = p_flag;
  perform public.audit_event(auth.uid(), 'flag_' || p_status, 'risk_flag', p_flag::text, jsonb_build_object('note', p_note));
end $$;

create or replace function public.moderate_decide_review(p_review uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_status not in ('published', 'removed') then raise exception 'invalid_status'; end if;
  update public.reviews set status = p_status where id = p_review;
  perform public.audit_event(auth.uid(), 'review_' || p_status, 'review', p_review::text, '{}'::jsonb);
end $$;

create or replace function public.moderate_decide_appeal(p_strike uuid, p_overturn boolean) returns void
language plpgsql security definer set search_path = public as $$
declare s public.strikes;
begin
  select * into s from public.strikes where id = p_strike and appeal_status = 'submitted';
  if not found then raise exception 'appeal_not_found'; end if;
  update public.strikes set appeal_status = case when p_overturn then 'overturned' else 'upheld' end, decided_at = now() where id = s.id;
  if p_overturn and s.level = 'suspension' then
    update public.profiles set suspended_until = null where id = s.user_id;
  end if;
  perform public.notify_user(s.user_id, 'Appeal decided', case when p_overturn then 'Your appeal was accepted.' else 'Your appeal was reviewed and the decision stands.' end,
    jsonb_build_object('route', 'notifications', 'kind', 'strike', 'strike_id', s.id), 'appeal:' || s.id::text);
  perform public.audit_event(auth.uid(), 'appeal_decided', 'strike', s.id::text, jsonb_build_object('overturned', p_overturn));
end $$;

-- Users can see their strikes and appeal once.
create or replace function public.appeal_strike(p_strike uuid, p_message text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  if not public.text_is_clean(p_message) then raise exception 'content_not_allowed' using errcode = '23514'; end if;
  perform public.rate_limit_hit('appeal:' || auth.uid()::text, 5, 86400);
  update public.strikes set appeal_status = 'submitted', appeal_message = left(p_message, 1000), appeal_at = now()
   where id = p_strike and user_id = auth.uid() and appeal_status = 'none';
  if not found then raise exception 'appeal_not_available'; end if;
  perform public.audit_event(auth.uid(), 'appeal_submitted', 'strike', p_strike::text, '{}'::jsonb);
end $$;
grant execute on function public.appeal_strike(uuid, text) to authenticated;

drop function if exists public.my_strikes();
create or replace function public.my_strikes()
returns table (id uuid, level text, reason text, issued_at timestamptz, appeal_status text, suspended_until timestamptz)
language sql stable security definer set search_path = public as $$
  select s.id, s.level, s.reason, s.issued_at, s.appeal_status, p.suspended_until
  from public.strikes s join public.profiles p on p.id = s.user_id
  where s.user_id = auth.uid() order by s.issued_at desc limit 20;
$$;
grant execute on function public.my_strikes() to authenticated;

-- 12. Scans and the moderation dashboard ---------------------------------------------------------------------
create or replace function public.run_abuse_scan() returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  -- Accounts that used up a daily cap on contact reveals, new chats or posting.
  for r in
    select split_part(key, ':', 1) as kind, split_part(key, ':', 2) as uid, hits
    from public.rate_limits
    where bucket > now() - interval '1 day'
      and split_part(key, ':', 1) in ('contact', 'newchat', 'post')
      and split_part(key, ':', 2) ~ '^[0-9a-f-]{36}$'
      and hits >= case split_part(key, ':', 1) when 'contact' then 40 when 'newchat' then 30 else 20 end
  loop
    perform public.raise_flag(r.uid::uuid,
      case r.kind when 'contact' then 'contact_scraping' when 'newchat' then 'chat_spam' else 'listing_spam' end,
      25, 'Reached the daily limit', jsonb_build_object('hits', r.hits));
  end loop;
  -- Listings or people reported by several different users in a day.
  for r in
    select coalesce(l.owner_id, case when rp.target_type = 'user' then rp.target_id end) as uid, count(distinct rp.reporter_id) as n
    from public.reports rp left join public.listings l on rp.target_type = 'listing' and l.id = rp.target_id
    where rp.created_at > now() - interval '1 day' and rp.target_type in ('listing', 'user')
    group by 1 having count(distinct rp.reporter_id) >= 3
  loop
    perform public.raise_flag(r.uid, 'reported_often', 25, 'Reported by several people in 24 hours', jsonb_build_object('reporters', r.n));
  end loop;
  -- Accounts sharing a phone or WhatsApp number.
  for r in
    select a.id as a, b.id as b from public.profiles a join public.profiles b on a.id < b.id
    where public.phone_key(a.phone) is not null
      and public.phone_key(a.phone) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp))
    limit 200
  loop
    perform public.raise_flag(r.a, 'linked_account', 15, 'Shares a phone number with another account', jsonb_build_object('other', r.b));
    perform public.raise_flag(r.b, 'linked_account', 15, 'Shares a phone number with another account', jsonb_build_object('other', r.a));
  end loop;
end $$;

drop view if exists public.moderation_queue;
create view public.moderation_queue as
  select f.id, f.user_id, coalesce(p.full_name, p.username) as name, f.kind, f.score, f.reason, f.status, f.details, f.created_at,
         public.user_risk(f.user_id) as total_risk
  from public.risk_flags f join public.profiles p on p.id = f.user_id
  where f.status in ('open', 'reviewing') order by f.score desc, f.created_at;

drop view if exists public.moderation_dashboard;
create view public.moderation_dashboard as
  select
    (select count(*) from public.risk_flags where status in ('open', 'reviewing')) as open_flags,
    (select count(*) from public.profiles p where public.user_risk(p.id) >= 50) as high_risk_users,
    (select count(*) from public.reports where status = 'open') as open_reports,
    (select count(*) from public.reports where created_at > now() - interval '24 hours') as reports_24h,
    (select count(*) from public.reviews where created_at > now() - interval '24 hours') as reviews_24h,
    (select count(*) from public.reviews where status = 'held') as held_reviews,
    (select count(*) from public.profiles where created_at > now() - interval '24 hours') as new_accounts_24h,
    (select count(*) from public.deals where status = 'pending') as pending_deals,
    (select count(*) from public.strikes where appeal_status = 'submitted') as open_appeals,
    (select count(*) from public.profiles where suspended_until > now()) as suspended_users;
revoke all on public.moderation_queue, public.moderation_dashboard from anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('abuse-scan', '*/10 * * * *', $job$ select public.run_abuse_scan() $job$);
  end if;
end $$;

-- 13. Internal functions are not part of the API --------------------------------------------------------------
revoke all on function public.audit_event(uuid, text, text, text, jsonb) from public, anon, authenticated;
revoke all on function public.raise_flag(uuid, text, int, text, jsonb) from public, anon, authenticated;
revoke all on function public.user_risk(uuid) from public, anon, authenticated;
revoke all on function public.notify_user(uuid, text, text, jsonb, text) from public, anon, authenticated;
revoke all on function public.account_linked(uuid, uuid) from public, anon, authenticated;
revoke all on function public.is_suspended(uuid) from public, anon, authenticated;
revoke all on function public.seller_rating(uuid) from public, anon, authenticated;
revoke all on function public.run_abuse_scan() from public, anon, authenticated;
revoke all on function public.moderate_issue_strike(uuid, text, text, int) from public, anon, authenticated;
revoke all on function public.moderate_remove_listing(uuid, text) from public, anon, authenticated;
revoke all on function public.moderate_decide_flag(bigint, text, text) from public, anon, authenticated;
revoke all on function public.moderate_decide_review(uuid, text) from public, anon, authenticated;
revoke all on function public.moderate_decide_appeal(uuid, boolean) from public, anon, authenticated;
