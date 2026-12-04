-- Title Case for listing titles and proper-name case for names, enforced in the database.
-- Mirrors lib/core/utils/text_case.dart (titleCase / properName). Keep the two in step: the shared test cases
-- are in supabase/tests/text_case.sql and test/text_case_test.dart.
--
-- A trigger cleans every insert and update, so a listing or profile written by any client (the app, the
-- website, an import, the dashboard) is cleaned the same way. Then one backfill fixes rows that are already
-- saved, but ONLY rows that are entirely lower case or entirely capitals, so deliberate spellings such as
-- "iPhone 12 Pro" are never touched.

-- Capital first letter, rest lower case. Skips leading punctuation: "(new)" -> "(New)".
create or replace function public._tc_cap_part(p text) returns text
language plpgsql immutable as $$
declare
  prefix text := coalesce(substring(p from '^[^[:alpha:]]*'), '');
  rest text := substr(p, length(prefix) + 1);
begin
  if rest = '' then return p; end if;
  return prefix || upper(left(rest, 1)) || lower(substr(rest, 2));
end $$;

-- Each hyphen part gets a capital; the letter after an apostrophe only for O'Brien (one letter before it).
create or replace function public._tc_cap_word(w text) returns text
language plpgsql immutable as $$
declare
  part text;
  res text[] := '{}';
begin
  foreach part in array string_to_array(w, '-') loop
    if position('''' in part) = 2 and length(part) > 2 then
      res := res || (upper(left(part, 1)) || '''' || public._tc_cap_part(substr(part, 3)));
    else
      res := res || public._tc_cap_part(part);
    end if;
  end loop;
  return array_to_string(res, '-');
end $$;

-- as_name = false: a listing title.  as_name = true: a person's or business name.
create or replace function public.title_case_text(input text, as_name boolean default false) returns text
language plpgsql immutable as $$
declare
  small text[] := array['a','an','and','as','at','but','by','for','in','of','on','or','the','to','with','per'];
  acronyms text[] := array['hp','usb','led','lcd','ssd','hdd','tv','pc','ram','cpu','gpu','hd','fhd','uhd','tws','lg','jbl',
    'dstv','gotv','mtn','tnm','airtel','wifi','usa','uk','ps4','ps5','ac','dc','hdmi','vga','atm','id'];
  units text[] := array['gb','tb','mb','kb','mp','hz','ghz','mhz','mah','rpm','ssd','hdd'];
  surnames text[] := array['mcdonald','McDonald','mccarthy','McCarthy','mckenzie','McKenzie','mcgregor','McGregor',
    'mclaren','McLaren','mcdonnell','McDonnell','mcgrath','McGrath','mckay','McKay','mcintosh','McIntosh',
    'mcmillan','McMillan','mcneil','McNeil','mcqueen','McQueen','mcadams','McAdams','mccartney','McCartney',
    'mcallister','McAllister','mccormick','McCormick','macdonald','MacDonald','macgregor','MacGregor',
    'mackenzie','MacKenzie','macmillan','MacMillan','maclaren','MacLaren','macarthur','MacArthur'];
  trimmed text;
  words text[];
  res text[] := '{}';
  w text; lw text; core text; num text; unit text;
  i int; k int;
  shouting boolean;
begin
  if input is null then return null; end if;
  trimmed := btrim(input);
  if trimmed = '' then return ''; end if;
  words := regexp_split_to_array(trimmed, '\s+');
  shouting := trimmed ~ '[[:alpha:]]' and trimmed = upper(trimmed) and trimmed <> lower(trimmed);

  for i in 1..array_length(words, 1) loop
    w := words[i];
    lw := lower(w);
    core := regexp_replace(lw, '^[^[:alnum:]]+|[^[:alnum:]]+$', '', 'g');

    if as_name then
      if w <> lower(w) and w <> upper(w) then
        res := res || w;                                   -- mixed case on purpose: keep
      else
        k := array_position(surnames, lw);
        if k is not null and (k % 2) = 1 then
          res := res || surnames[k + 1];
        else
          res := res || public._tc_cap_word(w);
        end if;
      end if;
      continue;
    end if;

    if core = 'airtel' then res := res || replace(lw, core, 'Airtel');
    elsif core = 'wifi' then res := res || replace(lw, core, 'WiFi');
    elsif core = any(acronyms) then res := res || replace(lw, core, upper(core));
    elsif w ~ '^[0-9]' then
      if w ~ '^[0-9]+([.,][0-9]+)?[A-Za-z]+$' then
        num := substring(w from '^[0-9]+(?:[.,][0-9]+)?');
        unit := substr(w, length(num) + 1);
        if lower(unit) = any(units) or lower(unit) = 'k' then
          res := res || (num || upper(unit));
        elsif shouting then
          res := res || (num || lower(unit));
        else
          res := res || w;
        end if;
      else
        res := res || w;
      end if;
    elsif i > 1 and core = any(small) and (shouting or w <> upper(w)) then
      res := res || lw;
    elsif w ~ '[[:alpha:]]' and (w = lower(w) or shouting) then
      res := res || public._tc_cap_word(w);
    elsif w ~ '[[:alpha:]]' and w = upper(w) and length(core) > 4 then
      res := res || public._tc_cap_word(w);                -- a long word in capitals is shouting
    else
      res := res || w;                                     -- iPhone, MacBook, JBL, PS5: keep
    end if;
  end loop;

  return array_to_string(res, ' ');
end $$;

-- Triggers ------------------------------------------------------------------------------------------------
create or replace function public.listings_title_case() returns trigger
language plpgsql as $$
begin
  new.title := public.title_case_text(new.title, false);
  return new;
end $$;

drop trigger if exists listings_title_case on public.listings;
create trigger listings_title_case
  before insert or update of title on public.listings
  for each row execute function public.listings_title_case();

create or replace function public.profiles_name_case() returns trigger
language plpgsql as $$
begin
  new.full_name := public.title_case_text(new.full_name, true);
  new.seller_display_name := public.title_case_text(new.seller_display_name, true);
  return new;
end $$;

drop trigger if exists profiles_name_case on public.profiles;
create trigger profiles_name_case
  before insert or update of full_name, seller_display_name on public.profiles
  for each row execute function public.profiles_name_case();

-- Backfill: only rows that are entirely lower case or entirely capitals ---------------------------------------
-- (the triggers above fire on these updates and do the cleaning)
update public.listings
   set title = title
 where title ~ '[[:alpha:]]' and (title = lower(title) or title = upper(title));

update public.profiles
   set full_name = full_name, seller_display_name = seller_display_name
 where (full_name ~ '[[:alpha:]]' and (full_name = lower(full_name) or full_name = upper(full_name)))
    or (seller_display_name ~ '[[:alpha:]]' and (seller_display_name = lower(seller_display_name) or seller_display_name = upper(seller_display_name)));
