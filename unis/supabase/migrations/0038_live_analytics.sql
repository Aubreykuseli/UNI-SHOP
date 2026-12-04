-- 0038: analytics that actually count.
-- Before: one bad event in a batch (a rate limit hit, a deleted listing) raised an error, the whole batch
-- rolled back, and the app dropped it silently, so the dashboard stayed at 0.
-- Now every event is handled on its own: a bad event is skipped, the rest are saved.
-- Views, contact clicks and shares from the owner or a linked account are still ignored on purpose, so a
-- seller testing with their own account will not see numbers move.

create or replace function public.track_events(p_events jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  e jsonb;
  v_uid uuid := auth.uid();
  v_key text;
  v_listing uuid;
  v_type text;
  v_owner uuid;
begin
  if jsonb_typeof(p_events) <> 'array' or jsonb_array_length(p_events) > 50 then
    raise exception 'invalid_events';
  end if;
  for e in select * from jsonb_array_elements(p_events) loop
    begin
      v_type := e ->> 'type';
      v_key := left(coalesce(v_uid::text, e ->> 'key', ''), 64);
      continue when v_key = '' or v_type is null or v_type not in ('view', 'message_click', 'whatsapp_click', 'share', 'map_open');
      v_listing := (e ->> 'listing_id')::uuid;
      perform public.rate_limit_hit('track:' || v_key, 300, 60);
      select owner_id into v_owner from public.listings where id = v_listing and status = 'active';
      continue when v_owner is null or v_owner = v_uid or coalesce(public.account_linked(v_uid, v_owner), false);
      insert into public.listing_events (listing_id, owner_id, viewer_id, viewer_key, event_type)
      values (v_listing, v_owner, v_uid, v_key, v_type);
      if v_type = 'view' then
        insert into public.listing_counters (listing_id, views) values (v_listing, 1)
          on conflict (listing_id) do update set views = public.listing_counters.views + 1;
      elsif v_type in ('message_click', 'whatsapp_click') then
        insert into public.listing_counters (listing_id, contacts) values (v_listing, 1)
          on conflict (listing_id) do update set contacts = public.listing_counters.contacts + 1;
      end if;
    exception when others then
      continue; -- skip this one event, keep the rest of the batch
    end;
  end loop;
end $$;
grant execute on function public.track_events(jsonb) to anon, authenticated;
