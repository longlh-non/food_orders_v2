import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/state/order_key_storage.dart';
import 'package:food_orders/customer/state/order_key_storage_logic.dart';

String key(int n) => 'k${n.toString().padLeft(2, '0')}'.padRight(43, 'A');

void main() {
  group('parseStoredOrderKeys', () {
    test('round trip keeps the pairs in order', () {
      final pairs = [StoredOrderKey('a', key(1)), StoredOrderKey('b', key(2))];
      final parsed = parseStoredOrderKeys(encodeStoredOrderKeys(pairs))!;
      expect(
        [for (final p in parsed.keys) (p.id, p.key)],
        [('a', key(1)), ('b', key(2))],
      );
      expect(parsed.dirty, isFalse);
    });

    test('not JSON, or not a list, is null (the caller removes it)', () {
      expect(parseStoredOrderKeys('{oops'), isNull);
      expect(parseStoredOrderKeys('{"id":"a"}'), isNull);
      expect(parseStoredOrderKeys('"text"'), isNull);
    });

    test('wrong types and malformed pairs are skipped and marked dirty', () {
      final raw = jsonEncode([
        {'id': 'ok', 'key': key(1)},
        'text',
        42,
        {'id': 1, 'key': key(2)},
        {'id': 'no-key'},
        {'id': 'short', 'key': 'abc'},
        {'id': 'bad-chars', 'key': '${key(3).substring(1)}='},
        {'id': 'long', 'key': '${key(4)}A'},
        {'id': '', 'key': key(5)},
        {'id': 'x' * 65, 'key': key(6)},
      ]);
      final parsed = parseStoredOrderKeys(raw)!;
      expect([for (final p in parsed.keys) p.id], ['ok']);
      expect(parsed.dirty, isTrue);
    });

    test('an id of exactly 64 characters is kept', () {
      final raw = jsonEncode([
        {'id': 'x' * 64, 'key': key(1)},
      ]);
      expect(parseStoredOrderKeys(raw)!.keys, hasLength(1));
    });

    test('a repeated id or key keeps the newest', () {
      final raw = jsonEncode([
        {'id': 'a', 'key': key(1)},
        {'id': 'a', 'key': key(2)},
        {'id': 'b', 'key': key(2)},
        {'id': 'c', 'key': key(3)},
        {'id': 'c', 'key': key(4)},
      ]);
      final parsed = parseStoredOrderKeys(raw)!;
      expect(
        [for (final p in parsed.keys) (p.id, p.key)],
        [('a', key(1)), ('b', key(2)), ('c', key(4))],
      );
    });

    test('more than 20 pairs keeps the newest 20', () {
      final raw = encodeStoredOrderKeys([
        for (var i = 0; i < 25; i++) StoredOrderKey('o$i', key(i)),
      ]);
      final parsed = parseStoredOrderKeys(raw)!;
      expect(parsed.keys, hasLength(20));
      expect(parsed.keys.first.id, 'o5');
      expect(parsed.keys.last.id, 'o24');
    });

    test('toString never shows the key', () {
      expect(StoredOrderKey('a', key(1)).toString(), isNot(contains(key(1))));
    });
  });

  test('the VM stub stores nothing', () {
    writeStoredOrderKeys([StoredOrderKey('a', key(1))]);
    expect(readStoredOrderKeys(), isEmpty);
  });
}
