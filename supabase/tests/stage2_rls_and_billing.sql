-- Integration checks for RLS, billing, chat, editing, recommendations and privacy. Needs migrations 0001 to 0008. Run in the Supabase SQL editor on a
-- non-production project (or with `supabase db test`). Everything is rolled back at the end.
-- Not run in the build environment: treat the first run as part of setup.
begin;

create or replace function pg_temp.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST FAILED: %', msg; end if;
end $$;

do $$
declare
  seller uuid := gen_random_uuid();
  buyer uuid := gen_random_uuid();
  stranger uuid := gen_random_uuid();
  lst uuid := gen_random_uuid();
  pay uuid := gen_random_uuid();
  conv uuid;
  n int;
  threw boolean;
begin
  insert into auth.users (id, email, aud, role) values
    (seller, 'seller@test.local', 'authenticated', 'authenticated'),
    (buyer, 'buyer@test.local', 'authenticated', 'authenticated'),
    (stranger, 'stranger@test.local', 'authenticated', 'authenticated');

  -- Seller with an ended trial and one active listing.
  update public.profiles set role = 'seller', seller_display_name = 'Test Shop', seller_whatsapp = '+265888000000',
    trial_ends_at = now() - interval '1 day' where id = seller;
  insert into public.listings (id, owner_id, title, price, status) values (lst, seller, 'Casio calculator', 15000, 'active');

  -- 1. Expired seller: listing is hidden from strangers (feed RPC and table).
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
  select count(*) into n from public.search_listings(p_query => 'calculator');
  perform pg_temp.check(n = 0, 'expired seller listing must be hidden from search');
  select count(*) into n from public.listings where id = lst;
  perform pg_temp.check(n = 0, 'expired seller listing must be hidden from table reads');
  execute 'reset role';

  -- 2. Owner still sees their own listing.
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', seller)::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.listings where id = lst;
  perform pg_temp.check(n = 1, 'owner must still see own listing when disabled');
  execute 'reset role';

  -- 3. Paying restores visibility (idempotent activation).
  insert into public.payments (id, user_id, plan_id, amount_mwk, charge_id) values (pay, seller, 'weekly', 1500, 'test-charge-1');
  perform public.activate_subscription(pay);
  perform public.activate_subscription(pay);
  select count(*) into n from public.subscriptions where user_id = seller and status = 'active';
  perform pg_temp.check(n = 1, 'activation must be idempotent');
  execute 'set local role anon';
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  select count(*) into n from public.search_listings(p_query => 'calculator');
  perform pg_temp.check(n = 1, 'listing must be visible after renewal');
  execute 'reset role';

  -- 4. People cannot grant themselves verification or trial time.
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', seller)::text, true);
  execute 'set local role authenticated';
  threw := false;
  begin
    update public.profiles set verification_status = 'verified' where id = seller;
  exception when others then threw := true;
  end;
  perform pg_temp.check(threw, 'verification_status must be protected');
  threw := false;
  begin
    update public.profiles set trial_ends_at = now() + interval '365 days' where id = seller;
  exception when others then threw := true;
  end;
  perform pg_temp.check(threw, 'trial_ends_at must be protected');
  execute 'reset role';

  -- 5. Chat: buyer starts a conversation, sends a message; a stranger cannot read it.
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', buyer)::text, true);
  execute 'set local role authenticated';
  conv := public.start_conversation(lst);
  insert into public.messages (conversation_id, sender_id, body) values (conv, buyer, 'Is it still available?');
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', stranger)::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.messages where conversation_id = conv;
  perform pg_temp.check(n = 0, 'a non-participant must not read messages');
  threw := false;
  begin
    insert into public.messages (conversation_id, sender_id, body) values (conv, stranger, 'hello');
  exception when others then threw := true;
  end;
  perform pg_temp.check(threw, 'a non-participant must not send messages');
  execute 'reset role';

  -- 6. Seller received an in-app notification for the message.
  select count(*) into n from public.notifications where user_id = seller and type = 'message';
  perform pg_temp.check(n = 1, 'seller must get one message notification');

  -- 7. Blocking stops new messages.
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', seller)::text, true);
  execute 'set local role authenticated';
  insert into public.user_blocks (blocker_id, blocked_id) values (seller, buyer);
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', buyer)::text, true);
  execute 'set local role authenticated';
  threw := false;
  begin
    insert into public.messages (conversation_id, sender_id, body) values (conv, buyer, 'still there?');
  exception when others then threw := true;
  end;
  perform pg_temp.check(threw, 'blocked users must not be able to message');
  execute 'reset role';

  -- 8. Moderation blocks offensive listing text.
  threw := false;
  begin
    insert into public.listings (owner_id, title, status) values (seller, 'what the fuck', 'active');
  exception when others then threw := true;
  end;
  perform pg_temp.check(threw, 'offensive titles must be rejected by the database');

  -- 9. Owners can edit their own listing; strangers cannot.
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', seller)::text, true);
  execute 'set local role authenticated';
  update public.listings set title = 'Casio calculator (edited)' where id = lst;
  select count(*) into n from public.listings where id = lst and title = 'Casio calculator (edited)';
  perform pg_temp.check(n = 1, 'owner must be able to edit own listing');
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', stranger)::text, true);
  execute 'set local role authenticated';
  update public.listings set title = 'hijacked' where id = lst;
  execute 'reset role';
  select count(*) into n from public.listings where id = lst and title = 'hijacked';
  perform pg_temp.check(n = 0, 'a stranger must not be able to edit a listing');

  -- 10. Recommendations need prior contact, then show on the public profile.
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', stranger)::text, true);
  execute 'set local role authenticated';
  threw := false;
  begin
    insert into public.recommendations (recommender_id, recommended_id) values (stranger, seller);
  exception when others then threw := true;
  end;
  perform pg_temp.check(threw, 'recommending without contact must be rejected');
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role', 'authenticated', 'sub', buyer)::text, true);
  execute 'set local role authenticated';
  insert into public.recommendations (recommender_id, recommended_id) values (buyer, seller);
  perform pg_temp.check((public.public_profile(seller) ->> 'recommend_count')::int = 1, 'recommendation must show on the public profile');
  perform pg_temp.check((public.public_profile(seller) ->> 'i_recommend')::boolean, 'viewer must see that they recommended');
  execute 'reset role';

  -- 11. Privacy: hiding the university removes it from the public profile for others.
  update public.profiles set show_university = false, college_id = (select id from public.colleges limit 1) where id = seller;
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
  perform pg_temp.check((public.public_profile(seller) ->> 'college') is null, 'hidden university must not be public');
  execute 'reset role';

  raise notice 'All stage 2 and 3 checks passed';
end $$;

rollback;
