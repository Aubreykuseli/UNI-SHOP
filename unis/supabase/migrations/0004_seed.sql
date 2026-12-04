-- Seed data. Review and edit the college and campus list for accuracy before launch.
insert into public.colleges (name, short_name, sort_order) values
  ('University of Malawi', 'UNIMA', 1),
  ('Malawi University of Business and Applied Sciences', 'MUBAS', 2),
  ('Malawi University of Science and Technology', 'MUST', 3),
  ('Lilongwe University of Agriculture and Natural Resources', 'LUANAR', 4),
  ('Mzuzu University', 'MZUNI', 5),
  ('Kamuzu University of Health Sciences', 'KUHES', 6),
  ('Catholic University of Malawi', 'CUNIMA', 7),
  ('DMI St. John the Baptist University', 'DMI', 8),
  ('University of Livingstonia', 'UNILIA', 9),
  ('Malawi Adventist University', 'MAU', 10),
  ('Exploits University', null, 11),
  ('Blantyre International University', 'BIU', 12),
  ('Nkhoma University', null, 13),
  ('Malawi Assemblies of God University', 'MAGU', 14),
  ('Domasi College of Education', null, 15),
  ('Nalikule College of Education', null, 16),
  ('Montfort College of Special Needs Education', null, 17),
  ('Malawi College of Accountancy', 'MCA', 18),
  ('Other institution', null, 99)
on conflict (name) do nothing;

insert into public.campuses (college_id, name, city)
select c.id, v.campus, v.city
from (values
  ('University of Malawi', 'Chancellor College', 'Zomba'),
  ('Malawi University of Business and Applied Sciences', 'Blantyre Campus', 'Blantyre'),
  ('Malawi University of Science and Technology', 'Thyolo Campus', 'Thyolo'),
  ('Lilongwe University of Agriculture and Natural Resources', 'Bunda Campus', 'Lilongwe'),
  ('Lilongwe University of Agriculture and Natural Resources', 'City Campus', 'Lilongwe'),
  ('Lilongwe University of Agriculture and Natural Resources', 'NRC Campus', 'Lilongwe'),
  ('Mzuzu University', 'Luwinga Campus', 'Mzuzu'),
  ('Kamuzu University of Health Sciences', 'Blantyre Campus', 'Blantyre'),
  ('Kamuzu University of Health Sciences', 'Lilongwe Campus', 'Lilongwe'),
  ('Catholic University of Malawi', 'Nguludi Campus', 'Chiradzulu'),
  ('DMI St. John the Baptist University', 'Main Campus', 'Mangochi'),
  ('University of Livingstonia', 'Laws Campus', 'Rumphi'),
  ('University of Livingstonia', 'Ekwendeni Campus', 'Mzimba'),
  ('Malawi Adventist University', 'Main Campus', 'Mzimba'),
  ('Exploits University', 'Main Campus', 'Lilongwe'),
  ('Blantyre International University', 'Main Campus', 'Blantyre'),
  ('Nkhoma University', 'Main Campus', 'Lilongwe'),
  ('Malawi Assemblies of God University', 'Main Campus', 'Lilongwe'),
  ('Domasi College of Education', 'Main Campus', 'Zomba'),
  ('Nalikule College of Education', 'Main Campus', 'Lilongwe'),
  ('Montfort College of Special Needs Education', 'Main Campus', 'Chiradzulu'),
  ('Malawi College of Accountancy', 'Main Campus', 'Blantyre'),
  ('Other institution', 'Other campus', null)
) as v(college, campus, city)
join public.colleges c on c.name = v.college
on conflict (college_id, name) do nothing;

insert into public.categories (name, slug, sort_order) values
  ('Books and study materials', 'books-study', 1),
  ('Electronics', 'electronics', 2),
  ('Phones and accessories', 'phones', 3),
  ('Clothing and fashion', 'fashion', 4),
  ('Food and drinks', 'food', 5),
  ('Accommodation', 'accommodation', 6),
  ('Furniture and appliances', 'furniture', 7),
  ('Beauty and personal care', 'beauty', 8),
  ('Services', 'services', 9),
  ('Sports and fitness', 'sports', 10),
  ('Stationery', 'stationery', 11)
on conflict (slug) do nothing;

-- Placeholder prices. Set real MWK prices before launch.
insert into public.plans (id, name, price_mwk, duration_days, sort_order) values
  ('weekly', 'Weekly', 1500, 7, 1),
  ('monthly', 'Monthly', 5000, 30, 2)
on conflict (id) do nothing;

insert into public.blocked_terms (term, match_type, category) values
  ('fuck', 'exact', 'profanity'), ('fucker', 'exact', 'profanity'), ('fucking', 'exact', 'profanity'),
  ('shit', 'exact', 'profanity'), ('shitty', 'exact', 'profanity'), ('shithead', 'exact', 'profanity'),
  ('bitch', 'exact', 'profanity'), ('bastard', 'exact', 'profanity'), ('asshole', 'exact', 'profanity'),
  ('ass', 'exact', 'profanity'), ('dick', 'exact', 'profanity'), ('dickhead', 'exact', 'profanity'),
  ('pussy', 'exact', 'sexual'), ('cunt', 'exact', 'profanity'), ('slut', 'exact', 'abuse'),
  ('whore', 'exact', 'abuse'), ('porn', 'exact', 'sexual'), ('nude', 'exact', 'sexual'), ('nudes', 'exact', 'sexual'),
  ('rape', 'exact', 'violence'), ('rapist', 'exact', 'violence'),
  ('nigger', 'exact', 'hate'), ('nigga', 'exact', 'hate'), ('faggot', 'exact', 'hate'),
  ('cocaine', 'exact', 'illegal'), ('heroin', 'exact', 'illegal'), ('chamba', 'exact', 'illegal'), ('meth', 'exact', 'illegal'),
  ('kuma', 'exact', 'chichewa'), ('mbolo', 'exact', 'chichewa'), ('hule', 'exact', 'chichewa'),
  ('malaya', 'exact', 'chichewa'), ('chitosi', 'exact', 'chichewa'),
  ('fuck', 'strict', 'profanity'), ('nigger', 'strict', 'hate'), ('nigga', 'strict', 'hate'), ('faggot', 'strict', 'hate')
on conflict do nothing;
