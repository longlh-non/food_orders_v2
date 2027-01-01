import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/mock_orders_db.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_api.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:food_orders_backend/staff_sessions.dart';
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'customer_keys_helper.dart';

/// `order-status-audit-log`: schema step 12 (`order_status_log`) and the
/// `OrderStatusLog` hook into every door that changes `orders.status`.

// Obviously fake test values; never real credentials.
const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _pw = {'x-staff-id': _staffId, 'x-staff-password': _staffPassword};
const _qr = 'qr-thanh-toan.png';

Map<String, dynamic> _order(
  String id, {
  String customer = 'Alice',
  Map<String, dynamic>? extra,
}) => {
  'id': id,
  'customerName': customer,
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 2, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-11-19T12:00:00.000',
  ...?extra,
};

Map<String, dynamic> _oldTransfer(String id) => _order(
  id,
  extra: {'paymentMethod': 'bank_transfer', 'status': 'awaiting_payment'},
);

Map<String, dynamic> _static(String id) => _order(
  id,
  extra: {
    'paymentMethod': 'bank_transfer_static',
    'status': 'awaiting_payment',
  },
);

/// Every row of `order_status_log`, oldest first, as plain maps (never the
/// token, since the table can't hold it).
List<Map<String, Object?>> _logRows(Database db) => [
  for (final r in db.select('SELECT * FROM order_status_log ORDER BY id'))
    {
      'order_id': r['order_id'],
      'from_status': r['from_status'],
      'to_status': r['to_status'],
      'via': r['via'],
      'actor_kind': r['actor_kind'],
      'session_id': r['session_id'],
      'device_label': r['device_label'],
    },
];

int _logCount(Database db) =>
    db.select('SELECT COUNT(*) AS n FROM order_status_log').first['n'] as int;

