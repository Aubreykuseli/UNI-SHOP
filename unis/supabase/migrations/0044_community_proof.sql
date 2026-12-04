-- Community proof for the sign in, sign up and onboarding screens: how many students have joined and a few of
-- their real profile photos (people without a photo show their initials in the app).
--
-- Only finished, not suspended profiles count. Only a first name and last initial and the public avatar path
-- are returned (the avatars bucket is already public and photos already show on listings and profiles).
-- Guests can call it, so it is rate limited like social_proof.

create or replace function public.community_proof(p_limit int default 6) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_limit int := least(greatest(coalesce(p_limit, 6), 0), 8);
  v_total bigint;
  v_members jsonb;
begin
  perform public.rate_limit_hit('communityproof:' || coalesce(v_uid::text, 'ip:' || coalesce(public.client_ip(), 'unknown')),
    case when v_uid is null then 30 else 90 end, 60);

  select count(*) into v_total from public.profiles pr where pr.profile_completed;

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', case when position(' ' in x.full_name) > 0
                        then split_part(x.full_name, ' ', 1) || ' ' || upper(left((regexp_match(x.full_name, '(\S+)$'))[1], 1)) || '.'
                        else x.full_name end,
           'avatar_path', nullif(x.avatar_path, '')
         ) order by x.has_photo desc, x.created_at desc), '[]'::jsonb)
  into v_members
  from (
    select btrim(pr.full_name) as full_name, pr.avatar_path, pr.created_at,
           (coalesce(pr.avatar_path, '') <> '') as has_photo
    from public.profiles pr
    where pr.profile_completed
      and coalesce(btrim(pr.full_name), '') <> ''
      and not public.is_suspended(pr.id)
    order by (coalesce(pr.avatar_path, '') <> '') desc, pr.created_at desc
    limit v_limit
  ) x;

  return jsonb_build_object('total', v_total, 'members', v_members);
end $$;
grant execute on function public.community_proof(int) to anon, authenticated;
