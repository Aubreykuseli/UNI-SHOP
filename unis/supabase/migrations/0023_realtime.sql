-- 0023: live updates. Puts the tables the app watches into the Realtime publication, so the app
-- refreshes itself when listings, favourites, plans, payments, deals, reviews or the catalogue change.
-- Row security still applies: each person only receives changes to rows they are allowed to read.
-- (messages, notifications and user_presence were added in earlier migrations.)

do $$
declare
  t text;
begin
  foreach t in array array[
    'listings', 'favorites', 'subscriptions', 'payments', 'verification_requests', 'profiles',
    'deals', 'reviews', 'recommendations', 'categories', 'colleges', 'campuses', 'plans', 'user_blocks'
  ] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception
      when duplicate_object then null;   -- already published
      when undefined_table then null;    -- table does not exist in this project
    end;
  end loop;
end $$;

-- DELETE events are only delivered to a filtered subscription (for example "my favourites") when the
-- old row is fully logged. These tables are small, so the extra log volume is negligible.
alter table public.favorites replica identity full;
alter table public.payments replica identity full;
alter table public.subscriptions replica identity full;
alter table public.verification_requests replica identity full;
alter table public.deals replica identity full;
alter table public.reviews replica identity full;
