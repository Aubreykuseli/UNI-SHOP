-- 0030: alert settings follow the person live. A change made on one device shows on the others at once.
-- Row security (prefs_own) still applies: each person only receives their own row.
do $$
begin
  begin
    alter publication supabase_realtime add table public.notification_preferences;
  exception
    when duplicate_object then null;   -- already published
    when undefined_table then null;
  end;
end $$;

alter table public.notification_preferences replica identity full;

-- Keep updated_at honest on every change.
create or replace function public.touch_notification_preferences() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists notification_preferences_touch on public.notification_preferences;
create trigger notification_preferences_touch before update on public.notification_preferences
  for each row execute function public.touch_notification_preferences();
