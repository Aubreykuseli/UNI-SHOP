-- 0036: messages sent from the website's Contact us form.
-- Anyone (guests included) can send one; nobody can read them through the API. Read them in the
-- Supabase dashboard (Table Editor > contact_messages) or with the service role.

create table if not exists public.contact_messages (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references auth.users(id) on delete set null default auth.uid(),
  name        text not null check (char_length(btrim(name)) between 2 and 80),
  email       text not null check (char_length(email) between 5 and 160 and email ~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$'),
  subject     text check (subject is null or char_length(subject) <= 120),
  message     text not null check (char_length(btrim(message)) between 10 and 2000),
  handled     boolean not null default false,
  created_at  timestamptz not null default now()
);

alter table public.contact_messages enable row level security;

drop policy if exists contact_messages_insert on public.contact_messages;
create policy contact_messages_insert on public.contact_messages
  for insert to anon, authenticated
  with check (user_id is null or user_id = auth.uid());

grant insert on public.contact_messages to anon, authenticated;
