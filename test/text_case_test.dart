import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/utils/text_case.dart';

void main() {
  group('titleCase', () {
    test('lower case becomes Title Case', () {
      expect(titleCase('samsung galaxy s21 ultra'), 'Samsung Galaxy S21 Ultra');
      expect(titleCase('  used   office   chair '), 'Used Office Chair');
    });

    test('shouting is calmed down but acronyms stay', () {
      expect(titleCase('BRAND NEW LAPTOP'), 'Brand New Laptop');
      expect(titleCase('HP LAPTOP 15 SSD'), 'HP Laptop 15 SSD');
      expect(titleCase('BRAND new laptop'), 'Brand New Laptop');
    });

    test('brand spellings typed on purpose are kept', () {
      expect(titleCase('iPhone 12 pro max'), 'iPhone 12 Pro Max');
      expect(titleCase('macBook air'), 'macBook Air');
      expect(titleCase('JBL speaker'), 'JBL Speaker');
    });

    test('small words stay lower case except at the start', () {
      expect(titleCase('table and chairs for sale'), 'Table and Chairs for Sale');
      expect(titleCase('the history of malawi'), 'The History of Malawi');
    });

    test('units after numbers', () {
      expect(titleCase('laptop 8gb ram 256gb ssd'), 'Laptop 8GB RAM 256GB SSD');
      expect(titleCase('tv 4k'), 'TV 4K');
    });

    test('punctuation', () {
      expect(titleCase('laptop (new)'), 'Laptop (New)');
    });

    test('empty and spaces', () {
      expect(titleCase('   '), '');
    });
  });

  group('properName', () {
    test('each word gets a capital', () {
      expect(properName('john banda'), 'John Banda');
      expect(properName('MARY CHIRWA'), 'Mary Chirwa');
      expect(properName('  grace   mwale '), 'Grace Mwale');
    });

    test('hyphens, apostrophes and deliberate casing', () {
      expect(properName('anne-marie phiri'), 'Anne-Marie Phiri');
      expect(properName("o'brien"), "O'Brien");
      expect(properName("mary's shop"), "Mary's Shop");
      expect(properName('MTech Systems'), 'MTech Systems');
      expect(properName('mcDonald'), 'mcDonald');
      expect(properName('mcdonald'), 'McDonald');
      expect(properName('JOHN MACDONALD'), 'John MacDonald');
      expect(properName('mchenga'), 'Mchenga');
      expect(properName('grace mchiza'), 'Grace Mchiza');
    });
  });
}
