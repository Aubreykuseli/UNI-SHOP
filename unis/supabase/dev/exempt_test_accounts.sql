-- DEVELOPMENT ONLY. Run in the Supabase SQL editor after migration 0024.
-- Lets your test accounts message, like and review each other even when they share a phone or a number.
-- This is not a migration on purpose, so it is never applied to production by accident.

-- Option A: exempt every account that exists right now (fine while only you have accounts).
insert into public.link_check_exempt (user_id)
select id from public.profiles
on conflict do nothing;

-- Option B: exempt specific accounts by email instead.
-- insert into public.link_check_exempt (user_id)
-- select id from auth.users where email in ('seller@example.com', 'buyer@example.com')
-- on conflict do nothing;

-- Before launch, turn the rule back on for everyone:
-- delete from public.link_check_exempt;
