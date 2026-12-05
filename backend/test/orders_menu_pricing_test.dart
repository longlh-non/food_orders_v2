// MENU-DB3: POST /orders prices and names every line and topping from the
// menu (decisions PS-1 to PS-3). The seeded menu is used: `xoi-thit` (food,
// 25,000, takes toppings), `tra-da` (drink, 4,000), `trung-ngai-cuu` (snack,
// 10,000) and the toppings `cha` (10,000) and `trung-trang` (8,000).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/menu_api.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'staff_feed_helper.dart';

const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _staff = {'x-staff-id': _staffId, 'x-staff-password': _staffPassword};
const _qr = 'qr-shop.png';

// Obviously fake bank details (only the old flow needs them).
const _env = <String, String?>{
  'BANK_BIN': '000000',
  'BANK_ACCOUNT': '1234567890',
  'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
  'BANK_NAME': 'Ngan hang Thu',
  'STATIC_QR_IMAGE': _qr,
};

/// An id that is on no menu; no 409 text may contain it.
const _evil = 'zzq-not-on-menu';

Map<String, dynamic> _order(
  String id,
  List<Map<String, Object?>> items, {
  String method = 'cash',
}) => {
  'id': id,
  'customerName': 'Alice',
  'items': items,
  'status': method == 'cash' ? 'preparing' : 'awaiting_payment',
  'placedAt': '2026-12-04T12:00:00.000',
  'paymentMethod': method,
};

Map<String, Object?> _line(
  String id, {
  String name = 'Client name',
  int quantity = 1,
  num price = 1,
  List<Map<String, Object?>>? toppings,
}) => {
  'id': id,
  'name': name,
  'quantity': quantity,
  'price': price,
  'toppings': ?toppings,
};

Map<String, Object?> _topping(String id, {num price = 1}) => {
  'id': id,
  'name': 'Client topping',
  'price': price,
};

