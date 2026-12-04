-- Stage 2: posting, discovery, chat, notifications, billing, analytics.
create extension if not exists pg_trgm;

-- Rate limiting helper ---------------------------------------------------------------
create table public.rate_limits (
  key text not null,
  bucket timestamptz not null,
  hits int not null default 0,
  primary key (key, bucket)
);

create or replace function public.rate_limit_hit(p_key text, p_max int, p_window_seconds int) returns void
language plpgsql security definer set search_path = public as $$
declare
  b timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  h int;
begin
  insert into public.rate_limits (key, bucket, hits) values (p_key, b, 1)
  on conflict (key, bucket) do update set hits = public.rate_limits.hits + 1
  returning hits into h;
  if h > p_max then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
end $$;
revoke all on function public.rate_limit_hit(text, int, int) from public, anon, authenticated;

-- Listings: new columns -----------------------------------------------------------------
alter table public.listings
  add column pricing_model text check (pricing_model is null or pricing_model in ('fixed', 'hourly', 'daily', 'negotiable')),
  add column quantity int check (quantity is null or quantity between 0 and 100000),
  add column availability text check (availability is null or char_length(availability) <= 120),
  add column subcategory_id uuid references public.categories(id),
  add column latitude double precision check (latitude is null or latitude between -90 and 90),
  add column longitude double precision check (longitude is null or longitude between -180 and 180),
  add column location_label text check (location_label is null or char_length(location_label) <= 120),
  add column thumb_paths text[] not null default '{}' check (cardinality(thumb_paths) <= 4);
create index listings_title_trgm_idx on public.listings using gin (title gin_trgm_ops);
create index listings_price_idx on public.listings (price) where status = 'active';

create or replace function public.enforce_clean_listing() returns trigger
language plpgsql set search_path = public as $$
begin
  if not (public.text_is_clean(new.title) and public.text_is_clean(new.description)
          and public.text_is_clean(new.availability) and public.text_is_clean(new.location_label)) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  return new;
end $$;

-- Photos must live in the owner's folder; limits per post.
create or replace function public.validate_listing_media() returns trigger
language plpgsql set search_path = public as $$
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
create trigger listings_media before insert or update on public.listings
  for each row execute function public.validate_listing_media();

create table public.listing_drafts (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create trigger listing_drafts_updated_at before update on public.listing_drafts
  for each row execute function public.set_updated_at();

create table public.listing_counters (
  listing_id uuid primary key references public.listings(id) on delete cascade,
  views int not null default 0,
  favorites int not null default 0,
  contacts int not null default 0
);

-- Favorites -------------------------------------------------------------------------------
create table public.favorites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  listing_id uuid not null references public.listings(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, listing_id)
);
create index favorites_listing_idx on public.favorites (listing_id);

-- Analytics events -------------------------------------------------------------------------
create table public.listing_events (
  id bigint generated always as identity primary key,
  listing_id uuid not null references public.listings(id) on delete cascade,
  owner_id uuid not null,
  viewer_id uuid,
  viewer_key text not null,
  event_type text not null check (event_type in ('view', 'message_click', 'whatsapp_click', 'favorite', 'share', 'map_open', 'conversation')),
  created_at timestamptz not null default now()
);
create index listing_events_owner_idx on public.listing_events (owner_id, created_at desc);
create index listing_events_listing_idx on public.listing_events (listing_id, created_at desc);

create or replace function public.favorite_added() returns trigger
language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  perform public.rate_limit_hit('fav:' || new.user_id::text, 60, 60);
  select owner_id into o from public.listings where id = new.listing_id;
  insert into public.listing_counters (listing_id, favorites) values (new.listing_id, 1)
    on conflict (listing_id) do update set favorites = public.listing_counters.favorites + 1;
  if o is not null and o <> new.user_id then
    insert into public.listing_events (listing_id, owner_id, viewer_id, viewer_key, event_type)
    values (new.listing_id, o, new.user_id, new.user_id::text, 'favorite');
  end if;
  return new;
end $$;
create trigger favorites_after_insert before insert on public.favorites
  for each row execute function public.favorite_added();

