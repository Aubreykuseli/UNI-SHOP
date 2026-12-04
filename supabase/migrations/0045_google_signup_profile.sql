-- 0045: a better starting profile for people who sign up with Google.
--
-- handle_new_user (0001) read only full_name or name from the sign in details. Google sends name, given_name and
-- family_name; some accounts have only the last two. This also tidies the text (no stray spaces) and keeps the
-- existing content check, so a name that is not allowed is left empty and the person types their own.
-- Email sign ups are unchanged: they send full_name and the same path is taken.

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  n text := nullif(btrim(coalesce(
              m ->> 'full_name',
              m ->> 'name',
              nullif(btrim(coalesce(m ->> 'given_name', '') || ' ' || coalesce(m ->> 'family_name', '')), ''))), '');
begin
  n := regexp_replace(coalesce(n, ''), '\s+', ' ', 'g');
  insert into public.profiles (id, full_name)
  values (new.id, case when n <> '' and public.text_is_clean(n) then left(n, 60) else null end)
  on conflict (id) do nothing;
  return new;
end $$;
