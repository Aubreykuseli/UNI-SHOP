-- Sign up now uses Supabase Auth's own email codes (SMTP is set in the dashboard).
--
-- For an email that already has a confirmed account, Supabase Auth deliberately answers a sign up
-- as if it worked and sends nothing, so the person would wait for a code that never comes. The app
-- calls this first to say "An account with this email already exists" instead.
-- An earlier, unconfirmed attempt does not count as taken, so people can retry.
create or replace function public.signup_email_available(p_email text) returns boolean
language sql stable security definer set search_path = public, auth as $$
  select not exists (
    select 1 from auth.users
    where lower(email) = lower(trim(p_email)) and email_confirmed_at is not null
  );
$$;

revoke all on function public.signup_email_available(text) from public;
grant execute on function public.signup_email_available(text) to anon, authenticated;
