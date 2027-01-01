import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/static_transfer_note.dart';
import 'package:food_orders/shared/models/order.dart';

OrderItem item(int quantity, String name, {List<String> toppings = const []}) =>
    OrderItem(
      name: name,
      quantity: quantity,
      price: 25000,
      toppings: [for (final t in toppings) OrderTopping(name: t, price: 10000)],
    );

void main() {
  test('the card example: quantity name (toppings), joined by ", "', () {
    expect(
      staticTransferNote([
        item(2, 'Xôi thịt', toppings: ['Thêm chả']),
        item(1, 'Trà đá'),
      ]),
      '2 Xoi thit (Them cha), 1 Tra da',
    );
  });

  test('accents and đ / Đ are removed, upper case kept', () {
    expect(plainText('Đậu phụ rán Ốc Ưng'), 'Dau phu ran Oc Ung');
    expect(plainText('bánh mì đặc biệt'), 'banh mi dac biet');
    // A letter typed with a separate combining accent keeps its base.
    expect(plainText('Trà đá'), 'Tra da');
  });

  test('repeated toppings are counted with a plain x', () {
    expect(
      staticTransferNote([
        item(2, 'Xôi', toppings: ['Thêm chả', 'Thêm trứng', 'Thêm chả']),
      ]),
      '2 Xoi (Them cha x2, Them trung)',
    );
    final long = staticTransferNote([
      item(1, 'Xôi thịt', toppings: List.filled(10, 'Thêm rau (giá, cải, …)')),
      item(1, 'Trà đá'),
    ]);
    expect(long, startsWith('1 Xoi thit (Them rau (gia, cai, ) x10)'));
    expect(long.length, lessThanOrEqualTo(maxTransferNoteLength));
    expect(long, matches(RegExp(r'^[ -~]+$')));
  });

  test('an empty topping list adds no brackets; several are joined', () {
    expect(staticTransferNote([item(1, 'Trà đá')]), '1 Tra da');
    expect(
      staticTransferNote([
        item(1, 'Xôi', toppings: ['Thêm chả', 'Thêm trứng']),
      ]),
      '1 Xoi (Them cha, Them trung)',
    );
  });

  test('a long order is cut at a whole item with "..." within 50', () {
    final note = staticTransferNote([
      item(2, 'Xôi thịt', toppings: ['Thêm chả']),
      item(1, 'Trà đá'),
      item(3, 'Bánh mì trứng'),
      item(1, 'Cà phê sữa đá'),
    ]);
    // 2 Xoi thit (Them cha), 1 Tra da, 3 Banh mi trung is 48 > 47.
    expect(note, '2 Xoi thit (Them cha), 1 Tra da...');
    expect(note.length, lessThanOrEqualTo(maxTransferNoteLength));
  });

  test('exactly 50 characters is not cut', () {
    // "1 Ab" (4) + ", " (2) + "1 " (2) + 42 = 50.
    final note = staticTransferNote([item(1, 'Ab'), item(1, 'x' * 42)]);
    expect(note.length, 50);
    expect(note, isNot(endsWith('...')));
  });

  test(
    'a first item over 50 characters is cut inside it, ending with "..."',
    () {
      final note = staticTransferNote([
        item(1, 'Xôi ' * 20),
        item(1, 'Trà đá'),
      ]);
      expect(note.length, lessThanOrEqualTo(maxTransferNoteLength));
      expect(note, endsWith('...'));
      expect(note, startsWith('1 Xoi Xoi'));
    },
  );

  test('symbols, control characters, line breaks and emoji cannot break the '
      'line', () {
    final note = staticTransferNote([
      item(1, 'Xôi\nthịt\u2028\t🍚'),
      item(2, '\u0000\u001b\u202e'),
      item(1, '!!*'),
    ]);
    expect(note, '1 Xoi thit, 2, 1 !!*');
    expect(note.runes.every((r) => r >= 0x20 && r <= 0x7E), isTrue);
  });

  test('every result is plain printable ASCII and at most 50 characters', () {
    for (final items in [
      [item(1, 'Phở bò tái 🍜')],
      [
        item(99, 'Bún chả Hà Nội', toppings: ['Thêm nem', 'Thêm chả']),
      ],
      [for (var i = 0; i < 10; i++) item(i + 1, 'Món số $i')],
    ]) {
      final note = staticTransferNote(items);
      expect(note.length, lessThanOrEqualTo(maxTransferNoteLength));
      expect(
        note.runes.every((r) => r >= 0x20 && r <= 0x7E),
        isTrue,
        reason: note,
      );
    }
  });
}
