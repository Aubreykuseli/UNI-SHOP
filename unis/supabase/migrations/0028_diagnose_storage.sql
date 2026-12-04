-- 0028: read-only check of EVERY upload type (profile photo, cover, listing photos, listing thumbnails,
-- chat photos and files, verification photos). Changes nothing. Run in the SQL Editor; it returns ONE table.
-- "missing" > 0 means the database points at files that are not in storage (those show as blank or black).
-- "tiny" > 0 means files under 2 KB, usually a cut-off upload.

with refs as (
  select 'avatars' as bucket, 'profile photo' as kind, avatar_path as path from public.profiles where avatar_path is not null
  union all select 'avatars', 'cover photo', cover_path from public.profiles where cover_path is not null
  union all select 'listings', 'listing photo', x from public.listings l, unnest(l.image_paths) x
  union all select 'listings', 'listing thumbnail', x from public.listings l, unnest(l.thumb_paths) x
  union all select 'chat', 'chat photo', image_path from public.messages where image_path is not null
  union all select 'chat', 'chat file or voice', file_path from public.messages where file_path is not null
  union all select 'verification', 'verification photo', id_image_path from public.verification_requests
  union all select 'verification', 'verification selfie', selfie_path from public.verification_requests
)
select r.kind,
       r.bucket,
       (select public from storage.buckets b where b.id = r.bucket) as bucket_public,
       count(*) as referenced,
       count(*) filter (where o.id is null) as missing,
       count(*) filter (where (o.metadata->>'size')::int < 2048) as tiny,
       min((o.metadata->>'size')::int) as smallest_bytes,
       max((o.metadata->>'size')::int) as largest_bytes
from refs r
left join storage.objects o on o.bucket_id = r.bucket and o.name = r.path
group by r.kind, r.bucket
order by r.kind;
