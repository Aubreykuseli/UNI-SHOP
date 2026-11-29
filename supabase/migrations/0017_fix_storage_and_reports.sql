-- 0017: fix photo uploads (storage RLS 403) and reports insert ("record new has no field comment").
-- Safe to run more than once.

-- 1. Buckets: make sure all of them exist ----------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatars', 'avatars', true, 524288, array['image/jpeg', 'image/png', 'image/webp']),
  ('listings', 'listings', true, 524288, array['image/jpeg', 'image/png', 'image/webp']),
  ('verification', 'verification', false, 1048576, array['image/jpeg', 'image/png'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('chat', 'chat', false, 10485760, array[
     'image/jpeg', 'image/png', 'image/webp',
     'application/pdf', 'text/plain',
     'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
     'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
     'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
     'audio/mp4', 'audio/aac', 'audio/mpeg', 'audio/ogg', 'audio/webm', 'audio/x-m4a', 'audio/m4a', 'audio/wav', 'audio/x-wav',
     'video/webm'])
on conflict (id) do nothing;

-- 2. Storage policies -------------------------------------------------------------------------------
-- The app uploads with upsert = true. Storage then runs INSERT ... ON CONFLICT DO UPDATE ... RETURNING,
-- which needs SELECT and UPDATE policies as well as INSERT. Only INSERT existed, so every upload got 403.
-- Folder rule: the first path segment is the owner's user id.
drop policy if exists avatars_insert_own on storage.objects;
drop policy if exists avatars_update_own on storage.objects;
drop policy if exists avatars_delete_own on storage.objects;
drop policy if exists avatars_select_all on storage.objects;
create policy avatars_select_all on storage.objects for select to anon, authenticated
  using (bucket_id = 'avatars');
create policy avatars_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatars_update_own on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatars_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists listings_img_insert_own on storage.objects;
drop policy if exists listings_img_update_own on storage.objects;
drop policy if exists listings_img_delete_own on storage.objects;
drop policy if exists listings_img_select_all on storage.objects;
create policy listings_img_select_all on storage.objects for select to anon, authenticated
  using (bucket_id = 'listings');
create policy listings_img_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'listings' and (storage.foldername(name))[1] = auth.uid()::text);
create policy listings_img_update_own on storage.objects for update to authenticated
  using (bucket_id = 'listings' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'listings' and (storage.foldername(name))[1] = auth.uid()::text);
create policy listings_img_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'listings' and (storage.foldername(name))[1] = auth.uid()::text);

-- Verification stays private: owner can upload, replace and view only their own files.
drop policy if exists verification_insert_own_files on storage.objects;
drop policy if exists verification_select_own_files on storage.objects;
drop policy if exists verification_update_own_files on storage.objects;
create policy verification_insert_own_files on storage.objects for insert to authenticated
  with check (bucket_id = 'verification' and (storage.foldername(name))[1] = auth.uid()::text);
create policy verification_select_own_files on storage.objects for select to authenticated
  using (bucket_id = 'verification' and (storage.foldername(name))[1] = auth.uid()::text);
create policy verification_update_own_files on storage.objects for update to authenticated
  using (bucket_id = 'verification' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'verification' and (storage.foldername(name))[1] = auth.uid()::text);

-- 3. Reports: the trigger read new.comment on a table that has no such column -------------------------
-- A single CASE expression is planned as a whole, so it failed for every table without all the columns.
-- Branch per table instead.
create or replace function public.enforce_clean_text_cols() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'reviews' then
    if not public.text_is_clean(new.comment) then
      raise exception 'content_not_allowed' using errcode = '23514';
    end if;
    perform public.rate_limit_hit('review:' || new.reviewer_id::text, 10, 86400);
  elsif tg_table_name = 'reports' then
    if not public.text_is_clean(new.details) then
      raise exception 'content_not_allowed' using errcode = '23514';
    end if;
    perform public.rate_limit_hit('report:' || new.reporter_id::text, 10, 86400);
  elsif tg_table_name = 'messages' then
    if not public.text_is_clean(new.body) then
      raise exception 'content_not_allowed' using errcode = '23514';
    end if;
  end if;
  return new;
end $$;


-- 4. Moderation: blocked_terms has RLS and no policies (service role only), but text_is_clean() ran as
-- the caller, so any profile/listing/report edit by a signed-in user failed with "permission denied for
-- table blocked_terms". Run it as the owner instead.
create or replace function public.text_is_clean(t text) returns boolean
language plpgsql stable security definer set search_path = public as $$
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
revoke all on function public.text_is_clean(text) from public;
grant execute on function public.text_is_clean(text) to anon, authenticated, service_role;
