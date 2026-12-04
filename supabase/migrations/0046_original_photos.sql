-- 0046: photos are now uploaded exactly as they are (no resizing or compression in the app).
-- The photo buckets used to cap files at 256 KB to 1 MB and accepted only JPEG, PNG and WebP.
-- Originals from a phone camera are several MB, so raise the limits and accept the common photo types.
-- Safe to run more than once. The Supabase free plan allows files up to 50 MB.

update storage.buckets
   set file_size_limit = 52428800,
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif']
 where id in ('avatars', 'listings');

update storage.buckets
   set file_size_limit = 52428800,
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif']
 where id = 'verification';

-- Chat keeps its documents and voice notes. Only the accepted photo types change (the 10 MB limit stays).
update storage.buckets
   set file_size_limit = 10485760,
       allowed_mime_types = array[
         'image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif',
         'application/pdf', 'text/plain',
         'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
         'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
         'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
         'audio/mp4', 'audio/aac', 'audio/mpeg', 'audio/ogg', 'audio/webm', 'audio/x-m4a', 'audio/m4a', 'audio/wav', 'audio/x-wav',
         'video/webm'
       ]
 where id = 'chat';

select id, public, file_size_limit from storage.buckets order by id;
