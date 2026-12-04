-- 0039: delete in chat.
--  * delete_message: the sender deletes one of their own messages (text, photo, voice note, document) for
--    everyone. The file is removed from storage and the other person's open chat drops it live.
--  * clear_chat: "Delete chat" removes the whole conversation from MY list and history only. The other person
--    keeps their copy. If they write again, the chat comes back showing only the new messages.

-- Deleted rows must reach open chats through Realtime (filtered DELETE events need the full old row).
alter table public.messages replica identity full;

create table if not exists public.conversation_clears (
  user_id uuid not null references public.profiles(id) on delete cascade,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  cleared_at timestamptz not null default now(),
  primary key (user_id, conversation_id)
);
alter table public.conversation_clears enable row level security;
drop policy if exists conversation_clears_own on public.conversation_clears;
create policy conversation_clears_own on public.conversation_clears for select to authenticated using (user_id = auth.uid());

create or replace function public.delete_message(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  m public.messages;
  last_m public.messages;
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  select * into m from public.messages where id = p_id and sender_id = auth.uid();
  if not found then raise exception 'not_your_message' using errcode = '42501'; end if;

  delete from storage.objects
   where bucket_id = 'chat' and name in (select x from unnest(array[m.image_path, m.file_path]) as x where x is not null);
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
end $$;
grant execute on function public.delete_message(uuid) to authenticated;

create or replace function public.clear_chat(p_conv uuid) returns timestamptz
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  if not public.is_participant(p_conv, auth.uid()) then raise exception 'not_allowed' using errcode = '42501'; end if;
  insert into public.conversation_clears (user_id, conversation_id, cleared_at) values (auth.uid(), p_conv, now())
  on conflict (user_id, conversation_id) do update set cleared_at = now();
  -- Alerts about this chat go too.
  delete from public.notifications where user_id = auth.uid() and type = 'message' and data ->> 'conversation_id' = p_conv::text;
  return (select cleared_at from public.conversation_clears where user_id = auth.uid() and conversation_id = p_conv);
end $$;
grant execute on function public.clear_chat(uuid) to authenticated;

-- The list skips chats I cleared (until a newer message arrives) and only counts unread messages after the clear.
create or replace function public.my_conversations(p_after timestamptz default null, p_limit int default 30)
returns table (
  id uuid, listing_id uuid, listing_title text, listing_image text, listing_price numeric,
  other_id uuid, other_name text, other_avatar text, other_verified boolean,
  last_message_at timestamptz, last_message_preview text, last_sender_id uuid, unread_count int, i_blocked boolean
)
language sql stable security definer set search_path = public as $$
  select c.id, c.listing_id, c.listing_title, c.listing_image, c.listing_price,
         o.id,
         case when o.id = c.seller_id and o.seller_display_name is not null then o.seller_display_name else coalesce(o.full_name, o.username, 'Student') end,
         o.avatar_path, (o.verification_status = 'verified'),
         c.last_message_at, c.last_message_preview, c.last_sender_id,
         (select count(*) from public.messages m
           where m.conversation_id = c.id and m.sender_id <> auth.uid() and m.read_at is null
             and (cc.cleared_at is null or m.created_at > cc.cleared_at))::int,
         exists (select 1 from public.user_blocks b where b.blocker_id = auth.uid() and b.blocked_id = o.id)
  from public.conversations c
  join public.profiles o on o.id = case when c.buyer_id = auth.uid() then c.seller_id else c.buyer_id end
  left join public.conversation_clears cc on cc.conversation_id = c.id and cc.user_id = auth.uid()
  where (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
    and c.last_message_at is not null
    and (cc.cleared_at is null or c.last_message_at > cc.cleared_at)
    and (p_after is null or c.last_message_at < p_after)
  order by c.last_message_at desc
  limit least(greatest(p_limit, 1), 50);
$$;
grant execute on function public.my_conversations(timestamptz, int) to authenticated;

-- The unread badge ignores messages from before a cleared chat.
create or replace function public.unread_message_count() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.messages m
  join public.conversations c on c.id = m.conversation_id
  left join public.conversation_clears cc on cc.conversation_id = c.id and cc.user_id = auth.uid()
  where (c.buyer_id = auth.uid() or c.seller_id = auth.uid()) and m.sender_id <> auth.uid() and m.read_at is null
    and (cc.cleared_at is null or m.created_at > cc.cleared_at);
$$;
grant execute on function public.unread_message_count() to authenticated;
