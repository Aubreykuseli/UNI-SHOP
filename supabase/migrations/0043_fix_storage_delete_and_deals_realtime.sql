-- 0043: two fixes.
--
-- 1) "Direct deletion from storage tables is not allowed" (42501). Supabase no longer lets SQL delete from
--    storage.objects, so delete_message (0039) failed. The function now only deletes the message row and returns the
--    file paths; the app removes the files through the Storage API (which needs the delete policy below).
--
-- 2) Realtime "invalid column for filter seller_id" on deals. Realtime refuses a filter on a column the signed in role
--    cannot SELECT. This repeats the grant from 0042 so it is applied even if 0042 was skipped. Row security
--    (deals_read_own) still limits every read to the person's own deals; writes stay revoked.

grant select on public.deals to authenticated;

drop policy if exists chat_files_delete_own on storage.objects;
create policy chat_files_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'chat' and (owner_id = auth.uid()::text or owner = auth.uid()));

drop function if exists public.delete_message(uuid);
create or replace function public.delete_message(p_id uuid) returns text[]
language plpgsql security definer set search_path = public as $$
declare
  m public.messages;
  last_m public.messages;
  paths text[];
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  select * into m from public.messages where id = p_id and sender_id = auth.uid();
  if not found then raise exception 'not_your_message' using errcode = '42501'; end if;

  paths := array_remove(array[m.image_path, m.file_path], null);
  delete from public.messages where id = p_id;

  -- The chat list shows the newest message that is left.
  select * into last_m from public.messages where conversation_id = m.conversation_id order by created_at desc, id desc limit 1;
  if found then
    update public.conversations set
      last_message_at = last_m.created_at,
      last_sender_id = last_m.sender_id,
      last_message_preview = case
        when last_m.body is not null and btrim(last_m.body) <> '' then left(last_m.body, 80)
        when last_m.kind = 'voice' then 'Voice message'
        when last_m.kind = 'file' then coalesce(left(last_m.file_name, 60), 'Document')
        else 'Photo'
      end
    where id = m.conversation_id;
  else
    update public.conversations set last_message_at = null, last_message_preview = null, last_sender_id = null where id = m.conversation_id;
  end if;
  return paths;
end $$;
grant execute on function public.delete_message(uuid) to authenticated;
