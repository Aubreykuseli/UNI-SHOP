-- 0026: gender and date of birth on profiles, and the list of people I have blocked.

alter table public.profiles add column if not exists gender text;
alter table public.profiles add column if not exists date_of_birth date;

alter table public.profiles drop constraint if exists gender_values;
alter table public.profiles add constraint gender_values
  check (gender is null or gender in ('male', 'female', 'other', 'prefer_not_to_say'));

alter table public.profiles drop constraint if exists date_of_birth_range;
alter table public.profiles add constraint date_of_birth_range
  check (date_of_birth is null or (date_of_birth >= date '1900-01-01' and date_of_birth <= current_date));

-- Everyone I have blocked, newest first. Profiles are private to their owner, so this reads them for me.
create or replace function public.my_blocked_users()
returns table (user_id uuid, name text, username text, avatar_path text, verified boolean, blocked_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id,
         coalesce(case when p.role = 'seller' then nullif(btrim(p.seller_display_name), '') end, p.full_name, p.username, 'Student'),
         p.username,
         p.avatar_path,
         p.verification_status = 'verified',
         b.created_at
    from public.user_blocks b
    join public.profiles p on p.id = b.blocked_id
   where b.blocker_id = auth.uid()
   order by b.created_at desc;
$$;
revoke all on function public.my_blocked_users() from public, anon;
grant execute on function public.my_blocked_users() to authenticated;
