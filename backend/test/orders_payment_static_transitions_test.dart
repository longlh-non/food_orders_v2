import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'customer_keys_helper.dart';
import 'staff_feed_helper.dart';

/// `qr-static-backend-transitions`: `confirm-payment`, both switch-to-cash
/// routes, `renew-payment`, `payment-qr` and the staff PATCH rules for a
/// `bank_transfer_static` order, alongside the matching old-`bank_transfer`
/// and `cash` cases the card says must stay exactly as they were. The sweep
/// and lazy-expiry tests (and everything about the old transfer flow itself)
/// stay in `orders_payment_transitions_test.dart`; this file only adds what
/// changed for the no-amount method.

const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _staff = {'x-staff-id': _staffId, 'x-staff-password': _staffPassword};

Map<String, dynamic> _order(String id, {Map<String, dynamic>? extra}) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 2, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-11-19T12:00:00.000',
  ...?extra,
};

Map<String, dynamic> _static(String id) => _order(
  id,
  extra: {
    'paymentMethod': 'bank_transfer_static',
    'status': 'awaiting_payment',
  },
);

Map<String, dynamic> _oldTransfer(String id) => _order(
  id,
  extra: {'paymentMethod': 'bank_transfer', 'status': 'awaiting_payment'},
);

const _qr = 'qr-thanh-toan.png';
const _shopEnv = <String, String?>{
  'STATIC_QR_IMAGE': _qr,
  'BANK_BIN': '000000',
  'BANK_ACCOUNT': '1234567890',
  'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
  'BANK_NAME': 'Ngan hang Thu',
};

