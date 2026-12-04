-- Row Level Security. Default deny: a table with RLS on and no policy is closed.
alter table public.colleges enable row level security;
alter table public.campuses enable row level security;
alter table public.categories enable row level security;
alter table public.profiles enable row level security;
alter table public.auth_codes enable row level security;          -- no policies: service role only
alter table public.plans enable row level security;
alter table public.subscriptions enable row level security;
alter table public.listings enable row level security;
alter table public.verification_requests enable row level security;
alter table public.device_tokens enable row level security;
alter table public.audit_log enable row level security;           -- no policies: service role only
alter table public.blocked_terms enable row level security;       -- no policies: service role only

-- Public reference data
create policy colleges_read on public.colleges for select to anon, authenticated using (is_active);
create policy campuses_read on public.campuses for select to anon, authenticated using (is_active);
create policy categories_read on public.categories for select to anon, authenticated using (is_active);
create policy plans_read on public.plans for select to anon, authenticated using (is_active);

-- Profiles: you read and edit only your own row. Others see public_profiles (no phone, no email).
create policy profiles_select_own on public.profiles for select to authenticated using (id = auth.uid());
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create or replace view public.public_profiles as
  select id, username, full_name, bio, avatar_path, college_id, campus_id,
         seller_display_name, verification_status, created_at
  from public.profiles
  where profile_completed;
grant select on public.public_profiles to anon, authenticated;

-- Subscriptions: read your own; writes happen only in edge functions (service role).
create policy subscriptions_select_own on public.subscriptions for select to authenticated using (user_id = auth.uid());

-- Listings: strangers only see active listings whose owner still has trial or a paid plan.
-- Owners always see their own, including disabled ones, so they can renew.
create policy listings_public_read on public.listings for select to anon, authenticated
  using (status = 'active' and public.user_has_access(owner_id));
create policy listings_owner_read on public.listings for select to authenticated using (owner_id = auth.uid());
create policy listings_owner_insert on public.listings for insert to authenticated
  with check (owner_id = auth.uid() and public.user_has_access(auth.uid())
              and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'seller'));
create policy listings_owner_update on public.listings for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy listings_owner_delete on public.listings for delete to authenticated using (owner_id = auth.uid());

-- Verification requests: submit and read your own. Review is done with the service role.
create policy verification_insert_own on public.verification_requests for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending' and reviewer_id is null);
create policy verification_select_own on public.verification_requests for select to authenticated using (user_id = auth.uid());

-- Device tokens: own rows only.
create policy device_tokens_own on public.device_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
