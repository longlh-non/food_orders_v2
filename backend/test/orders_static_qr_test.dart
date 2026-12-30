import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'staff_feed_helper.dart';

const _bankEnv = <String, String?>{
  'BANK_BIN': '000000',
  'BANK_ACCOUNT': '1234567890',
  'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
  'BANK_NAME': 'Ngan hang Thu',
};
const _staff = {
  'x-staff-id': 'test-staff',
  'x-staff-password': 'staff-password-for-tests-1234',
};
const _qr = 'qr-thanh-toan.png';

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

Map<String, dynamic> _static(String id, {Map<String, dynamic>? extra}) =>
    _order(
      id,
      extra: {
        'paymentMethod': 'bank_transfer_static',
        'status': 'awaiting_payment',
        ...?extra,
      },
    );

Map<String, dynamic> _old(String id) => _order(
  id,
  extra: {'paymentMethod': 'bank_transfer', 'status': 'awaiting_payment'},
);

void main() {
  late Database db;
  late OrdersApi api;
  late Directory images;
  // The order feed needs a staff session (staff-orders-feed-backend).
  late FeedSession feed;

  void open({
    Map<String, String?> env = const {'STATIC_QR_IMAGE': _qr},
    bool suspended = bankTransferSuspendedForNewOrders,
    bool withImagesDir = true,
  }) {
    db = openDatabase(':memory:');
    feed = feedSession(db);
    api = OrdersApi(
      db,
      shopSettings: ShopSettings(env),
      now: () => DateTime.utc(2026, 11, 19, 8, 0),
      staffGate: feed.gate,
      imagesDir: withImagesDir ? images : null,
      bankTransferSuspended: suspended,
    );
  }

  void putQr([String name = _qr]) =>
      File('${images.path}/$name').writeAsBytesSync([1, 2, 3]);

  setUp(() {
    images = Directory.systemTemp.createTempSync('static_qr_api_test');
    putQr();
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
  }) => Future.sync(
    () => api.handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: feed.withFeedSession(method, path, headers),
        body: body is String || body == null ? body : jsonEncode(body),
      ),
    ),
  );

  Future<dynamic> json(Response r) async => jsonDecode(await r.readAsString());
  int stored() =>
      db.select('SELECT COUNT(*) AS n FROM orders').first['n'] as int;

  void reopen({
    Map<String, String?> env = const {'STATIC_QR_IMAGE': _qr},
    bool suspended = bankTransferSuspendedForNewOrders,
    bool withImagesDir = true,
  }) {
    api.close();
    db.close();
    open(env: env, suspended: suspended, withImagesDir: withImagesDir);
  }

  group('POST bank_transfer_static', () {
    test('awaiting_payment -> 200, method as stored, no deadline', () async {
      final r = await send('POST', '/orders', body: _static('s1'));
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['paymentMethod'], 'bank_transfer_static');
      expect(o['paymentDueAt'], isNull);
      expect(o['status'], 'awaiting_payment');
      final raw = db.select(
        'SELECT payment_method, payment_due_at FROM orders',
      );
      expect(raw.single['payment_method'], 'bank_transfer_static');
      expect(raw.single['payment_due_at'], isNull);
      final list = await json(await send('GET', '/orders')) as List;
      expect((list.single as Map)['paymentMethod'], 'bank_transfer_static');
    });

    test('works with every BANK_* value unset', () async {
      reopen(env: {'STATIC_QR_IMAGE': _qr});
      final r = await send('POST', '/orders', body: _static('s1'));
      expect(r.statusCode, 200);
    });

    for (final status in ['preparing', 'paid', 'finished', 'cancelled']) {
      test('status $status -> 400', () async {
        final r = await send(
          'POST',
          '/orders',
          body: _static('s1', extra: {'status': status}),
        );
        expect(r.statusCode, 400);
        expect(stored(), 0);
      });
    }

    test('a total of 0 -> 400', () async {
      // The total comes from the menu (MENU-DB3): a 0-priced menu item.
      db.execute("UPDATE menu_items SET price = 0 WHERE id = 'tra-da'");
      final r = await send(
        'POST',
        '/orders',
        body: _static(
          's1',
          extra: {
            'items': [
              {'id': 'tra-da', 'name': 'Free', 'quantity': 1, 'price': 0},
            ],
          },
        ),
      );
      expect(r.statusCode, 400);
      expect(stored(), 0);
    });

    test('a body with paymentDueAt -> 400', () async {
      final r = await send(
        'POST',
        '/orders',
        body: _static('s1', extra: {'paymentDueAt': '2030-01-01T00:00:00Z'}),
      );
      expect(r.statusCode, 400);
      expect(stored(), 0);
    });

    test('cash and paid: cash with paid is 400, cash unchanged', () async {
      expect(
        (await send(
          'POST',
          '/orders',
          body: _order('c1', extra: {'status': 'paid'}),
        )).statusCode,
        400,
      );
      final r = await send('POST', '/orders', body: _order('c2'));
      expect(r.statusCode, 200);
      expect((await json(r))['paymentMethod'], 'cash');
    });

    test('an unknown method names the three valid ones', () async {
      final r = await send(
        'POST',
        '/orders',
        body: _order('x', extra: {'paymentMethod': 'card'}),
      );
      expect(r.statusCode, 400);
      expect(
        await r.readAsString(),
        'paymentMethod must be cash, bank_transfer or bank_transfer_static',
      );
    });

    final notSetUp = {
      'name unset': () => reopen(env: {}),
      'name invalid': () => reopen(env: {'STATIC_QR_IMAGE': 'QR Code.png'}),
      'file missing': () => reopen(env: {'STATIC_QR_IMAGE': 'other.png'}),
      'no images folder given': () => reopen(withImagesDir: false),
    };
    notSetUp.forEach((label, arrange) {
      test('static QR not set up ($label) -> 503, nothing stored', () async {
        arrange();
        final r = await send('POST', '/orders', body: _static('s1'));
        expect(r.statusCode, 503);
        expect(await r.readAsString(), 'Static QR transfer is not set up');
        expect(stored(), 0);
      });
    });

    test('the file removed after start -> 503 without a restart', () async {
      expect(
        (await send('POST', '/orders', body: _static('a'))).statusCode,
        200,
      );
      File('${images.path}/$_qr').deleteSync();
      final r = await send('POST', '/orders', body: _static('b'));
      expect(r.statusCode, 503);
      expect(await r.readAsString(), 'Static QR transfer is not set up');
      expect(stored(), 1);
    });

    test('a 400 wins over the 503 when the order is also invalid', () async {
      reopen(env: {});
      final r = await send(
        'POST',
        '/orders',
        body: _static('s1', extra: {'status': 'preparing'}),
      );
      expect(r.statusCode, 400);
    });
  });

  group('the old bank_transfer is suspended', () {
    test('POST -> 503 "Bank transfer is suspended", nothing stored', () async {
      reopen(env: {..._bankEnv, 'STATIC_QR_IMAGE': _qr});
      final r = await send('POST', '/orders', body: _old('t1'));
      expect(r.statusCode, 503);
      expect(await r.readAsString(), 'Bank transfer is suspended');
      expect(stored(), 0);
    });

    test('the suspension comes before "not set up"', () async {
      reopen(env: {});
      final r = await send('POST', '/orders', body: _old('t1'));
      expect(await r.readAsString(), 'Bank transfer is suspended');
    });

    test('a 400 still wins over the suspension', () async {
      final r = await send(
        'POST',
        '/orders',
        body: {..._old('t1'), 'status': 'preparing'},
      );
      expect(r.statusCode, 400);
    });

    test('the default is suspended', () {
      expect(bankTransferSuspendedForNewOrders, isTrue);
    });

    test('cash and static are unaffected', () async {
      expect(
        (await send('POST', '/orders', body: _order('c'))).statusCode,
        200,
      );
      expect(
        (await send('POST', '/orders', body: _static('s'))).statusCode,
        200,
      );
    });

    test('with the seam flipped the old POST works as before', () async {
      reopen(env: _bankEnv, suspended: false);
      final r = await send('POST', '/orders', body: _old('t1'));
      expect(r.statusCode, 200);
      final o = await json(r);
      expect(o['paymentMethod'], 'bank_transfer');
      expect(o['paymentDueAt'], '2026-11-19T08:05:00.000Z');
    });

    test('with the seam flipped, its own 503 still applies', () async {
      reopen(env: {}, suspended: false);
      final r = await send('POST', '/orders', body: _old('t1'));
      expect(r.statusCode, 503);
      expect(await r.readAsString(), 'Bank transfer is not set up');
      expect(stored(), 0);
    });

    test('an order stored as bank_transfer is still served', () async {
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, items_json, '
        "payment_method, payment_due_at) VALUES ('old', 'n', 'awaiting_payment', "
        "'2026-11-19T07:59:00.000', '[]', 'bank_transfer', "
        "'2026-11-19T08:04:00.000Z')",
      );
      final list = await json(await send('GET', '/orders')) as List;
      expect((list.single as Map)['paymentMethod'], 'bank_transfer');
    });
  });

  group('GET /payment-info', () {
    Future<Map> info() async {
      final r = await send('GET', '/payment-info');
      expect(r.statusCode, 200);
      expect(r.headers['cache-control'], 'no-store');
      return await json(r) as Map;
    }

    test(
      'image set up, no BANK_* -> transferEnabled false + the name',
      () async {
        expect(await info(), {'transferEnabled': false, 'staticQrImage': _qr});
      },
    );

    test('neither set up -> only transferEnabled', () async {
      reopen(env: {});
      expect(await info(), {'transferEnabled': false});
    });

    test('BANK_* set, image not -> the old reply unchanged', () async {
      reopen(env: _bankEnv);
      expect(await info(), {
        'transferEnabled': true,
        'bankName': 'Ngan hang Thu',
        'accountNumber': '1234567890',
        'accountName': 'LE VAN HUNG',
      });
    });

    test('both set -> both present', () async {
      reopen(env: {..._bankEnv, 'STATIC_QR_IMAGE': _qr});
      expect(await info(), {
        'transferEnabled': true,
        'bankName': 'Ngan hang Thu',
        'accountNumber': '1234567890',
        'accountName': 'LE VAN HUNG',
        'staticQrImage': _qr,
      });
    });

    test('invalid name, missing file, no folder -> key absent', () async {
      reopen(env: {'STATIC_QR_IMAGE': '../qr.png'});
      expect((await info()).containsKey('staticQrImage'), isFalse);
      reopen(env: {'STATIC_QR_IMAGE': 'nope.png'});
      expect((await info()).containsKey('staticQrImage'), isFalse);
      reopen(withImagesDir: false);
      expect((await info()).containsKey('staticQrImage'), isFalse);
    });

    test('a folder with the name -> key absent', () async {
      Directory('${images.path}/folder.png').createSync();
      reopen(env: {'STATIC_QR_IMAGE': 'folder.png'});
      expect((await info()).containsKey('staticQrImage'), isFalse);
    });

    test('a symbolic link with the name -> key absent', () async {
      Link('${images.path}/link.png').createSync('${images.path}/$_qr');
      reopen(env: {'STATIC_QR_IMAGE': 'link.png'});
      expect((await info()).containsKey('staticQrImage'), isFalse);
    });

    test('a file over 1 MiB -> key absent', () async {
      File('${images.path}/big.png')
          .writeAsBytesSync(List.filled(1024 * 1024 + 1, 0));
      reopen(env: {'STATIC_QR_IMAGE': 'big.png'});
      expect((await info()).containsKey('staticQrImage'), isFalse);
    });

    test('the file removed or added after start flips the answer', () async {
      expect((await info()).containsKey('staticQrImage'), isTrue);
      File('${images.path}/$_qr').deleteSync();
      expect((await info()).containsKey('staticQrImage'), isFalse);
      putQr();
      expect((await info())['staticQrImage'], _qr);
    });

    test('the request cannot change the answer', () async {
      final r = await send('GET', '/payment-info?staticQrImage=evil.png');
      expect((await json(r))['staticQrImage'], _qr);
    });
  });

  group('status paid', () {
    test('POST never accepts paid, for any method', () async {
      for (final extra in [
        {'status': 'paid'},
        {'status': 'paid', 'paymentMethod': 'cash'},
        {'status': 'paid', 'paymentMethod': 'bank_transfer'},
        {'status': 'paid', 'paymentMethod': 'bank_transfer_static'},
      ]) {
        final r = await send(
          'POST',
          '/orders',
          body: _order('p', extra: extra),
        );
        expect(r.statusCode, 400, reason: '$extra');
      }
      expect(stored(), 0);
    });

    test('paid is a known status in the list', () {
      expect(orderStatuses, contains(statusPaid));
      expect(statusPaid, 'paid');
    });

    Future<Response> patch(String id, String status) =>
        send('PATCH', '/orders/$id', body: {'status': status}, headers: _staff);

    test(
      'PATCH to paid is 200 for cash and for static (see '
      'orders_payment_static_transitions_test.dart for the full matrix)',
      () async {
        await send('POST', '/orders', body: _order('c'));
        await send('POST', '/orders', body: _static('s'));

        final cash = await patch('c', 'paid');
        expect(cash.statusCode, 200);
        final cashBody = await json(cash) as Map;
        expect(cashBody['status'], 'paid');
        expect(cashBody['paymentMethod'], 'cash');

        final staticResponse = await patch('s', 'paid');
        expect(staticResponse.statusCode, 200);
        final staticBody = await json(staticResponse) as Map;
        expect(staticBody['status'], 'paid');
        expect(staticBody['paymentMethod'], 'bank_transfer_static');

        final statuses = db.select('SELECT status FROM orders ORDER BY rowid');
        expect(statuses.map((r) => r['status']), ['paid', 'paid']);
      },
    );

    test('the staff check comes first, then the cancelled rule', () async {
      await send('POST', '/orders', body: _order('c'));
      expect(
        (await send('PATCH', '/orders/c', body: {'status': 'paid'})).statusCode,
        isNot(409),
      );
      await patch('c', 'cancelled');
      final r = await patch('c', 'paid');
      expect(r.statusCode, 409);
      expect(await r.readAsString(), "A cancelled order can't be changed");
    });

    test('PATCH to paid on an unknown id is 404', () async {
      expect((await patch('nope', 'paid')).statusCode, 404);
    });
  });
}