void main() {
  late Database db;
  late OrdersApi api;
  // The order feed needs a staff session (staff-orders-feed-backend).
  late FeedSession feed;
  var customerKeys = CustomerKeys();
  late Directory images;
  var clock = DateTime.utc(2026, 11, 19, 8, 0);

  void open({StaffGate? gate, bool withImagesDir = true}) {
    clock = DateTime.utc(2026, 11, 19, 8, 0);
    db = openDatabase(':memory:');
    feed = feedSession(db, id: _staffId, password: _staffPassword);
    api = OrdersApi(
      db,
      now: () => clock,
      staffGate: gate ?? feed.gate,
      // The old transfer flow is suspended for *new* orders by default; off
      // here so `place(_oldTransfer(...))` can still create the fixture
      // orders these tests need (the suspension itself is covered by
      // orders_static_qr_test.dart, not this card).
      bankTransferSuspended: false,
      shopSettings: ShopSettings(_shopEnv),
      imagesDir: withImagesDir ? images : null,
    );
  }

  setUp(() {
    customerKeys = CustomerKeys();
    images = Directory.systemTemp.createTempSync('static_transitions_test');
    File('${images.path}/$_qr').writeAsBytesSync([1, 2, 3]);
    open();
  });
  tearDown(() async {
    images.deleteSync(recursive: true);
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
        // PATCH is a staff route: send the staff proof with it. The customer
        // routes get the order's key (order-key-backend).
        headers: feed.withFeedSession(
          method,
          path,
          customerKeys.headersFor(
            path,
            method == 'PATCH' ? {..._staff, ...?headers} : headers,
          ),
        ),
        body: body is String || body == null ? body : jsonEncode(body),
      ),
    ),
  );

  Future<Map> json(Response r) async =>
      jsonDecode(await r.readAsString()) as Map;
  Future<Map> get(String id) async {
    final list =
        jsonDecode(await (await send('GET', '/orders')).readAsString()) as List;
    return list.firstWhere((o) => (o as Map)['id'] == id) as Map;
  }

  Future<void> place(Map<String, dynamic> order) async {
    expect((await send('POST', '/orders', body: order)).statusCode, 200);
  }

  Future<Response> customerSwitch(String id) =>
      send('POST', '/orders/$id/switch-to-cash');
  Future<Response> staffSwitch(String id) =>
      send('POST', '/orders/$id/staff-switch-to-cash', headers: _staff);
  Future<Response> confirm(String id) =>
      send('POST', '/orders/$id/confirm-payment', headers: _staff);
  Future<Response> renew(String id) =>
      send('POST', '/orders/$id/renew-payment');
  Future<Response> qr(String id) => send('GET', '/orders/$id/payment-qr');
  Future<Response> patch(String id, String status) =>
      send('PATCH', '/orders/$id', body: {'status': status});

  Future<void> expectStays(String id, String status) async =>
      expect((await get(id))['status'], status);

  group('confirm-payment', () {
    test('static awaiting -> 200 paid, method kept, no deadline', () async {
      await place(_static('s'));
      final r = await confirm('s');
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['status'], 'paid');
      expect(o['paymentMethod'], 'bank_transfer_static');
      expect(o['paymentDueAt'], isNull);
    });

    test('staff gate checked before the lookup', () async {
      await place(_static('s'));
      expect((await send('POST', '/orders/s/confirm-payment')).statusCode, 401);
      expect(
        (await send(
          'POST',
          '/orders/nope/confirm-payment',
          headers: _staff,
        )).statusCode,
        404,
      );
    });

    test('disabled gate -> 403', () async {
      await api.close();
      db.close();
      open(gate: StaffGate());
      await place(_static('s'));
      expect((await confirm('s')).statusCode, 403);
    });

    for (final MapEntry(key: label, value: arrange) in {
      'cash': () => place(_order('x')),
      'already paid': () async {
        await place(_static('x'));
        await confirm('x');
      },
      'switched to cash': () async {
        await place(_static('x'));
        await customerSwitch('x');
      },
      'cancelled': () async {
        await place(_static('x'));
        await patch('x', 'cancelled');
      },
    }.entries) {
      test('$label -> 409', () async {
        await arrange();
        expect((await confirm('x')).statusCode, 409);
      });
    }

    test('two confirms back to back: exactly one 200, the other 409 '
        '(the card\'s "two racing confirms" — each route handler here runs '
        'synchronously between its read and its guarded write, so this '
        'exercises the same outcome a true race would hit the guard for, '
        'without actually interleaving two requests)', () async {
      await place(_static('s'));
      final results = await Future.wait([confirm('s'), confirm('s')]);
      final codes = results.map((r) => r.statusCode).toList()..sort();
      expect(codes, [200, 409]);
      await expectStays('s', 'paid');
    });

    test('works even when the static QR image is not set up (no '
        'STATIC_QR_IMAGE / images dir dependency)', () async {
      // Place while the QR is set up (POST needs it), then swap in a new
      // API instance on the *same* database with no images dir at all:
      // confirm-payment must still work for the order already stored,
      // since it never calls `_staticQrReady`.
      await place(_static('s'));
      await api.close();
      api = OrdersApi(
        db,
        now: () => clock,
        staffGate: StaffGate(id: _staffId, password: _staffPassword),
        shopSettings: ShopSettings(_shopEnv),
      );
      expect((await confirm('s')).statusCode, 200);
    });

    test('old bank_transfer confirm still gives preparing', () async {
      await place(_oldTransfer('t'));
      final r = await confirm('t');
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['status'], 'preparing');
      expect(o['paymentMethod'], 'bank_transfer');
    });
  });

  group('switch-to-cash (customer and staff) on a static order', () {
    for (final (label, switcher) in [
      ('customer', customerSwitch),
      ('staff', staffSwitch),
    ]) {
      test(
        '$label: awaiting_payment -> cash awaiting_payment, deadline cleared',
        () async {
          await place(_static('s'));
          final r = await switcher('s');
          expect(r.statusCode, 200);
          final o = await json(r);
          expect(o['paymentMethod'], 'cash');
          expect(o['status'], 'awaiting_payment');
          expect(o['paymentDueAt'], isNull);
        },
      );

      test('$label: a second call is 409', () async {
        await place(_static('s'));
        await switcher('s');
        expect((await switcher('s')).statusCode, 409);
      });

      test('$label: from paid is 409', () async {
        await place(_static('s'));
        await confirm('s');
        expect((await switcher('s')).statusCode, 409);
      });
    }

    test('the customer route has no time limit on a static order: still '
        '200 hours after it was placed', () async {
      await place(_static('s'));
      clock = clock.add(const Duration(hours: 5));
      expect((await customerSwitch('s')).statusCode, 200);
    });
  });

  group('renew-payment and payment-qr on a static order', () {
    test('renew-payment is 409', () async {
      await place(_static('s'));
      final r = await renew('s');
      expect(r.statusCode, 409);
      expect(
        await r.readAsString(),
        'The order is not in a state that allows this',
      );
    });

    test('payment-qr is 409', () async {
      await place(_static('s'));
      final r = await qr('s');
      expect(r.statusCode, 409);
      expect(
        await r.readAsString(),
        'The order is not in a state that allows this',
      );
    });
  });

  group('PATCH, static method', () {
    for (final target in ['paid', 'preparing', 'finished', 'cancelled']) {
      test('awaiting_payment -> $target is 200', () async {
        await place(_static('s'));
        final r = await patch('s', target);
        expect(r.statusCode, 200);
        final o = await json(r);
        expect(o['status'], target);
        expect(o['paymentMethod'], 'bank_transfer_static');
      });
    }

    test('paid -> finished is 200', () async {
      await place(_static('s'));
      await patch('s', 'paid');
      final r = await patch('s', 'finished');
      expect(r.statusCode, 200);
      expect((await json(r))['status'], 'finished');
    });

    test('finished -> awaiting_payment is 200, deadline stays null', () async {
      await place(_static('s'));
      await patch('s', 'finished');
      final r = await patch('s', 'awaiting_payment');
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['status'], 'awaiting_payment');
      expect(o['paymentDueAt'], isNull);
      expect((await customerSwitch('s')).statusCode, 200); // back open again
    });

    test('paid -> awaiting_payment is 200', () async {
      await place(_static('s'));
      await patch('s', 'paid');
      final r = await patch('s', 'awaiting_payment');
      expect(r.statusCode, 200);
      expect((await json(r))['status'], 'awaiting_payment');
    });

    test('cancelled static -> any other status is 409 "Use the payment '
        'routes"', () async {
      await place(_static('s'));
      await patch('s', 'cancelled');
      for (final target in [
        'awaiting_payment',
        'preparing',
        'paid',
        'finished',
      ]) {
        final r = await patch('s', target);
        expect(r.statusCode, 409, reason: target);
        expect(await r.readAsString(), 'Use the payment routes');
      }
    });
  });

  group('PATCH, cash and old bank_transfer', () {
    test('old bank_transfer awaiting -> paid is 200', () async {
      await place(_oldTransfer('t'));
      final r = await patch('t', 'paid');
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['status'], 'paid');
      expect(o['paymentMethod'], 'bank_transfer');
    });

    test('cash -> paid is 200 from every status but cancelled; paid again '
        'is a no-op', () async {
      for (final from in ['awaiting_payment', 'preparing', 'finished']) {
        await place(_order(from));
        expect((await patch(from, from)).statusCode, 200);
        final r = await patch(from, 'paid');
        expect(r.statusCode, 200, reason: from);
        final o = await json(r);
        expect(o['status'], 'paid');
        expect(o['paymentMethod'], 'cash');
        expect(await json(await patch(from, 'paid')), o);
      }
      await place(_order('c'));
      await patch('c', 'cancelled');
      final r = await patch('c', 'paid');
      expect(r.statusCode, 409);
      expect(await r.readAsString(), "A cancelled order can't be changed");
    });

    test('cash -> awaiting_payment is still 200 (unchanged)', () async {
      await place(_order('c'));
      await patch('c', 'preparing');
      final r = await patch('c', 'awaiting_payment');
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['status'], 'awaiting_payment');
      expect(o['paymentMethod'], 'cash');
    });

    test('old bank_transfer -> awaiting_payment is still 409 "Use the '
        'payment routes"', () async {
      await place(_oldTransfer('t'));
      await patch('t', 'preparing');
      final r = await patch('t', 'awaiting_payment');
      expect(r.statusCode, 409);
      expect(await r.readAsString(), 'Use the payment routes');
    });

    test('PATCH without proof is 401', () async {
      await place(_order('c'));
      expect(
        (await api.handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost/orders/c'),
            body: jsonEncode({'status': 'paid'}),
          ),
        )).statusCode,
        401,
      );
    });
  });

  test('a static order left for hours never expires: the sweep and a '
      'payment-route call on another order both leave it untouched', () async {
    await place(_static('s'));
    clock = clock.add(const Duration(hours: 1));
    expect(api.expireOverdue(), 0);
    await expectStays('s', 'awaiting_payment');

    // A payment-route call on a *different* order also runs the lazy
    // expiry check; it must not touch the static order either.
    await place(_oldTransfer('t'));
    await customerSwitch('t');
    await expectStays('s', 'awaiting_payment');
  });

  test('every static-order route publishes exactly one event', () async {
    final server = await io.serve(api.handler, InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(
      Uri.parse('http://localhost:${server.port}/orders/stream'),
    );
    request.headers.set(staffSessionHeader, feed.token);
    final response = await request.close();
    final events = <Map>[];
    var connected = false;
    final sub = response
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((l) {
          if (l == ': connected') connected = true;
          if (l.startsWith('data: ')) {
            events.add(jsonDecode(l.substring(6)) as Map);
          }
        });
    addTearDown(sub.cancel);
    final end = DateTime.now().add(const Duration(seconds: 2));
    while (!connected && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    await place(_static('s')); // 1: POST
    await confirm('s'); // 2: paid
    await patch('s', 'awaiting_payment'); // 3: back open
    await customerSwitch('s'); // 4: cash, still awaiting
    await place(_static('v')); // 5
    await staffSwitch('v'); // 6
    await customerSwitch('v'); // 409: no event

    final waitEnd = DateTime.now().add(const Duration(seconds: 2));
    while (events.length < 6 && DateTime.now().isBefore(waitEnd)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(events.map((e) => '${e['id']}:${e['status']}').toList(), [
      's:awaiting_payment',
      's:paid',
      's:awaiting_payment',
      's:awaiting_payment',
      'v:awaiting_payment',
      'v:awaiting_payment',
    ]);
  });
}
