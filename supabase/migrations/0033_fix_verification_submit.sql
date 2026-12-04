-- Fix: "Submit for review" on Verify your identity failed with a permission error (42501).
--
-- Cause: inserting a verification request fires verification_submitted(), a SECURITY DEFINER
-- trigger that sets profiles.verification_status = 'pending'. That update fires
-- protect_profile_columns(), which only looked at the request JWT role. The JWT still says
-- 'authenticated' inside the definer trigger, so the guard blocked the app's own update and the
-- whole insert was rolled back.
--
-- Fix: the guard now applies only when the statement really runs as a client role. Inside a
-- SECURITY DEFINER function current_user is the function owner, so trusted server code passes,
-- while direct client updates to these columns are still rejected.
create or replace function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
  if coalesce(auth.jwt() ->> 'role', '') = 'authenticated'
     and current_user in ('authenticated', 'anon') then
    if new.verification_status is distinct from old.verification_status
       or new.trial_ends_at is distinct from old.trial_ends_at
       or new.suspended_until is distinct from old.suspended_until
       or new.id is distinct from old.id then
      raise exception 'protected_column' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;
