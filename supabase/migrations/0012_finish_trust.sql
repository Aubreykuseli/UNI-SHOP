-- Stage 7: finishes the trust and safety work.
-- 1. Activity between linked accounts is removed and the listing counters are corrected.
-- 2. Reviews from before confirmed deals are checked: linked or reciprocal ones are held, the rest count for half.
-- 3. Reviews show whether they are a verified purchase.
-- 4. Strike and appeal notifications open the Account standing screen.

-- 1. Linked activity ---------------------------------------------------------------------------------
create or replace function public.purge_linked_activity(p_a uuid, p_b uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  -- Saves between the two are removed; the favorites trigger lowers the counters.
  delete from public.favorites f using public.listings l
   where l.id = f.listing_id
     and ((f.user_id = p_a and l.owner_id = p_b) or (f.user_id = p_b and l.owner_id = p_a));
  -- Their views, contacts and other events are removed and the counters are lowered to match.
  with del as (
    delete from public.listing_events e
     where (e.viewer_id = p_a and e.owner_id = p_b) or (e.viewer_id = p_b and e.owner_id = p_a)
    returning e.listing_id, e.event_type
  )
  update public.listing_counters c
     set views = greatest(c.views - d.v, 0), contacts = greatest(c.contacts - d.k, 0)
    from (
      select listing_id,
             count(*) filter (where event_type = 'view') as v,
             count(*) filter (where event_type in ('message_click', 'whatsapp_click')) as k
      from del group by listing_id
    ) d
   where c.listing_id = d.listing_id;
  -- Reviews between linked accounts are held out of the public rating.
  update public.reviews set status = 'held'
   where status = 'published'
     and ((reviewer_id = p_a and seller_id = p_b) or (reviewer_id = p_b and seller_id = p_a));
end $$;
revoke all on function public.purge_linked_activity(uuid, uuid) from public, anon, authenticated;

create or replace function public.register_device(p_device text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  h text;
  o record;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  if p_device is null or char_length(p_device) not between 16 and 128 then raise exception 'invalid_device'; end if;
  perform public.rate_limit_hit('device:' || v_uid::text, 20, 86400);
  h := encode(sha256(convert_to(p_device, 'utf8')), 'hex');
  insert into public.user_devices (user_id, device_hash) values (v_uid, h)
  on conflict (user_id, device_hash) do update set last_seen = now();
  for o in select distinct user_id from public.user_devices where device_hash = h and user_id <> v_uid limit 10 loop
    perform public.raise_flag(v_uid, 'linked_account', 15, 'Shares a device with another account', jsonb_build_object('other', o.user_id));
    perform public.raise_flag(o.user_id, 'linked_account', 15, 'Shares a device with another account', jsonb_build_object('other', v_uid));
    perform public.purge_linked_activity(v_uid, o.user_id);
  end loop;
end $$;

create or replace function public.run_abuse_scan() returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  -- Accounts that used up a daily cap on contact reveals, new chats or posting.
  for r in
    select split_part(key, ':', 1) as kind, split_part(key, ':', 2) as uid, hits
    from public.rate_limits
    where bucket > now() - interval '1 day'
      and split_part(key, ':', 1) in ('contact', 'newchat', 'post')
      and split_part(key, ':', 2) ~ '^[0-9a-f-]{36}$'
      and hits >= case split_part(key, ':', 1) when 'contact' then 40 when 'newchat' then 30 else 20 end
  loop
    perform public.raise_flag(r.uid::uuid,
      case r.kind when 'contact' then 'contact_scraping' when 'newchat' then 'chat_spam' else 'listing_spam' end,
      25, 'Reached the daily limit', jsonb_build_object('hits', r.hits));
  end loop;
  -- Listings or people reported by several different users in a day.
  for r in
    select coalesce(l.owner_id, case when rp.target_type = 'user' then rp.target_id end) as uid, count(distinct rp.reporter_id) as n
    from public.reports rp left join public.listings l on rp.target_type = 'listing' and l.id = rp.target_id
    where rp.created_at > now() - interval '1 day' and rp.target_type in ('listing', 'user')
    group by 1 having count(distinct rp.reporter_id) >= 3
  loop
    perform public.raise_flag(r.uid, 'reported_often', 25, 'Reported by several people in 24 hours', jsonb_build_object('reporters', r.n));
  end loop;
  -- Accounts sharing a phone or WhatsApp number.
  for r in
    select a.id as a, b.id as b from public.profiles a join public.profiles b on a.id < b.id
    where public.phone_key(a.phone) is not null
      and public.phone_key(a.phone) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp))
    limit 200
  loop
    perform public.raise_flag(r.a, 'linked_account', 15, 'Shares a phone number with another account', jsonb_build_object('other', r.b));
    perform public.raise_flag(r.b, 'linked_account', 15, 'Shares a phone number with another account', jsonb_build_object('other', r.a));
    perform public.purge_linked_activity(r.a, r.b);
  end loop;