create or replace function public.favorite_removed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.listing_counters set favorites = greatest(favorites - 1, 0) where listing_id = old.listing_id;
  return old;
end $$;
create trigger favorites_after_delete after delete on public.favorites
  for each row execute function public.favorite_removed();

-- Reviews and reports -------------------------------------------------------------------------
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete cascade,
  reviewer_id uuid not null references public.profiles(id) on delete cascade,
  listing_id uuid references public.listings(id) on delete set null,
  rating int not null check (rating between 1 and 5),
  comment text check (comment is null or char_length(comment) <= 500),
  created_at timestamptz not null default now(),
  unique (seller_id, reviewer_id),
  check (seller_id <> reviewer_id)
);
create index reviews_seller_idx on public.reviews (seller_id, created_at desc);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('listing', 'user', 'message')),
  target_id uuid not null,
  reason text not null check (reason in ('spam', 'scam', 'prohibited', 'offensive', 'wrong_category', 'other')),
  details text check (details is null or char_length(details) <= 500),
  status text not null default 'open' check (status in ('open', 'reviewing', 'actioned', 'dismissed')),
  created_at timestamptz not null default now()
);
create index reports_status_idx on public.reports (status, created_at);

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
    if not exists (
      select 1 from public.conversations c
      where (c.buyer_id = new.reviewer_id and c.seller_id = new.seller_id)
    ) then
      raise exception 'review_requires_contact' using errcode = '23514';
    end if;
  elsif tg_table_name = 'reports' then
    perform public.rate_limit_hit('report:' || new.reporter_id::text, 10, 86400);
  end if;
  return new;
end $$;

-- Chat -----------------------------------------------------------------------------------------
create table public.user_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid references public.listings(id) on delete set null,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  listing_title text,
  listing_image text,
  listing_price numeric(12, 2),
  last_message_at timestamptz,
  last_message_preview text,
  last_sender_id uuid,
  created_at timestamptz not null default now(),
  unique (listing_id, buyer_id),
  check (buyer_id <> seller_id)
);
create index conversations_buyer_idx on public.conversations (buyer_id, last_message_at desc);
create index conversations_seller_idx on public.conversations (seller_id, last_message_at desc);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text check (body is null or char_length(body) <= 2000),
  image_path text,
  created_at timestamptz not null default now(),
  delivered_at timestamptz,
  read_at timestamptz,
  check (body is not null or image_path is not null)
);
create index messages_conv_idx on public.messages (conversation_id, created_at desc, id desc);
create index messages_unread_idx on public.messages (conversation_id) where read_at is null;

create or replace function public.is_participant(p_conv uuid, p_uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.conversations c where c.id = p_conv and (c.buyer_id = p_uid or c.seller_id = p_uid));
$$;

create or replace function public.chat_allowed(p_conv uuid, p_uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversations c
    where c.id = p_conv and (c.buyer_id = p_uid or c.seller_id = p_uid)
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id = c.buyer_id and b.blocked_id = c.seller_id)
           or (b.blocker_id = c.seller_id and b.blocked_id = c.buyer_id)
      )
  );
$$;

create or replace function public.message_before_insert() returns trigger
language plpgsql set search_path = public as $$
begin
  if not public.text_is_clean(new.body) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('msg:' || new.sender_id::text, 30, 60);
  new.delivered_at := null;
  new.read_at := null;
  return new;
end $$;
create trigger messages_before_insert before insert on public.messages
  for each row execute function public.message_before_insert();

-- Notifications ---------------------------------------------------------------------------------
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in ('message', 'billing', 'reminder', 'verification', 'system')),
  title text not null,
  body text,
  data jsonb not null default '{}'::jsonb,
  dedupe_key text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);
create unique index notifications_dedupe_idx on public.notifications (user_id, dedupe_key) where dedupe_key is not null;

create table public.notification_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  push_enabled boolean not null default true,
  messages boolean not null default true,
  billing boolean not null default true,
  verification boolean not null default true,
  updated_at timestamptz not null default now()
);