void main() {
  late Database db;
  late OrdersApi api;
  late Directory images;
  // The order feed needs a staff session (staff-orders-feed-backend).
  late FeedSession feed;

  void open({bool suspended = bankTransferSuspendedForNewOrders}) {
    db = openDatabase(':memory:');
    feed = feedSession(db, id: _staffId, password: _staffPassword);
    api = OrdersApi(
      db,
      shopSettings: ShopSettings(_env),
      now: () => DateTime.utc(2026, 12, 4, 8, 0),
      staffGate: feed.gate,
      imagesDir: images,
      bankTransferSuspended: suspended,
    );
  }

  setUp(() {
    images = Directory.systemTemp.createTempSync('menu_db3_');
    File('${images.path}/$_qr').writeAsBytesSync([1, 2, 3]);
    open();
  });

  tearDown(() async {
    await api.close();
    db.close();
    images.deleteSync(recursive: true);
  });

  Future<Response> send(String method, String path, {Object? body}) =>
      Future.sync(
        () => api.handler(
          Request(
            method,
            Uri.parse('http://localhost$path'),
            headers: feed.withFeedSession(method, path, _staff),
            body: body == null ? null : jsonEncode(body),
          ),
        ),
      );

  Future<Response> post(Map<String, dynamic> order) =>
      send('POST', '/orders', body: order);

  int storedCount() =>
      db.select('SELECT COUNT(*) AS n FROM orders').first['n'] as int;

  List<Object?> storedItems(String id) => jsonDecode(
    db.select('SELECT items_json FROM orders WHERE id = ?', [
          id,
        ]).single['items_json']
        as String,
  ) as List<Object?>;

  group('names and prices come from the menu', () {
    test('client price 1 is stored and returned at the menu price', () async {
      final r = await post(
        _order('o1', [
          _line(
            'xoi-thit',
            name: 'Renamed by client',
            quantity: 2,
            toppings: [_topping('cha'), _topping('trung-trang')],
          ),
          _line('tra-da', name: 'Free tea', quantity: 3, price: 0),
        ]),
      );

      expect(r.statusCode, 200);
      final text = await r.readAsString();
      final expected = [
        {
          'id': 'xoi-thit',
          'name': 'Xôi thịt',
          'quantity': 2,
          'price': 25000,
          'toppings': [
            {'id': 'cha', 'name': 'Thêm chả', 'price': 10000},
            {'id': 'trung-trang', 'name': 'Thêm trứng tráng', 'price': 8000},
          ],
        },
        {'id': 'tra-da', 'name': 'Trà đá', 'quantity': 3, 'price': 4000},
      ];
      expect((jsonDecode(text) as Map)['items'], expected);
      expect(storedItems('o1'), expected);
      final listed = jsonDecode(
        await (await send('GET', '/orders')).readAsString(),
      );
      expect((listed as List).single['items'], expected);
      // Whole prices stay whole numbers in the JSON (the menu column is REAL).
      expect(text, contains('"price":25000,'));
      expect(text, isNot(contains('25000.0')));
      expect(text, isNot(contains('Renamed by client')));
      expect(text, isNot(contains('Client topping')));
    });

    test('quantity, line order and topping order stay as sent', () async {
      final r = await post(
        _order('o2', [
          _line('tra-da', quantity: 5),
          _line(
            'xoi-thit',
            quantity: 7,
            toppings: [_topping('trung-trang'), _topping('cha')],
          ),
        ]),
      );

      expect(r.statusCode, 200);
      final items = storedItems('o2').cast<Map<String, dynamic>>();
      expect(items.map((i) => i['id']), ['tra-da', 'xoi-thit']);
      expect(items.map((i) => i['quantity']), [5, 7]);
      expect((items[1]['toppings'] as List).map((t) => t['id']), [
        'trung-trang',
        'cha',
      ]);
    });

    test('no toppings key stays absent; an empty list stays empty', () async {
      expect((await post(_order('a', [_line('tra-da')]))).statusCode, 200);
      expect(
        (await post(_order('b', [_line('tra-da', toppings: [])]))).statusCode,
        200,
      );
      expect((storedItems('a').single as Map).containsKey('toppings'), false);
      expect((storedItems('b').single as Map)['toppings'], isEmpty);
    });

    test('the same topping twice is accepted and priced twice', () async {
      final r = await post(
        _order('twice', [
          _line('xoi-thit', toppings: [_topping('cha'), _topping('cha')]),
        ]),
      );

      expect(r.statusCode, 200);
      final toppings = (storedItems('twice').single as Map)['toppings'] as List;
      expect(toppings.map((t) => t['price']), [10000, 10000]);
    });

    test('a fractional menu price is stored as it is', () async {
      db.execute("UPDATE menu_items SET price = 4000.5 WHERE id = 'tra-da'");

      expect((await post(_order('f', [_line('tra-da')]))).statusCode, 200);
      expect((storedItems('f').single as Map)['price'], 4000.5);
    });

    test(
      'a later menu price change (PATCH /menu) leaves the stored order alone',
      () async {
        final menu = MenuApi(
          db,
          staffGate: StaffGate(id: _staffId, password: _staffPassword),
        );
        expect((await post(_order('p', [_line('xoi-thit')]))).statusCode, 200);

        final patched = await Future.sync(
          () => menu.handler(
            Request(
              'PATCH',
              Uri.parse('http://localhost/menu/xoi-thit'),
              headers: _staff,
              body: jsonEncode({'price': 99000}),
            ),
          ),
        );

        expect(patched.statusCode, 200);
        expect((storedItems('p').single as Map)['price'], 25000);
        final listed = jsonDecode(
          await (await send('GET', '/orders')).readAsString(),
        ) as List;
        expect((listed.single['items'] as List).single['price'], 25000);
        // A new order takes the new price.
        expect((await post(_order('q', [_line('xoi-thit')]))).statusCode, 200);
        expect((storedItems('q').single as Map)['price'], 99000);
      },
    );
  });

  group('ids are required (400)', () {
    test('a line without id -> 400, nothing stored', () async {
      final r = await post(
        _order('m1', [
          {'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
        ]),
      );

      expect(r.statusCode, 400);
      expect(await r.readAsString(), 'each item must have an id');
      expect(storedCount(), 0);
    });

    test('a topping without id -> 400, nothing stored', () async {
      final r = await post(
        _order('m2', [
          _line(
            'xoi-thit',
            toppings: [
              {'name': 'Thêm chả', 'price': 10000},
            ],
          ),
        ]),
      );

      expect(r.statusCode, 400);
      expect(await r.readAsString(), 'each topping must have an id');
      expect(storedCount(), 0);
    });
  });

  group('menu mismatches (409, fixed texts, nothing echoed)', () {
    void soldOut(String id) =>
        db.execute('UPDATE menu_items SET available = 0 WHERE id = ?', [id]);

    for (final (label, setup, items, text)
        in <
          (String, void Function(Database)?, List<Map<String, Object?>>, String)
        >[
          (
            'an unknown item id',
            null,
            [_line('tra-da'), _line(_evil)],
            'Unknown menu item',
          ),
          (
            'a sold-out item',
            (db) => db.execute(
              "UPDATE menu_items SET available = 0 WHERE id = 'tra-da'",
            ),
            [_line('xoi-thit'), _line('tra-da')],
            'Menu item is sold out',
          ),
          (
            'an unknown topping id',
            null,
            [
              _line('xoi-thit', toppings: [_topping('cha'), _topping(_evil)]),
            ],
            'Unknown topping',
          ),
          (
            'a topping on a drink',
            null,
            [
              _line('tra-da', toppings: [_topping('cha')]),
            ],
            'This item takes no toppings',
          ),
          (
            'a topping on a snack',
            null,
            [
              _line('trung-ngai-cuu', toppings: [_topping('cha')]),
            ],
            'This item takes no toppings',
          ),
          (
            'a topping on a food with allowToppings false',
            (db) => db.execute(
              "UPDATE menu_items SET allow_toppings = 0 WHERE id = 'xoi-thit'",
            ),
            [
              _line('xoi-thit', toppings: [_topping('cha')]),
            ],
            'This item takes no toppings',
          ),
          (
            'a snack whose allow_toppings column is 1 (only foods take them)',
            (db) => db.execute(
              "UPDATE menu_items SET allow_toppings = 1 "
              "WHERE id = 'trung-ngai-cuu'",
            ),
            [
              _line('trung-ngai-cuu', toppings: [_topping('cha')]),
            ],
            'This item takes no toppings',
          ),
        ]) {
      test('$label -> 409 "$text", nothing stored', () async {
        setup?.call(db);
        final r = await post(_order('c1', items));

        expect(r.statusCode, 409);
        final body = await r.readAsString();
        expect(body, text);
        expect(body, isNot(contains(_evil)));
        expect(body, isNot(contains('Client')));
        expect(storedCount(), 0);
        expect(
          db.select('SELECT COUNT(*) AS n FROM order_status_log').first['n'],
          0,
        );
      });
    }

    test('the texts are the contract constants', () {
      expect(menuConflictUnknownItem, 'Unknown menu item');
      expect(menuConflictSoldOut, 'Menu item is sold out');
      expect(menuConflictUnknownTopping, 'Unknown topping');
      expect(menuConflictNoToppings, 'This item takes no toppings');
    });

    test('an item that takes no toppings may send an empty list', () async {
      final r = await post(_order('e', [_line('tra-da', toppings: [])]));
      expect(r.statusCode, 200);
    });

    test('an item sold out and back on sale can be ordered again', () async {
      soldOut('tra-da');
      expect((await post(_order('s1', [_line('tra-da')]))).statusCode, 409);
      db.execute("UPDATE menu_items SET available = 1 WHERE id = 'tra-da'");
      expect((await post(_order('s1', [_line('tra-da')]))).statusCode, 200);
    });
  });

  group('the transfer total above 0 uses menu prices', () {
    test(
      'client total above 0, menu total 0 -> 400 (static), nothing stored',
      () async {
        db.execute("UPDATE menu_items SET price = 0 WHERE id = 'tra-da'");

        final r = await post(
          _order('z', [
            _line('tra-da', price: 50000),
          ], method: paymentBankTransferStatic),
        );

        expect(r.statusCode, 400);
        expect(await r.readAsString(), isNot(contains('50000')));
        expect(storedCount(), 0);
      },
    );

    test('client total 0, menu total above 0 -> 200 (static)', () async {
      final r = await post(
        _order('y', [
          _line('xoi-thit', price: 0, toppings: [_topping('cha', price: 0)]),
        ], method: paymentBankTransferStatic),
      );

      expect(r.statusCode, 200);
      final item = (storedItems('y').single as Map);
      expect(item['price'], 25000);
      expect((item['toppings'] as List).single['price'], 10000);
    });

    test('client total above 0, menu total 0 -> 400 (old transfer)', () async {
      await api.close();
      db.close();
      open(suspended: false);
      db.execute("UPDATE menu_items SET price = 0 WHERE id = 'tra-da'");

      final r = await post(
        _order('z2', [_line('tra-da', price: 50000)], method: 'bank_transfer'),
      );

      expect(r.statusCode, 400);
      expect(storedCount(), 0);
    });

    test('a cash order with a menu total of 0 is still accepted', () async {
      db.execute("UPDATE menu_items SET price = 0 WHERE id = 'tra-da'");

      final r = await post(_order('c0', [_line('tra-da', price: 4000)]));

      expect(r.statusCode, 200);
      expect((storedItems('c0').single as Map)['price'], 0);
    });
  });

  test('the payment-qr amount of a new order is the menu total', () async {
    await api.close();
    db.close();
    open(suspended: false);

    // Menu: 2 x (25000 + 10000) + 4000 = 74000; the client claims 3.
    final r = await post(
      _order('1763550482913', [
        _line('xoi-thit', quantity: 2, toppings: [_topping('cha')]),
        _line('tra-da'),
      ], method: 'bank_transfer'),
    );
    expect(r.statusCode, 200);
    // payment-qr needs the order's key (order-key-backend).
    final key =
        (jsonDecode(await r.readAsString()) as Map)['customerKey'] as String;

    final qr = await api.handler(
      Request(
        'GET',
        Uri.parse('http://localhost/orders/1763550482913/payment-qr'),
        headers: {'x-order-key': key},
      ),
    );
    expect(qr.statusCode, 200);
    expect((jsonDecode(await qr.readAsString()) as Map)['amount'], 74000);
  });

  group('check order', () {
    test('badly shaped and sold out -> 400 (shape first)', () async {
      db.execute("UPDATE menu_items SET available = 0 WHERE id = 'tra-da'");

      final r = await post(_order('b1', [_line('tra-da', quantity: 0)]));

      expect(r.statusCode, 400);
      expect(storedCount(), 0);
    });

    test('unknown item and a bad method/status pair -> 400', () async {
      final r = await post({
        ..._order('b2', [_line(_evil)]),
        'status': 'awaiting_payment',
      });

      expect(r.statusCode, 400);
    });

    test('sold-out bank_transfer -> 409, not 503 (suspended)', () async {
      db.execute("UPDATE menu_items SET available = 0 WHERE id = 'tra-da'");

      final r = await post(
        _order('b3', [_line('tra-da')], method: 'bank_transfer'),
      );

      expect(r.statusCode, 409);
      expect(await r.readAsString(), 'Menu item is sold out');
    });

    test('a 0-total bank_transfer -> 400, not 503 (suspended)', () async {
      db.execute("UPDATE menu_items SET price = 0 WHERE id = 'tra-da'");

      final r = await post(
        _order('b4', [_line('tra-da', price: 4000)], method: 'bank_transfer'),
      );

      expect(r.statusCode, 400);
    });

    test('unknown item, static QR not set up -> 409, not 503', () async {
      File('${images.path}/$_qr').deleteSync();

      final r = await post(
        _order('b5', [_line(_evil)], method: paymentBankTransferStatic),
      );

      expect(r.statusCode, 409);
      expect(await r.readAsString(), 'Unknown menu item');
    });

    test('unknown item with a duplicate order id -> 409 menu text', () async {
      expect((await post(_order('dup', [_line('tra-da')]))).statusCode, 200);

      final r = await post(_order('dup', [_line(_evil)]));

      expect(r.statusCode, 409);
      expect(await r.readAsString(), 'Unknown menu item');
    });

    test('storage full is answered after the menu checks', () async {
      final small = OrdersApi(db, maxStoredOrders: 0);
      addTearDown(small.close);
      Future<Response> postTo(Map<String, dynamic> order) => Future.sync(
        () => small.handler(
          Request(
            'POST',
            Uri.parse('http://localhost/orders'),
            body: jsonEncode(order),
          ),
        ),
      );

      expect((await postTo(_order('u', [_line(_evil)]))).statusCode, 409);
      expect((await postTo(_order('u', [_line('tra-da')]))).statusCode, 503);
    });
  });

  group('review follow-ups', () {
    test('the stream event carries the menu-priced order', () async {
      final server = await io.serve(
        api.handler,
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => server.close(force: true));
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final request = await client.getUrl(
        Uri.parse('http://localhost:${server.port}/orders/stream'),
      );
      request.headers.set(staffSessionHeader, feed.token);
      final response = await request.close();
      final frames = StreamController<String>();
      response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(frames.add, onDone: frames.close);
      final iterator = StreamIterator(frames.stream);
      expect(await iterator.moveNext(), isTrue);
      expect(iterator.current, ': connected');

      final r = await post(
        _order('sse1', [
          _line(
            'xoi-thit',
            name: 'Hacked',
            price: 1,
            toppings: [_topping('cha', price: 1)],
          ),
        ]),
      );
      expect(r.statusCode, 200);
      var data = '';
      while (await iterator.moveNext()) {
        if (iterator.current.startsWith('data: ')) {
          data = iterator.current.substring(6);
          break;
        }
      }
      final event = jsonDecode(data) as Map;
      final line = (event['items'] as List).single as Map;
      expect(line['price'], 25000);
      expect(line['name'], 'Xôi thịt');
      expect(((line['toppings'] as List).single as Map)['price'], 10000);
      await iterator.cancel();
    });

    test('a hostile item id is only looked up, never run as SQL', () async {
      const hostile = "x'); DROP TABLE menu_items;--";
      final menuBefore =
          db.select('SELECT COUNT(*) AS n FROM menu_items').first['n'] as int;
      final r = await post(_order('h1', [_line(hostile)]));
      expect(r.statusCode, 409);
      final body = await r.readAsString();
      expect(body, contains(menuConflictUnknownItem));
      expect(body, isNot(contains('DROP')));
      expect(
        db.select('SELECT COUNT(*) AS n FROM menu_items').first['n'],
        menuBefore,
      );
      expect(storedCount(), 0);
    });
  });
}
