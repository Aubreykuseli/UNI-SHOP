-- 0020: nobody can save (favourite) their own product or service.
-- The app hides the heart on your own listings; this makes the database refuse it too.

create or replace function public.favorite_block_own() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.listings l where l.id = new.listing_id and l.owner_id = new.user_id) then
    raise exception 'own_listing_favorite' using errcode = 'P0001';
  end if;
  return new;
end $$;

drop trigger if exists favorites_block_own on public.favorites;
-- Named so it fires before favorites_after_insert (triggers run in name order): "a" < "f".
drop trigger if exists a_favorites_block_own on public.favorites;
create trigger a_favorites_block_own before insert on public.favorites
  for each row execute function public.favorite_block_own();

-- Remove any self-saves that already exist (counters are fixed by the favorites_after_delete trigger).
delete from public.favorites f
using public.listings l
where l.id = f.listing_id and l.owner_id = f.user_id;