end $$;

-- 2 and 3. Reviews -------------------------------------------------------------------------------------
-- Reviews without a confirmed deal count for half. Verified purchases count in full.
create or replace function public.seller_rating(p_seller uuid) returns table (average numeric, total int)
language sql stable security definer set search_path = public as $$
  with r as (
    select rv.rating::numeric as rating,
           (case when extract(epoch from (rv.created_at - p.created_at)) / 86400 < 7 then 0.4
                 when extract(epoch from (rv.created_at - p.created_at)) / 86400 < 30 then 0.7
                 else 1.0 end)
           * (case when p.verification_status = 'verified' then 1.15 else 1.0 end)
           * (case when rv.deal_id is null then 0.5 else 1.0 end) as w
    from public.reviews rv join public.profiles p on p.id = rv.reviewer_id
    where rv.seller_id = p_seller and rv.status = 'published'
  )
  select case when count(*) = 0 then 0::numeric
              else round((coalesce(sum(w * rating), 0) + 3 * 4.0) / (coalesce(sum(w), 0) + 3), 1) end,
         count(*)::int
  from r;
$$;

drop function if exists public.seller_reviews(uuid, timestamptz, int);
create or replace function public.seller_reviews(p_seller uuid, p_after timestamptz default null, p_limit int default 10)
returns table (id uuid, reviewer_id uuid, rating int, comment text, created_at timestamptz, reviewer_name text, reviewer_verified boolean, verified_purchase boolean)
language sql stable security definer set search_path = public as $$
  select r.id, r.reviewer_id, r.rating, r.comment, r.created_at, coalesce(p.full_name, p.username, 'Student'),
         (p.verification_status = 'verified'), (r.deal_id is not null)
  from public.reviews r join public.profiles p on p.id = r.reviewer_id
  where r.seller_id = p_seller and r.status = 'published' and (p_after is null or r.created_at < p_after)
  order by r.created_at desc limit least(greatest(p_limit, 1), 30);
$$;
grant execute on function public.seller_reviews(uuid, timestamptz, int) to anon, authenticated;

-- One time check of reviews written before deals existed: linked or reciprocal pairs are held.
update public.reviews r set status = 'held'
 where r.deal_id is null and r.status = 'published'
   and (public.account_linked(r.reviewer_id, r.seller_id)
        or exists (select 1 from public.reviews x where x.reviewer_id = r.seller_id and x.seller_id = r.reviewer_id));

-- 4. Strike notifications open the Account standing screen -----------------------------------------
create or replace function public.moderate_issue_strike(p_user uuid, p_level text, p_reason text, p_days int default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare s uuid;
begin
  if p_level not in ('warning', 'content_removed', 'suspension') then raise exception 'invalid_level'; end if;
  insert into public.strikes (user_id, level, reason, issued_by, expires_at)
  values (p_user, p_level, p_reason, auth.uid(), case when p_days is null then null else now() + make_interval(days => p_days) end)
  returning id into s;
  if p_level = 'suspension' then
    update public.profiles set suspended_until = coalesce(now() + make_interval(days => p_days), 'infinity'::timestamptz) where id = p_user;
  end if;
  update public.risk_flags set status = 'actioned', reviewed_at = now(), updated_at = now() where user_id = p_user and status in ('open', 'reviewing');
  perform public.notify_user(p_user,
    case p_level when 'warning' then 'Warning on your account' when 'content_removed' then 'Content removed' else 'Account suspended' end,
    p_reason || ' You can appeal from your account.', jsonb_build_object('route', 'standing', 'kind', 'strike', 'strike_id', s), 'strike:' || s::text);
  perform public.audit_event(auth.uid(), 'strike_' || p_level, 'profile', p_user::text, jsonb_build_object('strike', s, 'reason', p_reason, 'days', p_days));
  return s;
end $$;

create or replace function public.moderate_decide_appeal(p_strike uuid, p_overturn boolean) returns void
language plpgsql security definer set search_path = public as $$
declare s public.strikes;
begin
  select * into s from public.strikes where id = p_strike and appeal_status = 'submitted';
  if not found then raise exception 'appeal_not_found'; end if;
  update public.strikes set appeal_status = case when p_overturn then 'overturned' else 'upheld' end, decided_at = now() where id = s.id;
  if p_overturn and s.level = 'suspension' then
    update public.profiles set suspended_until = null where id = s.user_id;
  end if;
  perform public.notify_user(s.user_id, 'Appeal decided', case when p_overturn then 'Your appeal was accepted.' else 'Your appeal was reviewed and the decision stands.' end,
    jsonb_build_object('route', 'standing', 'kind', 'strike', 'strike_id', s.id), 'appeal:' || s.id::text);
  perform public.audit_event(auth.uid(), 'appeal_decided', 'strike', s.id::text, jsonb_build_object('overturned', p_overturn));
end $$;

-- Clean up anything between accounts that already share a phone or WhatsApp number.
select public.run_abuse_scan();
