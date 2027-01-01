import 'dart:convert';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/menu_api.dart';
import 'package:food_orders_backend/menu_name_translations_seed.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// Fake credentials, for these tests only.
const _staff = {
  staffIdHeader: 'test-staff',
  staffPasswordHeader: 'staff-password-for-tests-1234',
};

/// `nameTranslations` (schema step 15): the seed, the replies, and entries
/// the owner mistyped by hand.
void main() {
  late Database db;
  late Handler menu;
  setUp(() {
    db = openDatabase(':memory:');
    menu = MenuApi(
      db,
      staffGate: StaffGate(
        id: 'test-staff',
        password: 'staff-password-for-tests-1234',
      ),
    ).handler;
  });
  tearDown(() => db.close());

  Future<Response> send(String method, String path, [Object? body]) async =>
      menu(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: _staff,
          body: body == null ? null : jsonEncode(body),
        ),
      );
  Future<Object?> body(Future<Response> r) async =>
      jsonDecode(await (await r).readAsString());
  Future<Map> translationsOf(String path, String id) async =>
      ((await body(send('GET', path)) as List).cast<Map>().singleWhere(
            (i) => i['id'] == id,
          )['nameTranslations'])
          as Map;
  void put(String name, String locale, String text) => db.execute(
    'INSERT OR REPLACE INTO menu_name_translations VALUES (?, ?, ?)',
    [name, locale, text],
  );

  group('schema step 15', () {
    List<Object> rows(String table) =>
        db.select('SELECT rowid, * FROM $table').map((r) => '$r').toList();

    test('a version 14 database keeps its menu, toppings and orders', () {
      db.execute('DROP TABLE menu_name_translations');
      db.userVersion = 14;
      db.execute(
        "UPDATE menu_items SET name = 'Xôi của tôi', price = 1 "
        "WHERE id = 'xoi-thit'",
      );
      db.execute("DELETE FROM toppings WHERE id = 'cha'");
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, '
        "items_json) VALUES ('o', 'N', 'paid', '2026-12-31T10:00:00', '[]')",
      );
      const tables = ['menu_items', 'toppings', 'orders'];
      final before = [for (final t in tables) rows(t)];

      migrate(db);

      expect(db.userVersion, 15);
      expect([for (final t in tables) rows(t)], before);
      expect(rows('menu_name_translations'), hasLength(32 * 9));
      migrate(db); // a second start adds nothing and fails nothing
      expect(rows('menu_name_translations'), hasLength(32 * 9));
    });

    test('a failure leaves version 14', () {
      db.execute('DROP TABLE menu_name_translations');
      db.userVersion = 14;
      // The second text breaks the table's rule, after one good insert.
      const bad = {
        'Trà đá': {'en': 'Iced tea', 'de': ''},
      };
      expect(
        () => migrate(db, menuNames: bad),
        throwsA(isA<SqliteException>()),
      );
      expect(db.userVersion, 14);
      expect(db.autocommit, isTrue, reason: 'no transaction left open');
      expect(
        db.select(
          "SELECT 1 FROM sqlite_master WHERE name = 'menu_name_translations'",
        ),
        isEmpty,
      );
      migrate(db); // and the next start can try again
      expect(db.userVersion, 15);
    });

    test('every seeded menu name has all 9 languages, and the API keeps '
        'every text', () async {
      const languages = {'en', 'de', 'es', 'fr', 'ru', 'lo', 'ja', 'zh', 'ko'};
      for (final MapEntry(key: name, value: texts)
          in seedMenuNameTranslations.entries) {
        expect(texts.keys.toSet(), languages, reason: name);
        for (final t in texts.values) {
          expect(t, t.trim());
        }
      }
      for (final path in ['/menu', '/toppings']) {
        for (final i in (await body(send('GET', path)) as List).cast<Map>()) {
          expect(
            i['nameTranslations'],
            seedMenuNameTranslations[i['name']],
            reason: '${i['name']}',
          );
          expect((i['nameTranslations'] as Map).keys.toSet(), languages);
        }
      }
    });

    test('the table refuses vi, odd codes, empty and too long texts', () {
      for (final (name, locale, text) in [
        ('Trà đá', 'vi', 'x'),
        ('Trà đá', 'EN', 'x'),
        ('Trà đá', 'eng', 'x'),
        ('', 'en', 'x'),
        ('Trà đá', 'en', ''),
        ('Trà đá', 'en', 'x' * 101),
      ]) {
        expect(
          () => put(name, locale, text),
          throwsA(isA<SqliteException>()),
          reason: '$name $locale',
        );
      }
    });
  });

  test(
    'a renamed item has none until they are added, with no restart',
    () async {
      expect((await translationsOf('/menu', 'tra-da'))['en'], 'Iced tea');
      expect(
        (await translationsOf('/toppings', 'cha'))['en'],
        'Extra pork roll',
      );
      db.execute(
        "UPDATE menu_items SET name = 'Trà đá to' WHERE id = 'tra-da'",
      );
      expect(await translationsOf('/menu', 'tra-da'), isEmpty);
      put('Trà đá to', 'en', 'Large iced tea');
      expect(await translationsOf('/menu', 'tra-da'), {'en': 'Large iced tea'});
    },
  );

  test('a new item has none, then the one that is added', () async {
    await send('POST', '/menu', {
      'name': 'Trà sen',
      'price': 15000,
      'category': 'drink',
    });
    expect(await translationsOf('/menu', 'tra-sen'), isEmpty);
    put('Trà sen', 'en', 'é' * 100); // exactly the limit
    expect(await translationsOf('/menu', 'tra-sen'), {'en': 'é' * 100});
  });

  test('a bad entry is skipped; the others and the menu still load', () async {
    put('Trà đá', 'en', '   ');
    put('Trà đá', 'de', 'Eis\ntee');
    put('Trà đá', 'fr', '😀' * 60); // 60 characters, 120 UTF-16 units
    final t = await translationsOf('/menu', 'tra-da');
    expect(t.keys.toSet(), {'es', 'ru', 'lo', 'ja', 'zh', 'ko'});
    expect(await body(send('GET', '/menu')), hasLength(seedMenu.length));
  });

  test('PATCH and POST replies carry them; sending them is 400', () async {
    final patched = await body(send('PATCH', '/menu/tra-da', {'price': 5000}));
    expect(
      (patched! as Map)['nameTranslations'],
      seedMenuNameTranslations['Trà đá'],
    );
    final refused = await send('PATCH', '/menu/tra-da', {
      'price': 5000,
      'nameTranslations': {'en': 'x'},
    });
    expect(refused.statusCode, 400);

    // A new item whose name is already in the table gets its translations.
    put('Trà sen', 'en', 'Lotus tea');
    final added = await body(
      send('POST', '/menu', {
        'name': 'Trà sen',
        'price': 15000,
        'category': 'drink',
      }),
    );
    expect((added! as Map)['nameTranslations'], {'en': 'Lotus tea'});
  });

  test(
    'an order keeps the Vietnamese name, whatever the client sends',
    () async {
      final orders = OrdersApi(db);
      addTearDown(orders.close);
      final reply = await orders.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/orders'),
          body: jsonEncode({
            'id': 'o1',
            'customerName': 'An',
            'items': [
              {'id': 'tra-da', 'name': 'Iced tea', 'quantity': 1, 'price': 1},
            ],
            'status': 'awaiting_payment',
            'placedAt': '2027-01-01T10:00:00.000',
          }),
        ),
      );
      expect(reply.statusCode, 200);
      final order = jsonDecode(await reply.readAsString()) as Map;
      expect(((order['items'] as List).single as Map)['name'], 'Trà đá');
      expect(
        db.select('SELECT items_json FROM orders').single['items_json'],
        isNot(contains('Iced tea')),
      );
    },
  );
}
