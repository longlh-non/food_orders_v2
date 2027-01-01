import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/order_keys.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'customer_keys_helper.dart';
import 'staff_feed_helper.dart';

/// `orders-split-backend-payment-time`: `paymentFinishedAt` (schema step 14)
/// is set, kept and cleared by the rules in CLAUDE.md ("Order rules"), and a
/// cash order starts (and a switched one ends) in `awaiting_payment`.

const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _staff = {'x-staff-id': _staffId, 'x-staff-password': _staffPassword};
const _qr = 'qr-thanh-toan.png';

Map<String, dynamic> _order(String id, [String method = 'cash']) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 2, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-12-30T12:00:00.000',
  'paymentMethod': method,
};

const _cash = 'cash';
const _static = 'bank_transfer_static';
const _old = 'bank_transfer';

void main() {
  final start = DateTime.utc(2026, 12, 30, 5);
  const startText = '2026-12-30T05:00:00.000Z';
  late Database db;
  late OrdersApi api;
  late FeedSession feed;
  late CustomerKeys customerKeys;
  late Directory images;
  late DateTime clock;

  setUp(() {
    clock = start;
    customerKeys = CustomerKeys();
    images = Directory.systemTemp.createTempSync('payment_finished_test');
    File('${images.path}/$_qr').writeAsBytesSync([1, 2, 3]);
    db = openDatabase(':memory:');
    feed = feedSession(db, id: _staffId, password: _staffPassword);
    api = OrdersApi(
      db,
      now: () => clock,
      staffGate: feed.gate,
      // The old transfer flow still has to work for stored orders.
      bankTransferSuspended: false,
      shopSettings: ShopSettings({
        'STATIC_QR_IMAGE': _qr,
        'BANK_BIN': '000000',
        'BANK_ACCOUNT': '1234567890',
        'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
        'BANK_NAME': 'Ngan hang Thu',
      }),
      imagesDir: images,
    );
  });
  tearDown(() async {
    await api.close();
    db.close();
    images.deleteSync(recursive: true);
  });

  Future<Response> send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) async => customerKeys.capture(
    method,
    path,
    await api.handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: feed.withFeedSession(
          method,
          path,
          customerKeys.headersFor(path, headers),
        ),
        body: body == null ? null : jsonEncode(body),
      ),
    ),
  );

  Future<Map> ok(Future<Response> call) async {
    final r = await call;
    expect(r.statusCode, 200);
    final order = jsonDecode(await r.readAsString()) as Map;
    // Always present, also when null.
    expect(order.containsKey('paymentFinishedAt'), isTrue);
    return order;
  }

  Future<Map> place(String id, [String method = _cash]) =>
      ok(send('POST', '/orders', body: _order(id, method)));
  Future<Response> patchRaw(String id, String status) =>
      send('PATCH', '/orders/$id', body: {'status': status}, headers: _staff);
  Future<Map> patch(String id, String status) => ok(patchRaw(id, status));
  Future<Map> confirm(String id) =>
      ok(send('POST', '/orders/$id/confirm-payment', headers: _staff));
  Future<Response> customerSwitch(String id) =>
      send('POST', '/orders/$id/switch-to-cash');
  Future<Response> staffSwitch(String id) =>
      send('POST', '/orders/$id/staff-switch-to-cash', headers: _staff);
  Object? storedValue(String id) => db.select(
    'SELECT payment_finished_at FROM orders WHERE id = ?',
    [id],
  ).single['payment_finished_at'];
  void later() => clock = clock.add(const Duration(minutes: 1));

  group('schema step 14', () {
    test('a version 13 database migrates; old orders read back null and '
        'keep their status', () async {
      db.execute('DROP TABLE menu_name_translations'); // step 15 again
      db.execute('ALTER TABLE orders DROP COLUMN payment_finished_at');
      db.userVersion = 13;
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, '
        "items_json, payment_method) VALUES ('o1', 'N', 'preparing', "
        "'2026-12-01T10:00:00', '[]', 'cash'), ('o2', 'N', 'paid', "
        "'2026-12-01T10:00:00', '[]', 'bank_transfer_static')",
      );
      // A logged change is not used as a backfill.
      db.execute(
        'INSERT INTO order_status_log (at, order_id, from_status, to_status, '
        "via, actor_kind) VALUES ('2026-12-01T03:00:00.000Z', 'o2', "
        "'awaiting_payment', 'paid', 'confirm-payment', 'staff-password')",
      );
      final before = db.select('SELECT rowid, * FROM orders').toList();

      migrate(db);

      expect(db.userVersion, 15);
      final after = db.select('SELECT rowid, * FROM orders').toList();
      expect([
        for (final r in after) Map.of(r)..remove('payment_finished_at'),
      ], before);
      final list = jsonDecode(
        await (await send('GET', '/orders')).readAsString(),
      ) as List;
      expect(list.map((o) => (o as Map)['paymentFinishedAt']), [null, null]);
      expect(
        list.every((o) => (o as Map).containsKey('paymentFinishedAt')),
        isTrue,
      );

      migrate(db);
      expect(db.select('SELECT rowid, * FROM orders').toList(), after);

      // Already past awaiting_payment: moving on doesn't invent a time, but
      // a trip back through awaiting_payment sets one.
      expect((await patch('o1', 'finished'))['paymentFinishedAt'], isNull);
      await patch('o1', 'awaiting_payment');
      expect((await patch('o1', 'finished'))['paymentFinishedAt'], startText);
    });

    test('a failure leaves version 13', () {
      db.userVersion = 13; // the column exists, so ADD COLUMN fails
      expect(() => migrate(db), throwsA(isA<SqliteException>()));
      expect(db.userVersion, 13);
    });
  });

  group('POST /orders', () {
    for (final method in [_cash, _static, _old]) {
      test('$method starts awaiting_payment with null', () async {
        final o = await place('x', method);
        expect(o['status'], 'awaiting_payment');
        expect(o['paymentMethod'], method);
        expect(o['paymentFinishedAt'], isNull);
        expect(storedValue('x'), isNull);
      });
    }

    test('cash with preparing is 400, with or without a method', () async {
      final noMethod = {..._order('x'), 'status': 'preparing'}
        ..remove('paymentMethod');
      for (final body in [
        {..._order('x'), 'status': 'preparing'},
        noMethod,
      ]) {
        final r = await send('POST', '/orders', body: body);
        expect(r.statusCode, 400);
        expect(
          await r.readAsString(),
          'a cash order must have status awaiting_payment',
        );
      }
      expect(db.select('SELECT id FROM orders'), isEmpty);
    });

    test('a body with paymentFinishedAt is 400', () async {
      for (final value in [startText, null]) {
        final r = await send(
          'POST',
          '/orders',
          body: {..._order('x'), 'paymentFinishedAt': value},
        );
        expect(r.statusCode, 400);
      }
      expect(db.select('SELECT id FROM orders'), isEmpty);
    });
  });

  group('set on the first move out of awaiting_payment', () {
    for (final (method, target) in [
      (_cash, 'preparing'),
      (_cash, 'paid'),
      (_cash, 'finished'),
      (_static, 'preparing'),
      (_static, 'paid'),
      (_static, 'finished'),
      (_old, 'preparing'),
      (_old, 'paid'),
      (_old, 'finished'),
    ]) {
      test('PATCH $method -> $target; later moves keep the value', () async {
        await place('x', method);
        later();
        final o = await patch('x', target);
        expect(o['paymentFinishedAt'], '2026-12-30T05:01:00.000Z');
        for (final next in ['preparing', 'paid', 'finished', 'preparing']) {
          later();
          expect(
            (await patch('x', next))['paymentFinishedAt'],
            '2026-12-30T05:01:00.000Z',
            reason: next,
          );
        }
      });
    }

    for (final (method, status) in [(_static, 'paid'), (_old, 'preparing')]) {
      test('confirm-payment on $method -> $status', () async {
        await place('x', method);
        later();
        final o = await confirm('x');
        expect(o['status'], status);
        expect(o['paymentFinishedAt'], '2026-12-30T05:01:00.000Z');
      });
    }

    test('the server clock in UTC, cut to whole milliseconds', () async {
      await place('x');
      clock = DateTime.utc(2026, 12, 30, 5, 0, 0, 12, 345).toLocal();
      expect(
        (await patch('x', 'preparing'))['paymentFinishedAt'],
        '2026-12-30T05:00:00.012Z',
      );
    });

    test('cash paid -> awaiting_payment clears it', () async {
      await place('x');
      expect((await patch('x', 'paid'))['paymentFinishedAt'], startText);
      expect(
        (await patch('x', 'awaiting_payment'))['paymentFinishedAt'],
        isNull,
      );
      expect(storedValue('x'), isNull);
    });
  });

  group('cleared, kept or left null', () {
    for (final method in [_cash, _static]) {
      test('$method: back to awaiting_payment clears it; the next move sets '
          'a new time', () async {
        await place('x', method);
        await patch('x', 'preparing');
        later();
        final back = await patch('x', 'awaiting_payment');
        expect(back['paymentFinishedAt'], isNull);
        expect(storedValue('x'), isNull);
        later();
        expect(
          (await patch('x', 'finished'))['paymentFinishedAt'],
          '2026-12-30T05:02:00.000Z',
        );
      });
    }

    test('a staff cancel of an unpaid order leaves it null', () async {
      for (final method in [_cash, _static, _old]) {
        await place(method, method);
        expect((await patch(method, 'cancelled'))['paymentFinishedAt'], isNull);
      }
    });

    test('a cancel of a paid order keeps it', () async {
      await place('x', _static);
      await confirm('x');
      later();
      final o = await patch('x', 'cancelled');
      expect(o['status'], 'cancelled');
      expect(o['paymentFinishedAt'], startText);
    });

    test('a no-op PATCH changes nothing', () async {
      await place('unpaid');
      await place('done');
      await patch('done', 'preparing');
      final before = db.select('SELECT * FROM orders').toList();
      later();
      await patch('unpaid', 'awaiting_payment');
      await patch('done', 'preparing');
      expect(db.select('SELECT * FROM orders').toList(), before);
    });

    test('the expiry cancel leaves it null, and so does a renewal; the '
        'confirmation after it sets it', () async {
      await place('x', _old);
      clock = start.add(paymentWindow);
      expect(api.expireOverdue(), 1);
      expect(storedValue('x'), isNull);
      final renewed = await ok(send('POST', '/orders/x/renew-payment'));
      expect(renewed['paymentFinishedAt'], isNull);
      expect(
        (await confirm('x'))['paymentFinishedAt'],
        '2026-12-30T05:05:00.000Z',
      );
    });

    test('the sweep never touches a cash order', () async {
      await place('x');
      final before = db.select('SELECT * FROM orders').toList();
      clock = start.add(const Duration(days: 30));
      expect(api.expireOverdue(), 0);
      expect(db.select('SELECT * FROM orders').toList(), before);
    });

    test(
      'a failed log insert changes neither the status nor the time',
      () async {
        await place('x');
        await place('s', _static);
        final before = db.select('SELECT * FROM orders').toList();
        db.execute('DROP TABLE order_status_log');
        expect((await patchRaw('x', 'preparing')).statusCode, 500);
        expect(
          (await send(
            'POST',
            '/orders/s/confirm-payment',
            headers: _staff,
          )).statusCode,
          500,
        );
        expect(db.select('SELECT * FROM orders').toList(), before);
      },
    );
  });

  group('both switch-to-cash routes', () {
    for (final (label, switcher) in [
      ('customer', customerSwitch),
      ('staff', staffSwitch),
    ]) {
      for (final method in [_static, _old]) {
        test('$label, live $method: cash, awaiting_payment, both times null; '
            'the later PATCH sets the time', () async {
          await place('x', method);
          final o = await ok(switcher('x'));
          expect(o['paymentMethod'], 'cash');
          expect(o['status'], 'awaiting_payment');
          expect(o['paymentDueAt'], isNull);
          expect(o['paymentFinishedAt'], isNull);
          later();
          expect(
            (await patch('x', 'preparing'))['paymentFinishedAt'],
            '2026-12-30T05:01:00.000Z',
          );
        });
      }

      test('$label, expired: the same, logged cancelled -> '
          'awaiting_payment; it never expires again', () async {
        await place('x', _old);
        clock = start.add(paymentWindow);
        expect(api.expireOverdue(), 1);
        final o = await ok(switcher('x'));
        expect(o['paymentMethod'], 'cash');
        expect(o['status'], 'awaiting_payment');
        expect(o['paymentDueAt'], isNull);
        expect(o['paymentFinishedAt'], isNull);
        final log = db
            .select('SELECT * FROM order_status_log ORDER BY id')
            .last;
        expect(log['from_status'], 'cancelled');
        expect(log['to_status'], 'awaiting_payment');
        clock = clock.add(const Duration(days: 1));
        expect(api.expireOverdue(), 0);
      });
    }
  });

  test('GET /orders, GET /my-orders and both streams carry the field, never '
      'the customer key', () async {
    final server = await io.serve(api.handler, InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    await place('x');
    final keyHeader = {orderKeysHeader: customerKeys.keys['x']!};

    Future<StreamIterator<Map>> listen(
      String path,
      Map<String, String> headers,
    ) async {
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final request = await client.getUrl(
        Uri.parse('http://localhost:${server.port}$path'),
      );
      headers.forEach(request.headers.set);
      final response = await request.close();
      expect(response.statusCode, 200);
      return StreamIterator(
        response
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .where((l) => l.startsWith('data: '))
            .map((l) => jsonDecode(l.substring(6)) as Map),
      );
    }

    final staff = await listen('/orders/stream', {
      staffSessionHeader: feed.token,
    });
    final mine = await listen('/my-orders/stream', keyHeader);

    for (final (status, time) in [
      ('preparing', startText),
      ('awaiting_payment', null),
    ]) {
      await patch('x', status);
      for (final events in [staff, mine]) {
        expect(
          await events.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        final event = events.current;
        expect(event['status'], status);
        expect(event.containsKey('paymentFinishedAt'), isTrue);
        expect(event['paymentFinishedAt'], time);
        expect(event.containsKey('customerKey'), isFalse);
      }
    }
    await staff.cancel();
    await mine.cancel();

    await patch('x', 'finished');
    for (final r in [
      await send('GET', '/orders'),
      await send('GET', '/my-orders', headers: keyHeader),
    ]) {
      final order = (jsonDecode(await r.readAsString()) as List).single as Map;
      expect(order['paymentFinishedAt'], startText);
      expect(order.containsKey('customerKey'), isFalse);
    }
  });

  test('the CSV does not carry it', () async {
    await place('x');
    clock = DateTime.utc(2031, 2, 3, 4, 5, 6);
    await patch('x', 'finished');
    final r = await send(
      'GET',
      '/orders/export?month=2026-12',
      headers: _staff,
    );
    expect(r.statusCode, 200);
    final csv = await r.readAsString();
    expect(csv, contains(';finished'));
    expect(csv, isNot(contains('2031')));
  });
}
