-- Stage 2 policies, storage, realtime, seed and schedules.
alter table public.rate_limits enable row level security;           -- no policies: server only
alter table public.listing_drafts enable row level security;
alter table public.listing_counters enable row level security;      -- no policies: read through RPCs
alter table public.favorites enable row level security;
alter table public.listing_events enable row level security;        -- no policies: written by RPC and triggers
alter table public.reviews enable row level security;
alter table public.reports enable row level security;
alter table public.user_blocks enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.payments enable row level security;

create policy drafts_own on public.listing_drafts for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy favorites_own on public.favorites for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy reviews_insert on public.reviews for insert to authenticated
  with check (reviewer_id = auth.uid());
create policy reviews_update_own on public.reviews for update to authenticated
  using (reviewer_id = auth.uid()) with check (reviewer_id = auth.uid());
create policy reviews_delete_own on public.reviews for delete to authenticated using (reviewer_id = auth.uid());
create policy reviews_read_own on public.reviews for select to authenticated using (reviewer_id = auth.uid() or seller_id = auth.uid());
create trigger reviews_guard before insert on public.reviews
  for each row execute function public.enforce_clean_text_cols();

create policy reports_insert on public.reports for insert to authenticated with check (reporter_id = auth.uid() and status = 'open');
create policy reports_read_own on public.reports for select to authenticated using (reporter_id = auth.uid());
create trigger reports_guard before insert on public.reports
  for each row execute function public.enforce_clean_text_cols();

create policy blocks_own on public.user_blocks for all to authenticated
  using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

-- Conversations are created through start_conversation() only.
create policy conversations_read on public.conversations for select to authenticated
  using (buyer_id = auth.uid() or seller_id = auth.uid());

create policy messages_read on public.messages for select to authenticated
  using (public.is_participant(conversation_id, auth.uid()));
create policy messages_insert on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.chat_allowed(conversation_id, auth.uid()));

create policy notifications_read on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notifications_update on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notifications_delete on public.notifications for delete to authenticated using (user_id = auth.uid());
revoke update on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;

create policy prefs_own on public.notification_preferences for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy payments_read_own on public.payments for select to authenticated using (user_id = auth.uid());

-- Listings: owners may not tamper with photo paths outside their folder (trigger above)
-- and cannot edit while their plan is inactive, except to archive.
drop policy if exists listings_owner_update on public.listings;
create policy listings_owner_update on public.listings for update to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid() and (status in ('archived', 'sold') or public.user_has_access(auth.uid())));

-- Realtime: row changes respect the select policies above.
do $$
begin
  begin alter publication supabase_realtime add table public.messages; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.notifications; exception when duplicate_object then null; end;
end $$;

-- Storage: private chat bucket (path <conversation>/<user>/<file>).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('chat', 'chat', false, 524288, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy chat_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'chat'
    and (storage.foldername(name))[2] = auth.uid()::text
    and public.chat_allowed(((storage.foldername(name))[1])::uuid, auth.uid()));
create policy chat_select on storage.objects for select to authenticated
  using (bucket_id = 'chat' and public.is_participant(((storage.foldername(name))[1])::uuid, auth.uid()));

-- Listing photos can be deleted by their owner (draft edits, removed photos).
-- (insert/delete policies for the listings bucket exist from 0003.)

-- Seed: subcategories.
insert into public.categories (parent_id, name, slug, sort_order)
select p.id, v.name, v.slug, v.ord
from (values
  ('books-study', 'Textbooks', 'textbooks', 1), ('books-study', 'Past papers and notes', 'notes', 2), ('books-study', 'Novels', 'novels', 3),
  ('electronics', 'Laptops', 'laptops', 1), ('electronics', 'Calculators', 'calculators', 2), ('electronics', 'Audio', 'audio', 3), ('electronics', 'Chargers and cables', 'chargers', 4),
  ('phones', 'Smartphones', 'smartphones', 1), ('phones', 'Cases and screen guards', 'phone-cases', 2), ('phones', 'Power banks', 'power-banks', 3),
  ('fashion', 'Men', 'fashion-men', 1), ('fashion', 'Women', 'fashion-women', 2), ('fashion', 'Shoes', 'shoes', 3), ('fashion', 'Bags', 'bags', 4),
  ('food', 'Cooked meals', 'meals', 1), ('food', 'Snacks', 'snacks', 2), ('food', 'Groceries', 'groceries', 3),
  ('accommodation', 'Rooms to rent', 'rooms', 1), ('accommodation', 'Roommate wanted', 'roommates', 2),
  ('furniture', 'Beds and mattresses', 'beds', 1), ('furniture', 'Desks and chairs', 'desks', 2), ('furniture', 'Kitchen items', 'kitchen', 3),
  ('beauty', 'Skincare', 'skincare', 1), ('beauty', 'Hair products', 'hair', 2),
  ('services', 'Tutoring', 'tutoring', 1), ('services', 'Printing and binding', 'printing', 2), ('services', 'Hair and beauty', 'hair-beauty-services', 3),
  ('services', 'Repairs', 'repairs', 4), ('services', 'Delivery and errands', 'delivery', 5), ('services', 'Laundry', 'laundry', 6),
  ('sports', 'Equipment', 'sports-equipment', 1), ('sports', 'Kits and wear', 'sports-wear', 2),
  ('stationery', 'Pens and notebooks', 'notebooks', 1), ('stationery', 'Art supplies', 'art-supplies', 2)
) as v(parent_slug, name, slug, ord)
join public.categories p on p.slug = v.parent_slug and p.parent_id is null
on conflict (slug) do nothing;

-- Hourly housekeeping without any secret: expire plans, send reminders, expire stale charges.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('subscription-maintenance', '5 * * * *', $job$ select public.run_subscription_maintenance() $job$);
  end if;
end $$;
