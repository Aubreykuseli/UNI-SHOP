-- Read-only. Finds uploaded pictures that are probably black or cut off, so they can be re-uploaded.
-- Run in the Supabase SQL Editor. Changes nothing.
--
-- Why: a see through PNG or WebP that was turned into a JPEG by older app versions came out as a plain black
-- picture. A plain black picture compresses to almost nothing, so its file is far smaller than a real photo of
-- the same size (a real 1280 px listing photo is about 60 to 200 KB, its thumbnail 8 to 30 KB). Cut off uploads
-- are small too. The app code now flattens transparency onto white, but pictures that are already black in
-- storage cannot be repaired: the owner has to upload them again.

-- 1. Listing photos and thumbnails
select l.title,
       p.username as seller,
       x.kind,
       x.path,
       round((o.metadata->>'size')::numeric / 1024, 1) as size_kb,
       o.metadata->>'mimetype' as mimetype
from public.listings l
join public.profiles p on p.id = l.owner_id
cross join lateral (
  select 'photo' as kind, unnest(l.image_paths) as path
  union all
  select 'thumbnail', unnest(l.thumb_paths)
) x
join storage.objects o on o.bucket_id = 'listings' and o.name = x.path
where (x.kind = 'photo' and (o.metadata->>'size')::int < 25 * 1024)
   or (x.kind = 'thumbnail' and (o.metadata->>'size')::int < 3 * 1024)
   or o.metadata->>'mimetype' is distinct from 'image/jpeg'
order by size_kb;

-- 2. Profile photos (shown small, so a real one is usually 10 KB or more)
select p.username,
       p.avatar_path,
       round((o.metadata->>'size')::numeric / 1024, 1) as size_kb,
       o.metadata->>'mimetype' as mimetype
from public.profiles p
join storage.objects o on o.bucket_id = 'avatars' and o.name = p.avatar_path
where (o.metadata->>'size')::int < 6 * 1024
   or o.metadata->>'mimetype' is distinct from 'image/jpeg'
order by size_kb;
