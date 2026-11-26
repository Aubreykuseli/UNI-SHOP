-- UNI-SHOP core schema. Default deny: every table has RLS enabled in 0002.
create extension if not exists pgcrypto;

create or replace function public.set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- Reference data ---------------------------------------------------------------
create table public.colleges (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  short_name text,
  sort_order int not null default 0,
  is_active boolean not null default true
);

create table public.campuses (
  id uuid primary key default gen_random_uuid(),
  college_id uuid not null references public.colleges(id) on delete cascade,
  name text not null,
  city text,
  is_active boolean not null default true,
  unique (college_id, name)
);
create index campuses_college_idx on public.campuses (college_id);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.categories(id) on delete cascade,
  name text not null,
  slug text not null unique,
  sort_order int not null default 0,
  is_active boolean not null default true
);
create index categories_parent_idx on public.categories (parent_id);

-- Profiles -----------------------------------------------------------------------
-- One account, two capabilities: role 'seller' can also buy.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text,
  full_name text,
  phone text,
  bio text,
  avatar_path text,
  role text check (role in ('buyer', 'seller')),
  college_id uuid references public.colleges(id),
  campus_id uuid references public.campuses(id),
  seller_display_name text,
  seller_whatsapp text,
  seller_meeting_area text,
  seller_category_ids uuid[] not null default '{}',
  seller_setup_completed boolean not null default false,
  verification_status text not null default 'not_verified'
    check (verification_status in ('not_verified', 'pending', 'verified', 'rejected')),
  profile_completed boolean not null default false,
  trial_ends_at timestamptz not null default (now() + interval '7 days'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint username_format check (username is null or username ~ '^[a-z0-9_]{3,20}$'),
  constraint phone_format check (phone is null or phone ~ '^\+265[89][0-9]{8}$'),
  constraint bio_length check (bio is null or char_length(bio) <= 300),
  constraint completed_requires_fields check (
    not profile_completed
    or (username is not null and full_name is not null and phone is not null
        and college_id is not null and campus_id is not null and role is not null)
  ),
  constraint seller_requires_setup check (
    role is distinct from 'seller' or not profile_completed
    or (seller_setup_completed and seller_display_name is not null and seller_whatsapp is not null)
  )
);
create unique index profiles_username_key on public.profiles (lower(username)) where username is not null;
create index profiles_college_idx on public.profiles (college_id);
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

-- Auth codes (email verification and password reset) -----------------------------------
-- Codes are never stored: only salted SHA-256 hashes. Written by edge functions only.
create table public.auth_codes (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  purpose text not null check (purpose in ('signup', 'reset')),
  code_hash text not null,
  attempts int not null default 0,
  ip text,
  expires_at timestamptz not null,
  verified_at timestamptz,
  proof_hash text,
  proof_expires_at timestamptz,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
create index auth_codes_email_idx on public.auth_codes (email, purpose, created_at desc);
create index auth_codes_ip_idx on public.auth_codes (ip, created_at desc);

-- Billing ------------------------------------------------------------------------------
create table public.plans (
  id text primary key,
  name text not null,
  price_mwk integer not null check (price_mwk >= 0),
  duration_days integer not null check (duration_days > 0),
  is_active boolean not null default true,
  sort_order int not null default 0
);

create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id text not null references public.plans(id),
  status text not null check (status in ('trialing', 'active', 'past_due', 'expired', 'canceled')),
  current_period_end timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index subscriptions_user_idx on public.subscriptions (user_id, current_period_end desc);
create trigger subscriptions_updated_at before update on public.subscriptions
  for each row execute function public.set_updated_at();

-- Server side source of truth for "can this seller's posts be shown".
create or replace function public.user_has_access(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select trial_ends_at > now() from public.profiles where id = uid), false)
      or exists (
        select 1 from public.subscriptions s
        where s.user_id = uid and s.status = 'active' and s.current_period_end > now()
      );
$$;