void main() {
  // Fresh per test (see the setUp below); shared by every send helper.
  var customerKeys = CustomerKeys();
  setUp(() => customerKeys = CustomerKeys());
  group('schema step 12', () {
    test('a version 11 database migrates to 12; older rows untouched', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);
      db.execute('DROP TABLE order_status_log');
      // Step 13 runs again.
      db.execute('DROP INDEX orders_customer_key_hash');
      db.execute('ALTER TABLE orders DROP COLUMN customer_key_hash');
      // Step 14 runs again.
      db.execute('DROP TABLE menu_name_translations'); // step 15 again
      db.execute('ALTER TABLE orders DROP COLUMN payment_finished_at');
      db.userVersion = 11;
      db.execute(
        "INSERT INTO orders (id, customer_name, status, placed_at, "
        "items_json) VALUES ('keep', 'N', 'preparing', "
        "'2026-11-28T10:00:00', '[]')",
      );

      migrate(db);

      expect(db.userVersion, 15);
      expect(db.select('SELECT id FROM orders').map((r) => r['id']), ['keep']);
      expect(_logCount(db), 0);
      final columns = db
          .select('PRAGMA table_info(order_status_log)')
          .map((r) => r['name'])
          .toSet();
      expect(columns, {
        'id',
        'at',
        'order_id',
        'from_status',
        'to_status',
        'via',
        'actor_kind',
        'session_id',
        'device_label',
      });
    });

    test('a second open does nothing (idempotent)', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);
      migrate(db); // openDatabase already ran it once
      expect(db.userVersion, 15);
      expect(_logCount(db), 0);
    });

    test('a failure leaves version 11', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);
      db.execute('DROP TABLE order_status_log');
      db.userVersion = 11;
      // Sabotage: a table under the same name already exists, so step 12's
      // own CREATE TABLE fails and the whole step rolls back.
      db.execute('CREATE TABLE order_status_log (x INTEGER)');

      expect(() => migrate(db), throwsA(isA<SqliteException>()));
      expect(db.userVersion, 11);
    });

    test('versions 8 -> 12 in one open', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);
      db.execute('DROP TABLE staff_sessions');
      db.execute('DROP TABLE order_status_log');
      db.execute('DROP TABLE menu_name_translations');
      db.userVersion = 8;

      migrate(db);

      expect(db.userVersion, 15);
      expect(_logCount(db), 0);
    });
  });

  group('each door', () {
    late Database db;
    late OrdersApi api;
    late StaffSessions sessions;
    late Directory images;
    late Handler handler;
    var clock = DateTime.utc(2026, 11, 19, 8, 0);

    void open() {
      clock = DateTime.utc(2026, 11, 19, 8, 0);
      db = openDatabase(':memory:');
      sessions = StaffSessions(
        db,
        id: _staffId,
        password: _staffPassword,
        now: () => clock,
      );
      final gate = StaffGate(
        id: _staffId,
        password: _staffPassword,
        now: () => clock,
        sessions: sessions,
      );
      api = OrdersApi(
        db,
        now: () => clock,
        bankTransferSuspended: false,
        shopSettings: ShopSettings({
          'BANK_BIN': '000000',
          'BANK_ACCOUNT': '1234567890',
          'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
          'BANK_NAME': 'Ngan hang Thu',
          'STATIC_QR_IMAGE': _qr,
        }),
        imagesDir: images,
        staffGate: gate,
      );
      handler = Cascade()
          .add(StaffApi(gate, sessions).handler)
          .add(api.handler)
          .handler;
    }

    setUp(() {
      images = Directory.systemTemp.createTempSync('order_status_log_test');
      File('${images.path}/$_qr').writeAsBytesSync([1, 2, 3]);
      open();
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
      await handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          // The customer routes get the order's key (order-key-backend).
          headers: customerKeys.headersFor(path, headers),
          body: body is String || body == null ? body : jsonEncode(body),
        ),
      ),
    );

    Future<void> place(Map<String, dynamic> order) async {
      expect((await send('POST', '/orders', body: order)).statusCode, 200);
    }

    Future<String> login({String? label}) async {
      final r = await send(
        'POST',
        '/staff/login',
        headers: {'content-type': 'application/json'},
        body: {
          'id': _staffId,
          'password': _staffPassword,
          'deviceLabel': ?label,
        },
      );
      expect(r.statusCode, 200);
      return (jsonDecode(await r.readAsString()) as Map)['token'] as String;
    }

    test('POST create: one row, from_status null, actor customer', () async {
      await place(_order('c'));
      expect(_logRows(db), [
        {
          'order_id': 'c',
          'from_status': null,
          'to_status': 'awaiting_payment',
          'via': 'create',
          'actor_kind': 'customer',
          'session_id': null,
          'device_label': null,
        },
      ]);
    });

    test('PATCH with password headers: staff-password, no session', () async {
      await place(_order('c'));
      final r = await send(
        'PATCH',
        '/orders/c',
        body: {'status': 'finished'},
        headers: _pw,
      );
      expect(r.statusCode, 200);
      expect(_logRows(db).last, {
        'order_id': 'c',
        'from_status': 'awaiting_payment',
        'to_status': 'finished',
        'via': 'patch',
        'actor_kind': 'staff-password',
        'session_id': null,
        'device_label': null,
      });
    });

    test('PATCH with a session: session id and label stored; the token and '
        'its hash appear nowhere in the log table', () async {
      await place(_order('c'));
      final token = await login(label: 'Tablet bếp');
      final sessionId = sessions.validate(token)!.id;
      final r = await send(
        'PATCH',
        '/orders/c',
        body: {'status': 'finished'},
        headers: {'x-staff-session': token},
      );
      expect(r.statusCode, 200);
      final row = _logRows(db).last;
      expect(row['actor_kind'], 'staff-session');
      expect(row['session_id'], sessionId);
      expect(row['device_label'], 'Tablet bếp');
      final allText = _logRows(db).toString();
      expect(allText, isNot(contains(token)));
      for (final row in db.select('SELECT * FROM order_status_log')) {
        for (final value in row.values) {
          expect(value.toString(), isNot(contains(token)));
        }
      }
    });

    test('confirm-payment (static): via confirm-payment, to paid', () async {
      await place(_static('s'));
      final r = await send('POST', '/orders/s/confirm-payment', headers: _pw);
      expect(r.statusCode, 200);
      expect(_logRows(db).last, {
        'order_id': 's',
        'from_status': 'awaiting_payment',
        'to_status': 'paid',
        'via': 'confirm-payment',
        'actor_kind': 'staff-password',
        'session_id': null,
        'device_label': null,
      });
    });

    test('confirm-payment (old transfer): to preparing', () async {
      await place(_oldTransfer('t'));
      await send('POST', '/orders/t/confirm-payment', headers: _pw);
      expect(_logRows(db).last['to_status'], 'preparing');
    });

    test(
      'customer switch-to-cash: via switch-to-cash, actor customer',
      () async {
        await place(_oldTransfer('t'));
        final r = await send('POST', '/orders/t/switch-to-cash');
        expect(r.statusCode, 200);
        expect(_logRows(db).last, {
          'order_id': 't',
          'from_status': 'awaiting_payment',
          'to_status': 'awaiting_payment',
          'via': 'switch-to-cash',
          'actor_kind': 'customer',
          'session_id': null,
          'device_label': null,
        });
      },
    );

    test(
      'staff-switch-to-cash: via staff-switch-to-cash, actor staff',
      () async {
        await place(_oldTransfer('t'));
        final r = await send(
          'POST',
          '/orders/t/staff-switch-to-cash',
          headers: _pw,
        );
        expect(r.statusCode, 200);
        expect(_logRows(db).last['via'], 'staff-switch-to-cash');
        expect(_logRows(db).last['actor_kind'], 'staff-password');
      },
    );

    test('renew-payment: via renew-payment, actor customer', () async {
      await place(_oldTransfer('t'));
      clock = clock.add(const Duration(minutes: 6)); // overdue, swept below
      expect(api.expireOverdue(), 1);
      final r = await send('POST', '/orders/t/renew-payment');
      expect(r.statusCode, 200);
      expect(_logRows(db).last, {
        'order_id': 't',
        'from_status': 'cancelled',
        'to_status': 'awaiting_payment',
        'via': 'renew-payment',
        'actor_kind': 'customer',
        'session_id': null,
        'device_label': null,
      });
    });

    test('the periodic sweep: via expiry-sweep, actor system', () async {
      await place(_oldTransfer('t'));
      clock = clock.add(const Duration(minutes: 6));
      expect(api.expireOverdue(), 1);
      expect(_logRows(db).last, {
        'order_id': 't',
        'from_status': 'awaiting_payment',
        'to_status': 'cancelled',
        'via': 'expiry-sweep',
        'actor_kind': 'system',
        'session_id': null,
        'device_label': null,
      });
    });

    test('the lazy check (inside another route): also via expiry-sweep, '
        'actor system, logged before that route\'s own row', () async {
      await place(_oldTransfer('t')); // row 0: create
      clock = clock.add(const Duration(minutes: 6)); // overdue, not yet swept
      final r = await send('POST', '/orders/t/renew-payment');
      expect(r.statusCode, 200);
      final rows = _logRows(db);
      expect(rows, hasLength(3));
      expect(rows[0]['via'], 'create');
      expect(rows[1]['via'], 'expiry-sweep');
      expect(rows[1]['actor_kind'], 'system');
      expect(rows[1]['to_status'], 'cancelled');
      expect(rows[2]['via'], 'renew-payment');
      expect(rows[2]['from_status'], 'cancelled');
    });

    test("cancelled -> cancelled that only clears a kept paymentDueAt (a real "
        'staff cancel of an expiry-cancelled order) is not a status change '
        'and logs nothing', () async {
      await place(_oldTransfer('t')); // row 0: create
      clock = clock.add(const Duration(minutes: 6));
      expect(api.expireOverdue(), 1); // row 1: expiry-sweep -> cancelled
      expect(_logCount(db), 2);
      final r = await send(
        'PATCH',
        '/orders/t',
        body: {'status': 'cancelled'},
        headers: _pw,
      );
      expect(r.statusCode, 200);
      expect(
        db.select('SELECT payment_due_at FROM orders WHERE id = ?', [
          't',
        ]).single['payment_due_at'],
        isNull,
      );
      expect(_logCount(db), 2); // unchanged: status stayed cancelled
    });

    test(
      'a failed lazy-expiry log write is swallowed: the order stays '
      'awaiting_payment and the route answers as if it had not expired',
      () async {
        await place(_oldTransfer('t'));
        clock = clock.add(const Duration(minutes: 6)); // overdue, not swept
        db.execute('DROP TABLE order_status_log');
        final r = await send('POST', '/orders/t/renew-payment');
        // The lazy cancel rolled back (its own log insert threw), so the
        // order never became cancelled; renew-payment then correctly finds
        // it not renewable (still awaiting_payment, not cancelled) -- a
        // plain 409, not a 500, since this route's own write is never
        // reached.
        expect(r.statusCode, 409);
        expect(
          db.select('SELECT status FROM orders WHERE id = ?', [
            't',
          ]).single['status'],
          'awaiting_payment',
        );
      },
    );
  });

  group('not recorded', () {
    late Database db;
    late OrdersApi api;

    setUp(() {
      db = openDatabase(':memory:');
      api = OrdersApi(
        db,
        staffGate: StaffGate(id: _staffId, password: _staffPassword),
      );
    });
    tearDown(() async {
      await api.close();
      db.close();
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
          // The customer routes get the order's key (order-key-backend).
          headers: customerKeys.headersFor(path, headers),
          body: body is String || body == null ? body : jsonEncode(body),
        ),
      ),
    );

    Future<void> place(Map<String, dynamic> order) async {
      expect((await send('POST', '/orders', body: order)).statusCode, 200);
    }

    test('a no-op PATCH (same status) writes nothing', () async {
      await place(_order('c'));
      expect(_logCount(db), 1); // just the creation
      final r = await send(
        'PATCH',
        '/orders/c',
        body: {'status': 'awaiting_payment'},
        headers: _pw,
      );
      expect(r.statusCode, 200);
      expect(_logCount(db), 1);
    });

    test('a 409 writes nothing', () async {
      await place(_order('c'));
      Future<Response> patch(String status) =>
          send('PATCH', '/orders/c', body: {'status': status}, headers: _pw);
      expect((await patch('cancelled')).statusCode, 200);
      expect((await patch('paid')).statusCode, 409);
      expect(_logCount(db), 2); // the creation and the cancel
    });

    test('a 401 writes nothing', () async {
      await place(_order('c'));
      final r = await send('PATCH', '/orders/c', body: {'status': 'finished'});
      expect(r.statusCode, 401);
      expect(_logCount(db), 1);
    });

    test('a 404 writes nothing', () async {
      final r = await send(
        'PATCH',
        '/orders/nope',
        body: {'status': 'finished'},
        headers: _pw,
      );
      expect(r.statusCode, 404);
      expect(_logCount(db), 0);
    });
  });

  group('atomic: a failed log insert leaves the order untouched, answers '
      'the generic 500', () {
    late Database db;
    late OrdersApi api;
    var clock = DateTime.utc(2026, 11, 19, 8, 0);

    setUp(() {
      clock = DateTime.utc(2026, 11, 19, 8, 0);
      db = openDatabase(':memory:');
      api = OrdersApi(
        db,
        now: () => clock,
        bankTransferSuspended: false,
        shopSettings: ShopSettings({
          'BANK_BIN': '000000',
          'BANK_ACCOUNT': '1234567890',
          'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
          'BANK_NAME': 'Ngan hang Thu',
        }),
        staffGate: StaffGate(id: _staffId, password: _staffPassword),
      );
    });
    tearDown(() async {
      await api.close();
      db.close();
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
          // The customer routes get the order's key (order-key-backend).
          headers: customerKeys.headersFor(path, headers),
          body: body is String || body == null ? body : jsonEncode(body),
        ),
      ),
    );

    Future<void> expectFailed(Future<Response> call) async {
      final r = await call;
      expect(r.statusCode, 500);
      expect(
        await r.readAsString(),
        'Could not record the change; nothing was changed',
      );
    }

    String? statusOf(String id) =>
        db.select('SELECT status FROM orders WHERE id = ?', [
              id,
            ]).firstOrNull?['status']
            as String?;

    test('create', () async {
      db.execute('DROP TABLE order_status_log');
      await expectFailed(send('POST', '/orders', body: _order('c')));
      expect(statusOf('c'), isNull); // never inserted
    });

    test('PATCH', () async {
      await send('POST', '/orders', body: _order('c'));
      db.execute('DROP TABLE order_status_log');
      await expectFailed(
        send('PATCH', '/orders/c', body: {'status': 'finished'}, headers: _pw),
      );
      expect(statusOf('c'), 'awaiting_payment'); // unchanged
    });

    test('confirm-payment', () async {
      await send('POST', '/orders', body: _oldTransfer('t'));
      db.execute('DROP TABLE order_status_log');
      await expectFailed(
        send('POST', '/orders/t/confirm-payment', headers: _pw),
      );
      expect(statusOf('t'), 'awaiting_payment'); // unchanged
    });

    test('switch-to-cash (customer)', () async {
      await send('POST', '/orders', body: _oldTransfer('t'));
      db.execute('DROP TABLE order_status_log');
      await expectFailed(send('POST', '/orders/t/switch-to-cash'));
      expect(statusOf('t'), 'awaiting_payment'); // unchanged
    });

    test('staff-switch-to-cash', () async {
      await send('POST', '/orders', body: _oldTransfer('t'));
      db.execute('DROP TABLE order_status_log');
      await expectFailed(
        send('POST', '/orders/t/staff-switch-to-cash', headers: _pw),
      );
      expect(statusOf('t'), 'awaiting_payment'); // unchanged
    });

    test('renew-payment', () async {
      await send('POST', '/orders', body: _oldTransfer('t'));
      clock = clock.add(const Duration(minutes: 6));
      expect(api.expireOverdue(), 1); // cancelled by expiry, deadline kept
      db.execute('DROP TABLE order_status_log');
      await expectFailed(send('POST', '/orders/t/renew-payment'));
      expect(statusOf('t'), 'cancelled'); // unchanged: still expiry-cancelled
    });
  });

  test('cap: the oldest rows are deleted past the (lowered) limit; an order '
      'change is never refused because of it', () async {
    final db = openDatabase(':memory:');
    addTearDown(db.close);
    final api = OrdersApi(
      db,
      staffGate: StaffGate(id: _staffId, password: _staffPassword),
      orderStatusLogCap: 3,
    );
    addTearDown(api.close);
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
          // The customer routes get the order's key (order-key-backend).
          headers: customerKeys.headersFor(path, headers),
          body: body is String || body == null ? body : jsonEncode(body),
        ),
      ),
    );

    for (final id in ['a', 'b', 'c', 'd', 'e']) {
      final r = await send('POST', '/orders', body: _order(id));
      expect(r.statusCode, 200, reason: id);
    }
    expect(_logCount(db), 3);
    final rows = _logRows(db);
    expect(rows.map((r) => r['order_id']), ['c', 'd', 'e']); // newest kept
  });

  test('privacy: after a full flow, no log row holds the customer name, an '
      'item name, a price, or the staff password', () async {
    final db = openDatabase(':memory:');
    addTearDown(db.close);
    final api = OrdersApi(
      db,
      staffGate: StaffGate(id: _staffId, password: _staffPassword),
    );
    addTearDown(api.close);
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
          // The customer routes get the order's key (order-key-backend).
          headers: customerKeys.headersFor(path, headers),
          body: body is String || body == null ? body : jsonEncode(body),
        ),
      ),
    );
    await send(
      'POST',
      '/orders',
      body: _order('c', customer: 'Nguyễn Văn Bí Mật'),
    );
    await send(
      'PATCH',
      '/orders/c',
      body: {'status': 'finished'},
      headers: _pw,
    );

    final rows = db.select('SELECT * FROM order_status_log');
    expect(rows, isNotEmpty);
    for (final row in rows) {
      final text = row.values.map((v) => '$v').join('|');
      expect(text, isNot(contains('Nguyễn Văn Bí Mật')));
      expect(text, isNot(contains('Xôi thịt')));
      expect(text, isNot(contains('25000')));
      expect(text, isNot(contains(_staffPassword)));
    }
  });

  test('the seed tool leaves the log empty', () {
    final db = openDatabase(':memory:');
    addTearDown(db.close);
    seedMockOrders(db, [
      {
        'id': 'mock-1',
        'customerName': 'Khách mẫu',
        'items': [
          {'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
        ],
        'status': 'finished',
        'placedAt': '2026-11-01T10:00:00.000',
      },
    ]);
    expect(_logCount(db), 0);
  });
}
