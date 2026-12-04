-- Run in the SQL editor after migration 0040. Raises an error naming the first case that fails.
-- The same cases are in test/text_case_test.dart.
do $$
declare
  c record;
begin
  for c in
    select * from (values
      ('samsung galaxy s21 ultra', false, 'Samsung Galaxy S21 Ultra'),
      ('  used   office   chair ', false, 'Used Office Chair'),
      ('BRAND NEW LAPTOP', false, 'Brand New Laptop'),
      ('HP LAPTOP 15 SSD', false, 'HP Laptop 15 SSD'),
      ('BRAND new laptop', false, 'Brand New Laptop'),
      ('iPhone 12 pro max', false, 'iPhone 12 Pro Max'),
      ('macBook air', false, 'macBook Air'),
      ('JBL speaker', false, 'JBL Speaker'),
      ('table and chairs for sale', false, 'Table and Chairs for Sale'),
      ('the history of malawi', false, 'The History of Malawi'),
      ('laptop 8gb ram 256gb ssd', false, 'Laptop 8GB RAM 256GB SSD'),
      ('tv 4k', false, 'TV 4K'),
      ('laptop (new)', false, 'Laptop (New)'),
      ('john banda', true, 'John Banda'),
      ('MARY CHIRWA', true, 'Mary Chirwa'),
      ('  grace   mwale ', true, 'Grace Mwale'),
      ('anne-marie phiri', true, 'Anne-Marie Phiri'),
      ('o''brien', true, 'O''Brien'),
      ('mary''s shop', true, 'Mary''s Shop'),
      ('MTech Systems', true, 'MTech Systems'),
      ('mcdonald', true, 'McDonald'),
      ('JOHN MACDONALD', true, 'John MacDonald'),
      ('mchenga', true, 'Mchenga'),
      ('grace mchiza', true, 'Grace Mchiza')
    ) as t(input, as_name, expected)
  loop
    if public.title_case_text(c.input, c.as_name) is distinct from c.expected then
      raise exception 'title_case_text(%, %) gave %, expected %', c.input, c.as_name,
        public.title_case_text(c.input, c.as_name), c.expected;
    end if;
  end loop;
end $$;