-- Listings (browse path; the posting wizard writes here in the next stage) ---------------------
create table public.listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  type text not null default 'product' check (type in ('product', 'service')),
  title text not null check (char_length(title) between 3 and 120),
  description text check (description is null or char_length(description) <= 4000),
  price numeric(12, 2) check (price is null or price >= 0),
  currency text not null default 'MWK',
  negotiable boolean not null default false,
  category_id uuid references public.categories(id),
  condition text check (condition is null or condition in ('new', 'like_new', 'used', 'for_parts')),
  college_id uuid references public.colleges(id),
  campus_id uuid references public.campuses(id),
  image_paths text[] not null default '{}' check (cardinality(image_paths) <= 4),
  status text not null default 'active' check (status in ('draft', 'active', 'sold', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index listings_feed_idx on public.listings (status, created_at desc, id desc);
create index listings_category_idx on public.listings (category_id, created_at desc);
create index listings_college_idx on public.listings (college_id, created_at desc);
create index listings_owner_idx on public.listings (owner_id);
create index listings_title_fts_idx on public.listings using gin (to_tsvector('simple', title));
create trigger listings_updated_at before update on public.listings
  for each row execute function public.set_updated_at();

-- Verification -------------------------------------------------------------------------
create table public.verification_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  id_image_path text not null,
  selfie_path text not null,
  status text not null default 'pending' check (status in ('pending', 'verified', 'rejected')),
  reviewer_id uuid,
  reason text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index verification_one_pending_idx on public.verification_requests (user_id) where status = 'pending';

-- Push tokens, audit log --------------------------------------------------------------------
create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null unique,
  platform text,
  updated_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);

create table public.audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  entity text,
  entity_id text,
  meta jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index audit_log_actor_idx on public.audit_log (actor_id, created_at desc);

-- Content moderation ------------------------------------------------------------------------
create table public.blocked_terms (
  term text not null,
  match_type text not null check (match_type in ('exact', 'strict')),
  category text,
  primary key (term, match_type)
);

-- Server twin of the client filter (lib/core/utils/moderation.dart).
create or replace function public.text_is_clean(t text) returns boolean
language plpgsql stable set search_path = public as $$
declare
  tok text;
  mapped text;
  run text := '';
  joined text := '';
  squeezed_joined text;
  strict_term record;
begin
  if t is null or length(btrim(t)) = 0 then
    return true;
  end if;

  for tok in
    select x from regexp_split_to_table(lower(t), '[^a-z0-9@$!+]+') as x where x <> ''
  loop
    mapped := case
      when tok ~ '[a-z]' then translate(tok, '0134578@$!+', 'oieastbasit')
      else tok
    end;
    joined := joined || mapped;

    if exists (
      select 1 from public.blocked_terms b
      where b.match_type = 'exact'
        and (b.term = mapped
             or (length(b.term) >= 4
                 and regexp_replace(b.term, '(.)\1+', '\1', 'g') = regexp_replace(mapped, '(.)\1+', '\1', 'g')))
    ) then
      return false;
    end if;

    if length(mapped) = 1 then
      run := run || mapped;
    else
      if length(run) >= 3 and exists (
        select 1 from public.blocked_terms b
        where b.match_type = 'exact'
          and (b.term = run
               or (length(b.term) >= 4
                   and regexp_replace(b.term, '(.)\1+', '\1', 'g') = regexp_replace(run, '(.)\1+', '\1', 'g')))
      ) then
        return false;
      end if;
      run := '';
    end if;
  end loop;

  if length(run) >= 3 and exists (
    select 1 from public.blocked_terms b
    where b.match_type = 'exact' and b.term = run
  ) then
    return false;
  end if;

  squeezed_joined := regexp_replace(joined, '(.)\1+', '\1', 'g');
  for strict_term in select term from public.blocked_terms where match_type = 'strict' loop
    if position(regexp_replace(strict_term.term, '(.)\1+', '\1', 'g') in squeezed_joined) > 0 then
      return false;
    end if;
  end loop;

  return true;
end $$;

create or replace function public.enforce_clean_profile() returns trigger
language plpgsql set search_path = public as $$
begin
  if not (public.text_is_clean(new.full_name) and public.text_is_clean(new.username)
          and public.text_is_clean(new.bio) and public.text_is_clean(new.seller_display_name)
          and public.text_is_clean(new.seller_meeting_area)) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger profiles_moderation before insert or update on public.profiles
  for each row execute function public.enforce_clean_profile();

create or replace function public.enforce_clean_listing() returns trigger
language plpgsql set search_path = public as $$
begin
  if not (public.text_is_clean(new.title) and public.text_is_clean(new.description)) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger listings_moderation before insert or update on public.listings
  for each row execute function public.enforce_clean_listing();

-- Profile protection: people cannot grant themselves verification or extra trial days.
create or replace function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
  if coalesce(auth.jwt() ->> 'role', '') = 'authenticated' then
    if new.verification_status is distinct from old.verification_status
       or new.trial_ends_at is distinct from old.trial_ends_at
       or new.id is distinct from old.id then
      raise exception 'protected_column' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;
create trigger profiles_protect before update on public.profiles
  for each row execute function public.protect_profile_columns();

-- New auth user -> profile row -----------------------------------------------------------------
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  n text := coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name');
begin
  insert into public.profiles (id, full_name)
  values (new.id, case when public.text_is_clean(n) then left(n, 60) else null end);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Verification workflow: submitting marks the profile pending; the reviewer's decision
-- (made from the Supabase dashboard) syncs back and is written to the audit log.
create or replace function public.verification_submitted() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set verification_status = 'pending' where id = new.user_id;
  insert into public.audit_log (actor_id, action, entity, entity_id)
  values (new.user_id, 'verification_submitted', 'verification_requests', new.id::text);
  return new;
end $$;
create trigger verification_insert after insert on public.verification_requests
  for each row execute function public.verification_submitted();

create or replace function public.verification_decided() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status and new.status in ('verified', 'rejected') then
    new.reviewed_at := coalesce(new.reviewed_at, now());
    update public.profiles set verification_status = new.status where id = new.user_id;
    insert into public.audit_log (actor_id, action, entity, entity_id, meta)
    values (new.reviewer_id, 'verification_' || new.status, 'verification_requests', new.id::text,
            jsonb_build_object('user_id', new.user_id, 'reason', new.reason));
  end if;
  return new;
end $$;
create trigger verification_update before update on public.verification_requests
  for each row execute function public.verification_decided();

-- RPCs ----------------------------------------------------------------------------------------
create or replace function public.username_available(p_username text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.profiles where lower(username) = lower(p_username));
$$;
grant execute on function public.username_available(text) to anon, authenticated;

-- Service role only (edge functions).
create or replace function public.auth_email_exists(p_email text) returns boolean
language sql stable security definer set search_path = public, auth as $$
  select exists (select 1 from auth.users where lower(email) = lower(p_email));
$$;

create or replace function public.auth_user_id_by_email(p_email text) returns uuid
language sql stable security definer set search_path = public, auth as $$
  select id from auth.users where lower(email) = lower(p_email) limit 1;
$$;

-- Atomic attempt counter so parallel guesses cannot exceed the cap.
create or replace function public.auth_code_attempt(p_id uuid) returns int
language sql security definer set search_path = public as $$
  update public.auth_codes set attempts = attempts + 1 where id = p_id returning attempts;
$$;

revoke all on function public.auth_email_exists(text) from public, anon, authenticated;
revoke all on function public.auth_user_id_by_email(text) from public, anon, authenticated;
revoke all on function public.auth_code_attempt(uuid) from public, anon, authenticated;
grant execute on function public.auth_email_exists(text) to service_role;
grant execute on function public.auth_user_id_by_email(text) to service_role;
grant execute on function public.auth_code_attempt(uuid) to service_role;
