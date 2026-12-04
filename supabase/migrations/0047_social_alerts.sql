-- 0047: alerts for recommendations, saved listings and reviews.
--   "Aubrey Kuseli has recommended your profile"
--   "Aubrey Kuseli has saved your listing"  (body: the listing name)
--   "Aubrey Kuseli left you a 5 star review" (body: the start of the comment)
-- Each alert opens the right screen when tapped (data.route) and is sent as a push by the existing
-- notification-dispatch function, because it is a normal row in public.notifications.
-- Alerts never block the action itself: any failure inside is swallowed. Safe to run more than once.

-- Name shown in the alert: the seller display name when the person is a seller, otherwise the full name.
create or replace function public.alert_name(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(
    nullif(trim(case when p.role = 'seller' then p.seller_display_name end), ''),
    nullif(trim(p.full_name), ''),
    nullif(trim(p.username), ''),
    'Someone')
  from public.profiles p where p.id = p_user;
$$;
revoke all on function public.alert_name(uuid) from public, anon, authenticated;

-- Recommendations -------------------------------------------------------------------------------------
create or replace function public.recommendation_alert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    perform public.notify_user(
      new.recommended_id, 'system',
      coalesce(public.alert_name(new.recommender_id), 'Someone') || ' has recommended your profile',
      null,
      jsonb_build_object('route', 'profile', 'user_id', new.recommender_id, 'kind', 'recommendation'),
      'rec:' || new.recommender_id::text || ':' || new.recommended_id::text);
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists recommendations_alert on public.recommendations;
create trigger recommendations_alert after insert on public.recommendations
  for each row execute function public.recommendation_alert();

-- Saved listings --------------------------------------------------------------------------------------
create or replace function public.favorite_alert() returns trigger
language plpgsql security definer set search_path = public as $$
declare l record;
begin
  begin
    select id, owner_id, title into l from public.listings where id = new.listing_id;
    if found and l.owner_id is not null and l.owner_id <> new.user_id then
      perform public.notify_user(
        l.owner_id, 'system',
        coalesce(public.alert_name(new.user_id), 'Someone') || ' has saved your listing',
        l.title,
        jsonb_build_object('route', 'listing', 'listing_id', l.id, 'kind', 'save'),
        'fav:' || new.user_id::text || ':' || new.listing_id::text);
    end if;
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists favorites_alert on public.favorites;
create trigger favorites_alert after insert on public.favorites
  for each row execute function public.favorite_alert();

-- Reviews ---------------------------------------------------------------------------------------------
create or replace function public.review_alert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    perform public.notify_user(
      new.seller_id, 'system',
      coalesce(public.alert_name(new.reviewer_id), 'Someone') || ' left you a ' || new.rating::text || ' star review',
      nullif(left(coalesce(new.comment, ''), 120), ''),
      jsonb_build_object('route', 'profile', 'user_id', new.seller_id, 'kind', 'review'),
      'review:' || new.id::text);
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists reviews_alert on public.reviews;
create trigger reviews_alert after insert on public.reviews
  for each row execute function public.review_alert();
