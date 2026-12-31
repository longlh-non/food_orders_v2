import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/order_keys.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:food_orders_backend/staff_sessions.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'client_peer_helper.dart';
import 'customer_keys_helper.dart';

/// `orders-cash-paid-and-switch-backend`: the staff route that turns an
/// unpaid cash order into a `bank_transfer_static` one. The session rules it
/// shares with the other staff routes are in `staff_login_test.dart`.

const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _pw = {'x-staff-id': _staffId, 'x-staff-password': _staffPassword};
const _qr = 'qr-thanh-toan.png';
const _cash = 'cash';
const _static = 'bank_transfer_static';
const _old = 'bank_transfer';
const _conflictText = 'The order is not in a state that allows this';

Map<String, dynamic> _order(String id, [String method = _cash]) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 2, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-12-30T12:00:00.000',
  'paymentMethod': method,
};

void main() {
  late Database db;
  late OrdersApi api;
  late StaffSessions sessions;
  late CustomerKeys customerKeys;
  late Directory images;
  late DateTime clock;

  void open({StaffGate? gate, String? qrImage = _qr}) {
    db = openDatabase(':memory:');
    sessions = StaffSessions(
      db,
      id: _staffId,
      password: _staffPassword,
      now: () => clock,
    );
    api = OrdersApi(
      db,
      now: () => clock,
      staffGate:
          gate ??
          StaffGate(
            id: _staffId,
            password: _staffPassword,
            now: () => clock,
            sessions: sessions,
          ),
      // The old transfer flow still has to work for stored orders.
      bankTransferSuspended: false,
      shopSettings: ShopSettings({
        'STATIC_QR_IMAGE': qrImage,
        'BANK_BIN': '000000',
        'BANK_ACCOUNT': '1234567890',
        'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
        'BANK_NAME': 'Ngan hang Thu',
      }),
      imagesDir: images,
    );
  }

  Future<void> reopen({StaffGate? gate, String? qrImage = _qr}) async {
    await api.close();
    db.close();
    open(gate: gate, qrImage: qrImage);
  }

  setUp(() {
    clock = DateTime.utc(2026, 12, 30, 5);
    customerKeys = CustomerKeys();
    images = Directory.systemTemp.createTempSync('staff_switch_static_test');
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
    String peer = '203.0.113.1',
  }) async => customerKeys.capture(
    method,
    path,
    await api.handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: customerKeys.headersFor(path, headers),
        body: body == null ? null : jsonEncode(body),
        context: peerContext(peer),
      ),
    ),
  );

  Future<Response> post(String id, [String method = _cash]) =>
      send('POST', '/orders', body: _order(id, method));
  Future<void> place(String id, [String method = _cash]) async =>
      expect((await post(id, method)).statusCode, 200);
  Future<void> patch(String id, String status) async => expect(
    (await send(
      'PATCH',
      '/orders/$id',
      body: {'status': status},
      headers: _pw,
    )).statusCode,
    200,
  );
  Future<Response> toStatic(String id, {Map<String, String>? headers = _pw}) =>
      send(
        'POST',
        '/orders/$id/staff-switch-to-static-transfer',
        headers: headers,
      );
  Future<Response> toCash(String id) =>
      send('POST', '/orders/$id/staff-switch-to-cash', headers: _pw);

  Map<String, Object?> row(String id) =>
      Map.of(db.select('SELECT * FROM orders WHERE id = ?', [id]).single);
  List<Row> log() =>
      db.select('SELECT * FROM order_status_log ORDER BY id').toList();

  /// The switch of [id] answers [status] with exactly [text], and changes
  /// neither the order nor the log.
  Future<void> expectRefused(String id, int status, String text) async {
    final before = row(id);
    final logged = log().length;
    final r = await toStatic(id);
    expect(r.statusCode, status);
    expect(await r.readAsString(), text);
    expect(row(id), before);
    expect(log(), hasLength(logged));
  }

  test(
    '200: only the method changes, in the reply and in the database',
    () async {
      await place('x');
      final before = row('x');
      final r = await toStatic('x');
      expect(r.statusCode, 200);
      final o = jsonDecode(await r.readAsString()) as Map;
      expect(o['id'], 'x');
      expect(o['paymentMethod'], _static);
      expect(o['status'], 'awaiting_payment');
      expect(o['paymentDueAt'], isNull);
      expect(o['paymentFinishedAt'], isNull);
      expect(o['items'], jsonDecode(before['items_json']! as String));
      expect(o.containsKey('customerKey'), isFalse);
      expect(row('x'), {...before, 'payment_method': _static});
    },
  );

  group('409, nothing written', () {
    for (final status in ['preparing', 'paid', 'finished', 'cancelled']) {
      test('cash $status', () async {
        await place('x');
        await patch('x', status);
        await expectRefused('x', 409, _conflictText);
      });
    }

    for (final method in [_static, _old]) {
      test('an unpaid $method order', () async {
        await place('x', method);
        await expectRefused('x', 409, _conflictText);
      });
    }

    test('an expired order', () async {
      await place('x', _old);
      clock = clock.add(paymentWindow);
      expect(api.expireOverdue(), 1);
      await expectRefused('x', 409, _conflictText);
    });

    test('a total of 0', () async {
      db.execute("UPDATE menu_items SET price = 0 WHERE id = 'xoi-thit'");
      await place('x');
      await expectRefused('x', 409, _conflictText);
    });

    test('a malformed stored order', () async {
      await place('x');
      db.execute("UPDATE orders SET items_json = '[{}]'");
      await expectRefused('x', 409, _conflictText);
    });

    test('the state wins over "not set up"', () async {
      await place('x');
      await patch('x', 'preparing');
      File('${images.path}/$_qr').deleteSync();
      await expectRefused('x', 409, _conflictText);
    });

    // The route never awaits, so the second request always sees the first
    // one's result; the guarded UPDATE behind it is a second safety net.
    test('two at once: one 200, one 409, one log row', () async {
      await place('x');
      final replies = await Future.wait([toStatic('x'), toStatic('x')]);
      expect(replies.map((r) => r.statusCode), unorderedEquals([200, 409]));
      expect(log(), hasLength(2)); // create + one switch
    });
  });

  group('503 static QR not set up, nothing written', () {
    const text = 'Static QR transfer is not set up';

    test('the file is missing', () async {
      await place('x');
      File('${images.path}/$_qr').deleteSync();
      await expectRefused('x', 503, text);
    });

    test('STATIC_QR_IMAGE is unset', () async {
      await reopen(qrImage: null);
      await place('x');
      await expectRefused('x', 503, text);
    });
  });

  group('staff check', () {
    test('comes before the lookup: 401 for an unknown id too', () async {
      await place('x');
      for (final id in ['x', 'nope']) {
        expect((await toStatic(id, headers: null)).statusCode, 401);
      }
      final r = await toStatic('nope');
      expect(r.statusCode, 404);
      expect(await r.readAsString(), 'Order not found');
      expect(row('x')['payment_method'], _cash);
    });

    test('the order key of the customer is no staff check', () async {
      await place('x');
      final r = await toStatic(
        'x',
        headers: {orderKeyHeader: customerKeys.keys['x']!},
      );
      expect(r.statusCode, 401);
    });

    test('403 with staff routes disabled', () async {
      await reopen(gate: StaffGate());
      await place('x');
      expect((await toStatic('x')).statusCode, 403);
    });

    test('locked: 429 for the password, 401 for a bad session, 200 for a '
        'live one', () async {
      await place('x');
      final token = sessions.create().token;
      for (var i = 0; i < 5; i++) {
        final wrong = {..._pw, 'x-staff-password': 'wrong-password-123'};
        expect((await toStatic('x', headers: wrong)).statusCode, 401);
      }
      final locked = await toStatic('x');
      expect(locked.statusCode, 429);
      expect(locked.headers['retry-after'], isNotNull);
      Future<int> withSession(String value) async => (await toStatic(
        'x',
        headers: {staffSessionHeader: value},
      )).statusCode;
      expect(await withSession('nope'), 401);
      expect(await withSession(token), 200);
    });
  });

  group('unpaid static cap (30 in total, 5 per address)', () {
    test('30 unpaid static orders: the switch works, the next static order '
        'is 503, a switch back frees places', () async {
      await place('x');
      for (var i = 0; i < 30; i++) {
        db.execute(
          'INSERT INTO orders (id, customer_name, status, placed_at, '
          'items_json, payment_method) VALUES (?, ?, ?, ?, ?, ?)',
          [
            's$i',
            'N',
            'awaiting_payment',
            '2026-12-30T10:00:00',
            '[]',
            _static,
          ],
        );
      }
      expect((await toStatic('x')).statusCode, 200); // 31 now
      final full = await post('y', _static);
      expect(full.statusCode, 503);
      expect(await full.readAsString(), 'Too many unpaid transfer orders');

      expect((await toCash('x')).statusCode, 200); // 30
      expect((await post('y', _static)).statusCode, 503);
      expect((await toCash('s0')).statusCode, 200); // 29
      expect((await post('y', _static)).statusCode, 200);
    });

    test('the per-address count ignores switched orders', () async {
      for (var i = 0; i < 4; i++) {
        await place('s$i', _static);
      }
      await place('x');
      await place('z');
      expect((await toStatic('x')).statusCode, 200);
      // Still one of the 5 places left; at 5 the switch works too.
      await place('s4', _static);
      expect((await post('s5', _static)).statusCode, 503);
      expect((await toStatic('z')).statusCode, 200);
    });
  });

  group('status log', () {
    test('one row: the session and its label, nothing else', () async {
      await place('x');
      final session = sessions.create(label: 'Tablet bếp');
      final r = await toStatic(
        'x',
        headers: {staffSessionHeader: session.token},
      );
      expect(r.statusCode, 200);
      final rows = log();
      expect(rows, hasLength(2)); // create + switch
      final last = rows.last;
      expect(last['order_id'], 'x');
      expect(last['from_status'], 'awaiting_payment');
      expect(last['to_status'], 'awaiting_payment');
      expect(last['via'], 'staff-switch-to-static-transfer');
      expect(last['actor_kind'], 'staff-session');
      expect(last['session_id'], isNotNull);
      expect(last['device_label'], 'Tablet bếp');
      final text = last.values.join('|');
      for (final secret in [
        'Alice',
        'Xôi',
        session.token,
        customerKeys.keys['x']!,
      ]) {
        expect(text, isNot(contains(secret)));
      }
    });

    test('with the password headers: staff-password, no session', () async {
      await place('x');
      await toStatic('x');
      expect(log().last['actor_kind'], 'staff-password');
      expect(log().last['session_id'], isNull);
    });

    test('a failed log insert: the fixed 500, the order stays cash', () async {
      await place('x');
      final before = row('x');
      db.execute('DROP TABLE order_status_log');
      final r = await toStatic('x');
      expect(r.statusCode, 500);
      expect(
        await r.readAsString(),
        'Could not record the change; nothing was changed',
      );
      expect(row('x'), before);
    });
  });

  test('round trip: static, cash, static, then the customer switches to cash '
      'with their key', () async {
    await place('x', _static);
    expect((await toCash('x')).statusCode, 200);
    expect((await toStatic('x')).statusCode, 200);
    expect((await toCash('x')).statusCode, 200);
    expect((await toStatic('x')).statusCode, 200);
    expect((await send('POST', '/orders/x/switch-to-cash')).statusCode, 200);
    expect(row('x')['payment_method'], _cash);
    expect(row('x')['status'], 'awaiting_payment');
  });

  test('a switched order is confirmed like any static order: paid', () async {
    await place('x');
    await toStatic('x');
    final r = await send('POST', '/orders/x/confirm-payment', headers: _pw);
    expect(r.statusCode, 200);
    final o = jsonDecode(await r.readAsString()) as Map;
    expect(o['status'], 'paid');
    expect(o['paymentMethod'], _static);
    expect(o['paymentFinishedAt'], isNotNull);
  });

  test(
    'both streams get the order with the new method, without a key',
    () async {
      final server = await io.serve(
        api.handler,
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => server.close(force: true));
      await place('x');

      Future<StreamIterator<Map>> listen(
        String path,
        String name,
        String value,
      ) async {
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final request = await client.getUrl(
          Uri.parse('http://localhost:${server.port}$path'),
        );
        request.headers.set(name, value);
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

      final streams = [
        await listen(
          '/orders/stream',
          staffSessionHeader,
          sessions.create().token,
        ),
        await listen(
          '/my-orders/stream',
          orderKeysHeader,
          customerKeys.keys['x']!,
        ),
      ];
      expect((await toStatic('x')).statusCode, 200);
      for (final events in streams) {
        expect(
          await events.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        expect(events.current['id'], 'x');
        expect(events.current['paymentMethod'], _static);
        expect(events.current['status'], 'awaiting_payment');
        expect(events.current.containsKey('customerKey'), isFalse);
      }
    },
  );
}
