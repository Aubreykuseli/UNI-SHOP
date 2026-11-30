-- 0025: blocked people cannot message each other, in either direction.
-- The insert policy on messages already checks chat_allowed(); this adds the same check inside the
-- insert trigger so it also holds for photos, voice notes and documents, and gives a clear error.

create or replace function public.message_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if exists (
    select 1 from public.conversations c
    join public.user_blocks b
      on (b.blocker_id = c.buyer_id and b.blocked_id = c.seller_id)
      or (b.blocker_id = c.seller_id and b.blocked_id = c.buyer_id)
    where c.id = new.conversation_id
  ) then
    raise exception 'blocked' using errcode = '42501';
  end if;
  if not public.text_is_clean(new.body) then
    raise exception 'content_not_allowed' using errcode = '23514';
  end if;
  if public.is_suspended(new.sender_id) then raise exception 'account_suspended'; end if;
  if (new.image_path is not null and split_part(new.image_path, '/', 1) <> new.conversation_id::text)
     or (new.file_path is not null and split_part(new.file_path, '/', 1) <> new.conversation_id::text) then
    raise exception 'invalid_attachment' using errcode = '23514';
  end if;
  perform public.rate_limit_hit('msg:' || new.sender_id::text, 30, 60);
  new.delivered_at := null;
  new.read_at := null;
  new.payment_warning := coalesce(new.body ~* '(advance|deposit|up-?front|pay (me )?first|send (me )?(the )?(money|cash|payment) (first|now|before)|western union|before (you )?(see|meet|collect))', false);
  if new.payment_warning then
    select count(*) into n from public.messages m
     where m.sender_id = new.sender_id and m.payment_warning and m.created_at > now() - interval '24 hours';
    if n >= 2 then
      perform public.raise_flag(new.sender_id, 'payment_pressure', 20, 'Repeated advance payment requests in chat', jsonb_build_object('conversation', new.conversation_id));
    end if;
  end if;
  return new;
end $$;

-- Lets the app know that a chat is closed because of a block, without saying who blocked whom.
-- Only the two people in the conversation get an answer.
create or replace function public.chat_is_blocked(p_conv uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversations c
    where c.id = p_conv
      and auth.uid() in (c.buyer_id, c.seller_id)
      and exists (
        select 1 from public.user_blocks b
        where (b.blocker_id = c.buyer_id and b.blocked_id = c.seller_id)
           or (b.blocker_id = c.seller_id and b.blocked_id = c.buyer_id)
      )
  );
$$;
grant execute on function public.chat_is_blocked(uuid) to authenticated;