create or replace function public.notify_user(
  p_user uuid, p_type text, p_title text, p_body text, p_data jsonb default '{}'::jsonb, p_dedupe text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare pref public.notification_preferences;
begin
  select * into pref from public.notification_preferences where user_id = p_user;
  if found then
    if (p_type = 'message' and not pref.messages)
       or (p_type in ('billing', 'reminder') and not pref.billing)
       or (p_type = 'verification' and not pref.verification) then
      return;
    end if;
  end if;
  insert into public.notifications (user_id, type, title, body, data, dedupe_key)
  values (p_user, p_type, p_title, p_body, coalesce(p_data, '{}'::jsonb), p_dedupe)
  on conflict do nothing;
end $$;
revoke all on function public.notify_user(uuid, text, text, text, jsonb, text) from public, anon, authenticated;

create or replace function public.message_after_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  c public.conversations;
  recipient uuid;
  sender_name text;
  preview text := case when new.body is not null then left(new.body, 80) else 'Photo' end;
begin
  update public.conversations
     set last_message_at = new.created_at, last_message_preview = preview, last_sender_id = new.sender_id
   where id = new.conversation_id
  returning * into c;

  recipient := case when new.sender_id = c.buyer_id then c.seller_id else c.buyer_id end;
  select coalesce(case when id = c.seller_id then seller_display_name end, full_name, 'New message')
    into sender_name from public.profiles where id = new.sender_id;

  -- One unread notification per conversation: replace the previous one.
  delete from public.notifications
   where user_id = recipient and type = 'message' and read_at is null
     and data ->> 'conversation_id' = c.id::text;
  perform public.notify_user(recipient, 'message', sender_name, preview,
    jsonb_build_object('route', 'conversation', 'conversation_id', c.id));
  return new;
end $$;
create trigger messages_after_insert after insert on public.messages
  for each row execute function public.message_after_insert();

-- Billing -----------------------------------------------------------------------------------------
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id text not null references public.plans(id),
  amount_mwk integer not null check (amount_mwk >= 0),
  charge_id text not null unique,
  status text not null default 'pending' check (status in ('pending', 'success', 'failed', 'expired')),
  operator_name text,
  mobile_last4 text,
  provider_ref text,
  failure_reason text,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);
create index payments_user_idx on public.payments (user_id, created_at desc);

