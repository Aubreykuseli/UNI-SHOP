-- 0024: fixes for messaging, likes and presence.

-- 1. user_presence reads failed with "permission denied for function presence_shared".
--    RLS policies run as the signed-in user, so the helper functions need EXECUTE for authenticated.
grant execute on function public.presence_shared(uuid) to authenticated;
grant execute on function public.shares_conversation(uuid, uuid) to authenticated;

-- 2. Test accounts. Two accounts on one phone count as "linked" and cannot message or like each other.
--    Keep that rule for real users, but let you exempt your own test accounts.
--    Add one in the SQL editor:  insert into public.link_check_exempt (user_id) values ('<uuid>');
--    Remove them again before launch:  delete from public.link_check_exempt;
create table if not exists public.link_check_exempt (
  user_id uuid primary key references public.profiles(id) on delete cascade
);
alter table public.link_check_exempt enable row level security;
revoke all on public.link_check_exempt from anon, authenticated;

create or replace function public.account_linked(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_a is not null and p_b is not null and p_a <> p_b
    and not exists (select 1 from public.link_check_exempt e where e.user_id in (p_a, p_b))
    and (
    exists (select 1 from public.user_devices x join public.user_devices y on y.device_hash = x.device_hash and y.user_id = p_b where x.user_id = p_a)
    or exists (
      select 1 from public.profiles a join public.profiles b on b.id = p_b
      where a.id = p_a and (
        (public.phone_key(a.phone) is not null and public.phone_key(a.phone) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp)))
        or (public.phone_key(a.seller_whatsapp) is not null and public.phone_key(a.seller_whatsapp) in (public.phone_key(b.phone), public.phone_key(b.seller_whatsapp)))
      )
    )
  );
$$;
