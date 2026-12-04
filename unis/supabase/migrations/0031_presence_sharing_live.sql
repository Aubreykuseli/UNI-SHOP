-- 0031: switching "online status and last seen" off takes effect for the people you chat with at once.
-- Row security hides your row from them as soon as sharing is off, so they would never hear the change.
-- Marking you offline first, while the row is still visible to them, makes their "online" disappear
-- immediately; their open chat then asks again and your status is gone.
create or replace function public.set_presence_sharing(p_share boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  if not coalesce(p_share, true) then
    update public.user_presence set online = false, last_seen_at = now() where user_id = auth.uid() and share;
  end if;
  insert into public.user_presence (user_id, online, last_seen_at, share)
  values (auth.uid(), false, now(), coalesce(p_share, true))
  on conflict (user_id) do update set share = excluded.share;
end $$;
grant execute on function public.set_presence_sharing(boolean) to authenticated;

-- Own-row changes (the Settings switch on another device) and DELETEs need the full old row.
alter table public.user_presence replica identity full;
