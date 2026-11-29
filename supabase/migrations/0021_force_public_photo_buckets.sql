-- 0021: photos that upload fine but then vanish.
-- Avatars, cover photos and listing photos are read through public links
-- (/storage/v1/object/public/<bucket>/<file>). Those only work when the bucket is public.
-- If a bucket was created by hand in the dashboard as private, uploads still succeed (with a success
-- message) but every later load fails and the picture disappears. This forces the right setting.
-- Safe to run more than once.

update storage.buckets set public = true where id in ('avatars', 'listings');
update storage.buckets set public = false where id in ('chat', 'verification');

-- Make sure anyone can read the public buckets (and owners can replace their own files).
drop policy if exists avatars_select_all on storage.objects;
create policy avatars_select_all on storage.objects for select to anon, authenticated
  using (bucket_id = 'avatars');

drop policy if exists listings_img_select_all on storage.objects;
create policy listings_img_select_all on storage.objects for select to anon, authenticated
  using (bucket_id = 'listings');

-- Check the result: avatars and listings must say public = true.
select id, public, file_size_limit from storage.buckets order by id;
