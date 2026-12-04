-- Stage 8: no free trial. Everyone can have 4 live listings (products or services together) for free.
-- More than 4 live listings needs an active weekly or monthly plan.
--
-- "Live" means status active. Marking a listing sold, archiving or deleting it frees a slot.
-- When a paid plan ends, the 4 oldest live listings stay on and the rest are archived.

alter table public.profiles alter column trial_ends_at set default now();

create or replace function public.has_paid_plan(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.subscriptions s
    where s.user_id = uid and s.status = 'active' and s.current_period_end > now()
  );
$$;
revoke all on function public.has_paid_plan(uuid) from public, anon, authenticated;

-- Listings show to other students when the owner is not suspended and either pays or is within the free limit.
create or replace function public.user_has_access(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select not coalesce((select suspended_until > now() from public.profiles where id = uid), false)
     and (public.has_paid_plan(uid)
          or not exists (select 1 from public.listings l where l.owner_id = uid and l.status = 'active' offset 4));
$$;

-- The limit is enforced here, so the app cannot skip it by calling the API directly.
create or replace function public.listing_quota_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'active' and (tg_op = 'INSERT' or old.status is distinct from 'active') then
    if public.is_suspended(new.owner_id) then
      raise exception 'account_suspended' using errcode = '23514';
    end if;
    if not public.has_paid_plan(new.owner_id)
       and (select count(*) from public.listings l where l.owner_id = new.owner_id and l.status = 'active' and l.id <> new.id) >= 4 then
      raise exception 'listing_limit' using errcode = '23514';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists listings_access on public.listings;
drop trigger if exists listings_quota on public.listings;
create trigger listings_quota before insert or update on public.listings
  for each row execute function public.listing_quota_guard();

create or replace function public.billing_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  s public.subscriptions;
  v_status text;
  v_live int;
  v_paid boolean;
begin
  if v_uid is null then raise exception 'auth_required'; end if;
  select * into s from public.subscriptions where user_id = v_uid order by current_period_end desc limit 1;
  select count(*) into v_live from public.listings where owner_id = v_uid and status = 'active';
  v_paid := public.has_paid_plan(v_uid);

  if v_paid then
    v_status := 'active';
  elsif s.id is not null and s.status in ('past_due', 'canceled') then
    v_status := s.status;
  elsif s.id is not null then
    v_status := 'expired';
  else
    v_status := 'free';
  end if;

  return jsonb_build_object(
    'status', v_status,
    'has_access', public.user_has_access(v_uid),
    'can_post', v_paid or v_live < 4,
    'live_listings', v_live,
    'free_limit', 4,
    'plan_id', s.plan_id,
    'current_period_end', s.current_period_end
  );
end $$;
grant execute on function public.billing_summary() to authenticated;

create or replace function public.run_subscription_maintenance() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  r record;
  expired int := 0;
  reminded int := 0;
  archived int := 0;
begin
  -- Plans that ended.
  for r in
    update public.subscriptions set status = 'expired'
     where status = 'active' and current_period_end <= now()
    returning id, user_id
  loop
    expired := expired + 1;
    perform public.notify_user(r.user_id, 'billing', 'Your plan has ended',
      'Your 4 oldest live listings stay on. Any others are archived until you renew.',
      jsonb_build_object('route', 'billing'), 'sub_expired:' || r.id::text);
  end loop;

  -- Owners with no paid plan and more than 4 live listings: keep the 4 oldest, archive the rest.
  for r in
    select l.owner_id from public.listings l
     where l.status = 'active' and not public.has_paid_plan(l.owner_id)
     group by l.owner_id having count(*) > 4
  loop
    with ranked as (
      select id, row_number() over (order by created_at, id) as rn
      from public.listings where owner_id = r.owner_id and status = 'active'
    )
    update public.listings set status = 'archived' where id in (select id from ranked where rn > 4);
    archived := archived + 1;
    perform public.notify_user(r.owner_id, 'billing', 'Some listings were archived',
      'Free accounts can have 4 live listings. Your 4 oldest stay on. Choose a plan to put the others back.',
      jsonb_build_object('route', 'billing'), 'over_limit:' || r.owner_id::text || ':' || to_char(now(), 'YYYYMMDD'));
  end loop;

  -- Reminders: 3 days and 1 day before a paid plan ends.
  for r in
    select s.id, s.user_id, s.current_period_end from public.subscriptions s
     where s.status = 'active' and s.current_period_end > now() and s.current_period_end <= now() + interval '3 days'
  loop
    perform public.notify_user(r.user_id, 'reminder',
      case when r.current_period_end <= now() + interval '1 day' then 'Your plan ends within a day' else 'Your plan ends in 3 days' end,
      'Renew now to keep all your listings live.',
      jsonb_build_object('route', 'billing'),
      case when r.current_period_end <= now() + interval '1 day' then 'sub_1d:' else 'sub_3d:' end || r.id::text);
    reminded := reminded + 1;
  end loop;

  -- Charges that never completed.
  update public.payments set status = 'expired', completed_at = now()
   where status = 'pending' and created_at < now() - interval '20 minutes';

  delete from public.rate_limits where bucket < now() - interval '2 days';
  delete from public.listing_events where created_at < now() - interval '400 days';

  return jsonb_build_object('expired', expired, 'reminded', reminded, 'archived_owners', archived);
end $$;
revoke all on function public.run_subscription_maintenance() from public, anon, authenticated;
grant execute on function public.run_subscription_maintenance() to service_role;

-- Applies the new rule to accounts that already have more than 4 live listings.
select public.run_subscription_maintenance();
