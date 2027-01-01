import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/models/menu_item.dart';
import 'package:food_orders/shared/models/topping.dart';

void main() {
  MenuItem item(Object? translations, {bool present = true}) =>
      MenuItem.fromJson({
        'id': 'tra-da',
        'name': 'Trà đá',
        'description': '',
        'price': 4000,
        'category': 'drink',
        if (present) 'nameTranslations': translations,
      });
  Topping topping(Object? translations) => Topping.fromJson({
    'id': 'cha',
    'name': 'Thêm chả',
    'price': 10000,
    'nameTranslations': translations,
  });

  test('nameFor: the translation, or the Vietnamese name', () {
    final tea = item({'en': 'Iced tea'});
    expect(tea.nameFor('en'), 'Iced tea');
    expect(tea.nameFor('ja'), 'Trà đá');
    expect(tea.nameFor('vi'), 'Trà đá');
    expect(tea.name, 'Trà đá');
    final extra = topping({'en': 'Extra pork roll'});
    expect(extra.nameFor('en'), 'Extra pork roll');
    expect(extra.nameFor('vi'), 'Thêm chả');
  });

  test(
    'a missing or malformed field means no translations, never an error',
    () {
      expect(item(null, present: false).nameTranslations, isEmpty);
      for (final bad in [null, 'x', 5, true, <Object>[]]) {
        expect(item(bad).nameTranslations, isEmpty, reason: '$bad');
        expect(topping(bad).nameTranslations, isEmpty, reason: '$bad');
      }
    },
  );

  test('bad entries are skipped and the good ones cleaned', () {
    final t = item({
      'en': 'Iced\ntea\u202E',
      'de': 5,
      'fr': null,
      'es': 'x' * 101,
      'ru': ' \u200B ',
      'ja': 'アイスティー',
      'vi': 'Khác',
    });
    expect(t.nameTranslations, {'en': 'Iced tea', 'ja': 'アイスティー'});
  });

  test('items stay equal by id', () {
    expect(item({'en': 'Iced tea'}), item(null));
    expect(topping({'en': 'x'}), topping(null));
  });
}