create or replace function public.activate_subscription(p_payment uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  pay public.payments;
  dur int;
  base timestamptz;
  sub_id uuid;
begin
  select * into pay from public.payments where id = p_payment for update;
  if not found or pay.status = 'success' then return; end if; -- idempotent
  select duration_days into dur from public.plans where id = pay.plan_id;

  select id, greatest(now(), current_period_end) into sub_id, base
    from public.subscriptions
   where user_id = pay.user_id and status = 'active' and current_period_end > now()
   order by current_period_end desc limit 1;
  base := coalesce(base, now());

  if sub_id is null then
    insert into public.subscriptions (user_id, plan_id, status, current_period_end)
    values (pay.user_id, pay.plan_id, 'active', base + make_interval(days => dur));
  else
    update public.subscriptions set plan_id = pay.plan_id, current_period_end = base + make_interval(days => dur)
     where id = sub_id;
  end if;

  update public.payments set status = 'success', completed_at = now() where id = p_payment;
  insert into public.audit_log (actor_id, action, entity, entity_id, meta)
  values (pay.user_id, 'subscription_activated', 'payments', p_payment::text,
          jsonb_build_object('plan', pay.plan_id, 'amount', pay.amount_mwk));
  perform public.notify_user(pay.user_id, 'billing', 'Payment received',
    'Your ' || pay.plan_id || ' plan is active. Your listings are visible again.',
    jsonb_build_object('route', 'billing'));
end $$;
revoke all on function public.activate_subscription(uuid) from public, anon, authenticated;

create or replace function public.fail_payment(p_payment uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare pay public.payments;
begin
  select * into pay from public.payments where id = p_payment for update;
  if not found or pay.status <> 'pending' then return; end if;
  update public.payments set status = 'failed', failure_reason = left(p_reason, 200), completed_at = now() where id = p_payment;
  perform public.notify_user(pay.user_id, 'billing', 'Payment did not go through',
    'Your payment was not completed. You can try again from Billing.',
    jsonb_build_object('route', 'billing'));
end $$;
revoke all on function public.fail_payment(uuid, text) from public, anon, authenticated;

create or replace function public.billing_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  p public.profiles;
  s public.subscriptions;
  v_status text;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into p from public.profiles where id = v_uid;
  select * into s from public.subscriptions where user_id = v_uid order by current_period_end desc limit 1;

  if s.id is not null and s.status = 'active' and s.current_period_end > now() then
    v_status := 'active';
  elsif p.trial_ends_at > now() then
    v_status := 'trialing';
  elsif s.id is not null and s.status in ('past_due', 'canceled') then
    v_status := s.status;
  else
    v_status := 'expired';
  end if;

  return jsonb_build_object(
    'status', v_status,
    'has_access', public.user_has_access(v_uid),
    'trial_ends_at', p.trial_ends_at,
    'plan_id', s.plan_id,
    'current_period_end', s.current_period_end
  );
end $$;

-- Expiry, reminders, housekeeping. Called hourly (pg_cron or the maintenance function).
create or replace function public.run_subscription_maintenance() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  r record;
  expired int := 0;
  reminded int := 0;
begin
  -- Plans that ended.
  for r in
    update public.subscriptions set status = 'expired'
     where status = 'active' and current_period_end <= now()
    returning id, user_id
  loop
    expired := expired + 1;
    perform public.notify_user(r.user_id, 'billing', 'Your plan has ended',
      'Your listings are hidden from other students until you renew.',
      jsonb_build_object('route', 'billing'), 'sub_expired:' || r.id::text);
  end loop;

  -- Trials that ended without a paid plan.
  for r in
    select p.id from public.profiles p
     where p.trial_ends_at <= now() and p.role = 'seller'
       and not public.user_has_access(p.id)
  loop
    perform public.notify_user(r.id, 'billing', 'Your free trial has ended',
      'Choose a plan to make your listings visible again.',
      jsonb_build_object('route', 'billing'), 'trial_expired');
  end loop;

  -- Reminders: 3 days and 1 day before a paid plan ends.
  for r in
    select s.id, s.user_id, s.current_period_end from public.subscriptions s
     where s.status = 'active' and s.current_period_end > now() and s.current_period_end <= now() + interval '3 days'
  loop
    perform public.notify_user(r.user_id, 'reminder',
      case when r.current_period_end <= now() + interval '1 day' then 'Your plan ends within a day' else 'Your plan ends in 3 days' end,
      'Renew now to keep your listings visible.',
      jsonb_build_object('route', 'billing'),
      case when r.current_period_end <= now() + interval '1 day' then 'sub_1d:' else 'sub_3d:' end || r.id::text);
    reminded := reminded + 1;
  end loop;

  -- Reminders for trials that have no paid plan.
  for r in
    select p.id, p.trial_ends_at from public.profiles p
     where p.role = 'seller' and p.trial_ends_at > now() and p.trial_ends_at <= now() + interval '3 days'
       and not exists (select 1 from public.subscriptions s where s.user_id = p.id and s.status = 'active' and s.current_period_end > now())
  loop
    perform public.notify_user(r.id, 'reminder',
      case when r.trial_ends_at <= now() + interval '1 day' then 'Your free trial ends within a day' else 'Your free trial ends in 3 days' end,
      'Pick a weekly or monthly plan to keep selling.',
      jsonb_build_object('route', 'billing'),
      case when r.trial_ends_at <= now() + interval '1 day' then 'trial_1d' else 'trial_3d' end);
    reminded := reminded + 1;
  end loop;

  -- Charges that never completed.
  update public.payments set status = 'expired', completed_at = now()
   where status = 'pending' and created_at < now() - interval '20 minutes';

  delete from public.rate_limits where bucket < now() - interval '2 days';
  delete from public.listing_events where created_at < now() - interval '400 days';

  return jsonb_build_object('expired', expired, 'reminded', reminded);
end $$;
revoke all on function public.run_subscription_maintenance() from public, anon, authenticated;
grant execute on function public.run_subscription_maintenance() to service_role;

-- Verification decisions now notify the person.
create or replace function public.verification_decided() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status and new.status in ('verified', 'rejected') then
    new.reviewed_at := coalesce(new.reviewed_at, now());
    update public.profiles set verification_status = new.status where id = new.user_id;
    insert into public.audit_log (actor_id, action, entity, entity_id, meta)
    values (new.reviewer_id, 'verification_' || new.status, 'verification_requests', new.id::text,
            jsonb_build_object('user_id', new.user_id, 'reason', new.reason));
    perform public.notify_user(new.user_id, 'verification',
      case when new.status = 'verified' then 'You are verified' else 'Verification not approved' end,
      case when new.status = 'verified' then 'Your verified badge now shows across UNI-SHOP.'
           else coalesce('Reason: ' || new.reason, 'Submit clearer photos to try again.') end,
      jsonb_build_object('route', 'verification'));
  end if;
  return new;
end $$;

-- Discovery RPCs ---------------------------------------------------------------------------------
create type public.listing_card as (
  id uuid, title text, price numeric, currency text, negotiable boolean, type text,
  image_paths text[], thumb_paths text[], created_at timestamptz,
  seller_verified boolean, is_favorite boolean, distance_km double precision, sort_key double precision
);

-- Listings from sellers without an active trial or plan never appear here (same rule as RLS).
create or replace function public.search_listings(
  p_query text default null, p_category uuid default null, p_college uuid default null, p_campus uuid default null,
  p_min_price numeric default null, p_max_price numeric default null, p_condition text default null, p_type text default null,
  p_verified_only boolean default false, p_sort text default 'newest',
  p_lat double precision default null, p_lng double precision default null,
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20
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
grant execute on function public.search_listings(text, uuid, uuid, uuid, numeric, numeric, text, text, boolean, text, double precision, double precision, double precision, uuid, int) to anon, authenticated;

create or replace function public.search_suggestions(p_query text) returns setof text
language sql stable security definer set search_path = public as $$
  select t from (
    select distinct on (lower(l.title)) l.title as t, greatest(similarity(l.title, p_query), word_similarity(p_query, l.title)) as s
    from public.listings l
    where l.status = 'active' and public.user_has_access(l.owner_id)
      and char_length(btrim(p_query)) >= 2
      and (l.title ilike replace(replace(p_query, '%', ''), '_', '') || '%'
           or l.title % p_query or word_similarity(p_query, l.title) > 0.4)
    order by lower(l.title)
  ) x order by s desc limit 6;
$$;
grant execute on function public.search_suggestions(text) to anon, authenticated;

create or replace function public.related_listings(p_id uuid, p_limit int default 8) returns setof public.listing_card
language sql stable security definer set search_path = public as $$
  select s.* from public.search_listings(
    p_category => (select category_id from public.listings where id = p_id), p_limit => 20
  ) s where s.id <> p_id limit least(greatest(p_limit, 1), 20);
$$;
grant execute on function public.related_listings(uuid, int) to anon, authenticated;

create or replace function public.favorite_listings(
  p_after_key double precision default null, p_after_id uuid default null, p_limit int default 20
) returns setof public.listing_card
language sql stable security definer set search_path = public as $$
  select l.id, l.title, l.price, l.currency, l.negotiable, l.type, l.image_paths, l.thumb_paths, l.created_at,
         (pr.verification_status = 'verified'), true, null::double precision,
         (-(extract(epoch from f.created_at)))::double precision
  from public.favorites f
  join public.listings l on l.id = f.listing_id
  join public.profiles pr on pr.id = l.owner_id
  where f.user_id = auth.uid() and l.status = 'active' and public.user_has_access(l.owner_id)
    and (p_after_key is null or ((-(extract(epoch from f.created_at)))::double precision, l.id) > (p_after_key, p_after_id))
  order by 13, l.id
  limit least(greatest(p_limit, 1), 50);
$$;
grant execute on function public.favorite_listings(double precision, uuid, int) to authenticated;

create or replace function public.get_listing_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  l public.listings;
  s public.profiles;
  v_uid uuid := auth.uid();
  avg_r numeric;
  cnt_r int;
begin
  select * into l from public.listings where id = p_id;
  if not found then return null; end if;
  if not (l.owner_id = v_uid or (l.status = 'active' and public.user_has_access(l.owner_id))) then
    return null;
  end if;
  select * into s from public.profiles where id = l.owner_id;
  select coalesce(avg(rating), 0), count(*) into avg_r, cnt_r from public.reviews where seller_id = l.owner_id;

  return jsonb_build_object(
    'id', l.id, 'type', l.type, 'title', l.title, 'description', l.description,
    'price', l.price, 'currency', l.currency, 'negotiable', l.negotiable,
    'condition', l.condition, 'pricing_model', l.pricing_model, 'quantity', l.quantity,
    'availability', l.availability, 'status', l.status, 'created_at', l.created_at,
    'latitude', l.latitude, 'longitude', l.longitude, 'location_label', l.location_label,
    'image_paths', l.image_paths, 'thumb_paths', l.thumb_paths,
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

create or replace function public.get_seller_contact(p_listing uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare w text;
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  select p.seller_whatsapp into w
    from public.listings l join public.profiles p on p.id = l.owner_id
   where l.id = p_listing and l.status = 'active' and public.user_has_access(l.owner_id);
  return w;
end $$;
grant execute on function public.get_seller_contact(uuid) to authenticated;

create or replace function public.seller_reviews(p_seller uuid, p_after timestamptz default null, p_limit int default 10)
returns table (id uuid, rating int, comment text, created_at timestamptz, reviewer_name text, reviewer_verified boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.rating, r.comment, r.created_at, coalesce(p.full_name, p.username, 'Student'),
         (p.verification_status = 'verified')
  from public.reviews r join public.profiles p on p.id = r.reviewer_id
  where r.seller_id = p_seller and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 30);
$$;
grant execute on function public.seller_reviews(uuid, timestamptz, int) to anon, authenticated;

-- Chat RPCs ---------------------------------------------------------------------------------------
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
    insert into public.listing_events (listing_id, owner_id, viewer_id, viewer_key, event_type)
    values (l.id, l.owner_id, v_uid, v_uid::text, 'conversation');
  end if;
  return cid;
end $$;
grant execute on function public.start_conversation(uuid) to authenticated;

create or replace function public.my_conversations(p_after timestamptz default null, p_limit int default 30)
returns table (
  id uuid, listing_id uuid, listing_title text, listing_image text, listing_price numeric,
  other_id uuid, other_name text, other_avatar text, other_verified boolean,
  last_message_at timestamptz, last_message_preview text, last_sender_id uuid, unread_count int, i_blocked boolean
)
language sql stable security definer set search_path = public as $$
  select c.id, c.listing_id, c.listing_title, c.listing_image, c.listing_price,
         o.id,
         case when o.id = c.seller_id and o.seller_display_name is not null then o.seller_display_name else coalesce(o.full_name, o.username, 'Student') end,
         o.avatar_path, (o.verification_status = 'verified'),
         c.last_message_at, c.last_message_preview, c.last_sender_id,
         (select count(*) from public.messages m where m.conversation_id = c.id and m.sender_id <> auth.uid() and m.read_at is null)::int,
         exists (select 1 from public.user_blocks b where b.blocker_id = auth.uid() and b.blocked_id = o.id)
  from public.conversations c
  join public.profiles o on o.id = case when c.buyer_id = auth.uid() then c.seller_id else c.buyer_id end
  where (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
    and c.last_message_at is not null
    and (p_after is null or c.last_message_at < p_after)
  order by c.last_message_at desc
  limit least(greatest(p_limit, 1), 50);
$$;
grant execute on function public.my_conversations(timestamptz, int) to authenticated;

create or replace function public.unread_message_count() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.messages m
  join public.conversations c on c.id = m.conversation_id
  where (c.buyer_id = auth.uid() or c.seller_id = auth.uid()) and m.sender_id <> auth.uid() and m.read_at is null;
$$;
grant execute on function public.unread_message_count() to authenticated;

create or replace function public.mark_messages(p_conv uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_participant(p_conv, auth.uid()) then raise exception 'forbidden'; end if;
  if p_kind = 'read' then
    update public.messages set read_at = now(), delivered_at = coalesce(delivered_at, now())
     where conversation_id = p_conv and sender_id <> auth.uid() and read_at is null;
    update public.notifications set read_at = now()
     where user_id = auth.uid() and type = 'message' and read_at is null and data ->> 'conversation_id' = p_conv::text;
  else
    update public.messages set delivered_at = now()
     where conversation_id = p_conv and sender_id <> auth.uid() and delivered_at is null;
  end if;
end $$;
grant execute on function public.mark_messages(uuid, text) to authenticated;

-- Analytics RPCs -----------------------------------------------------------------------------------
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
    continue when v_owner is null or v_owner = v_uid;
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

create or replace function public.seller_analytics(p_days int default 30) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  d int := case when p_days in (7, 30, 90) then p_days else 30 end;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => d - 1);
  series jsonb;
  totals jsonb;
  per_listing jsonb;
begin
  if v_uid is null then raise exception 'auth_required'; end if;

  select jsonb_agg(jsonb_build_object(
    'day', g.day::date,
    'views', coalesce(x.views, 0), 'clicks', coalesce(x.clicks, 0), 'favorites', coalesce(x.favs, 0)
  ) order by g.day)
  into series
  from generate_series(v_from, date_trunc('day', now()), interval '1 day') as g(day)
  left join (
    select date_trunc('day', created_at) as day,
           count(*) filter (where event_type = 'view') as views,
           count(*) filter (where event_type in ('message_click', 'whatsapp_click')) as clicks,
           count(*) filter (where event_type = 'favorite') as favs
    from public.listing_events where owner_id = v_uid and created_at >= v_from group by 1
  ) x on x.day = g.day;

  select jsonb_build_object(
    'views', count(*) filter (where event_type = 'view'),
    'unique_viewers', count(distinct viewer_key) filter (where event_type = 'view'),
    'message_clicks', count(*) filter (where event_type = 'message_click'),
    'whatsapp_clicks', count(*) filter (where event_type = 'whatsapp_click'),
    'favorites', count(*) filter (where event_type = 'favorite'),
    'shares', count(*) filter (where event_type = 'share'),
    'conversations', count(*) filter (where event_type = 'conversation')
  ) into totals
  from public.listing_events where owner_id = v_uid and created_at >= v_from;

  select coalesce(jsonb_agg(row_to_json(t) order by t.views desc), '[]'::jsonb) into per_listing from (
    select l.id, l.title, l.thumb_paths[1] as thumb, l.status,
           count(e.*) filter (where e.event_type = 'view') as views,
           count(distinct e.viewer_key) filter (where e.event_type = 'view') as unique_viewers,
           count(e.*) filter (where e.event_type in ('message_click', 'whatsapp_click')) as clicks,
           count(e.*) filter (where e.event_type = 'favorite') as favorites,
           count(e.*) filter (where e.event_type = 'share') as shares,
           count(e.*) filter (where e.event_type = 'conversation') as conversations
    from public.listings l
    left join public.listing_events e on e.listing_id = l.id and e.created_at >= v_from
    where l.owner_id = v_uid and l.status in ('active', 'sold')
    group by l.id order by count(e.*) filter (where e.event_type = 'view') desc limit 50
  ) t;

  return jsonb_build_object('days', d, 'series', coalesce(series, '[]'::jsonb), 'totals', totals, 'listings', per_listing);
end $$;
grant execute on function public.seller_analytics(int) to authenticated;

-- Orphaned photo files for the cleanup job (service role).
create or replace function public.orphan_listing_files() returns setof text
language sql stable security definer set search_path = public, storage as $$
  select o.name from storage.objects o
  where o.bucket_id = 'listings' and o.created_at < now() - interval '1 day'
    and o.name not in (select unnest(image_paths || thumb_paths) from public.listings)
    and o.name not in (
      select jsonb_array_elements(d.data -> 'images') ->> 'path' from public.listing_drafts d
      union all
      select jsonb_array_elements(d.data -> 'images') ->> 'thumb' from public.listing_drafts d
    )
  limit 500;
$$;
revoke all on function public.orphan_listing_files() from public, anon, authenticated;
grant execute on function public.orphan_listing_files() to service_role;
