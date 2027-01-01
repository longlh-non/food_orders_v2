import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/order_keys.dart';
import 'package:food_orders_backend/order_limits.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'customer_keys_helper.dart';
import 'staff_feed_helper.dart';

/// `order-key-backend`: schema step 13, the customer order key on
/// `POST /orders`, the key check on the three customer routes, and
/// `GET /my-orders` with its stream and caps (decisions PS-4 to PS-9, PS-16).

// Obviously fake bank details.
const _bankEnv = <String, String?>{
  'BANK_BIN': '000000',
  'BANK_ACCOUNT': '1234567890',
  'BANK_ACCOUNT_NAME': 'LE VAN HUNG',
  'BANK_NAME': 'Ngan hang Thu',
};

const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _staff = {'x-staff-id': _staffId, 'x-staff-password': _staffPassword};

/// A well-formed key no order has.
final _unknownKey = 'Z' * 43;

Map<String, dynamic> _order(String id, {bool transfer = false}) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 2, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-12-04T12:00:00.000',
  if (transfer) 'paymentMethod': 'bank_transfer',
};

String _sha256Hex(String key) => sha256.convert(utf8.encode(key)).toString();

/// Polls until [done] is true, for at most 2 s (no fixed sleeps).
Future<void> _waitFor(bool Function() done) async {
  final end = DateTime.now().add(const Duration(seconds: 2));
  while (!done() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'condition not reached in 2 s');
}

class _CapturedStderr implements Stdout {
  final lines = <String>[];
  @override
  void writeln([Object? object = '']) => lines.add('$object');
  @override
  void write(Object? object) => lines.add('$object');
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// One customer stream over a real socket. Each has its own [HttpClient],
/// so [close] really closes that one connection.
class _Stream {
  _Stream._(this._client, this.response, this.body, this._frames);

  final HttpClient _client;
  final HttpClientResponse response;

  /// The body of a refused (non-200) stream; null for a 200.
  final String? body;
  final StreamIterator<String>? _frames;

  int get statusCode => response.statusCode;

  static Future<_Stream> open(Uri base, Object? keys) async {
    final client = HttpClient();
    final request = await client.getUrl(base.resolve('/my-orders/stream'));
    if (keys != null) request.headers.set(orderKeysHeader, keys);
    final response = await request.close();
    if (response.statusCode != 200) {
      final body = await utf8.decodeStream(response);
      client.close(force: true);
      return _Stream._(client, response, body, null);
    }
    final frames = StreamIterator(
      response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .where((line) => line.isNotEmpty),
    );
    return _Stream._(client, response, null, frames);
  }

  Future<String> next() async {
    final has = await _frames!.moveNext().timeout(const Duration(seconds: 5));
    expect(has, isTrue, reason: 'stream closed early');
    return _frames.current;
  }

  /// The next `data:` frame, decoded (pings are skipped).
  Future<Map> nextEvent() async {
    while (true) {
      final frame = await next();
      if (frame.startsWith('data: ')) {
        return jsonDecode(frame.substring('data: '.length)) as Map;
      }
    }
  }

  void close() => _client.close(force: true);
}

void main() {
  late Database db;
  late OrdersApi api;
  late CustomerStreamSlots slots;
  // The order feed needs a staff session (staff-orders-feed-backend).
  late FeedSession feed;
  var clock = DateTime.utc(2026, 12, 4, 8, 0);

  void open({CustomerStreamSlots? streamSlots}) {
    clock = DateTime.utc(2026, 12, 4, 8, 0);
    db = openDatabase(':memory:');
    slots = streamSlots ?? CustomerStreamSlots();
    feed = feedSession(db, id: _staffId, password: _staffPassword);
    api = OrdersApi(
      db,
      shopSettings: ShopSettings(_bankEnv),
      now: () => clock,
      bankTransferSuspended: false,
      staffGate: feed.gate,
      customerStreamSlots: slots,
      // "two orders never share a key" posts 30 orders from one test
      // client: above the per-client limit of 20 (order-abuse-limits).
      orderLimits: const OrderLimits(ordersPerClient: 1000),
    );
  }

  setUp(open);
  tearDown(() async {
    await api.close();
    db.close();
  });

  Future<Response> send(
    String method,
    String path, {
    Object? body,
    Map<String, Object>? headers,
  }) => Future.sync(
    () => api.handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        // The order feed gets the staff session; any other route only what
        // the test passed.
        headers: method == 'GET' && isFeedPath(path)
            ? {staffSessionHeader: feed.token, ...?headers}
            : headers,
        body: body is String || body == null ? body : jsonEncode(body),
      ),
    ),
  );

  Future<dynamic> json(Response r) async => jsonDecode(await r.readAsString());

  /// Places [order] and returns the whole reply.
  Future<Map> placeReply(Map<String, dynamic> order) async {
    final r = await send('POST', '/orders', body: order);
    expect(r.statusCode, 200);
    return await json(r) as Map;
  }

  /// Places [order] and returns its customer key.
  Future<String> place(Map<String, dynamic> order) async =>
      (await placeReply(order))['customerKey'] as String;

  Map<String, Object?> row(String id) =>
      Map.of(db.select('SELECT * FROM orders WHERE id = ?', [id]).single);

  int logCount() =>
      db.select('SELECT COUNT(*) AS n FROM order_status_log').first['n'] as int;

  Future<String> unknownIdBody() async {
    final r = await send(
      'POST',
      '/orders/no-such-order/switch-to-cash',
      headers: {orderKeyHeader: _unknownKey},
    );
    expect(r.statusCode, 404);
    return r.readAsString();
  }

  group('schema step 13', () {
    test('a version 12 database with orders migrates; old rows get NULL; '
        'a second run does nothing', () {
      final v12 = openDatabase(':memory:');
      addTearDown(v12.close);
      v12.execute('DROP INDEX orders_customer_key_hash');
      v12.execute('ALTER TABLE orders DROP COLUMN customer_key_hash');
      // Step 14 runs again.
      v12.execute('DROP TABLE menu_name_translations'); // step 15 again
      v12.execute('ALTER TABLE orders DROP COLUMN payment_finished_at');
      v12.userVersion = 12;
      for (final id in ['o1', 'o2']) {
        v12.execute(
          'INSERT INTO orders (id, customer_name, status, placed_at, '
          "items_json) VALUES (?, 'N', 'preparing', "
          "'2026-12-01T10:00:00', '[]')",
          [id],
        );
      }

      migrate(v12);

      expect(v12.userVersion, 15);
      final rows = v12.select(
        'SELECT id, customer_key_hash FROM orders ORDER BY rowid',
      );
      expect(rows.map((r) => r['id']), ['o1', 'o2']);
      expect(rows.map((r) => r['customer_key_hash']), everyElement(isNull));
      final index = v12
          .select(
            "SELECT sql FROM sqlite_master WHERE type = 'index' "
            "AND name = 'orders_customer_key_hash'",
          )
          .single['sql'];
      expect(index, contains('UNIQUE'));

      final before = v12.select('SELECT rowid, * FROM orders').toList();
      migrate(v12);
      expect(v12.userVersion, 15);
      expect(v12.select('SELECT rowid, * FROM orders').toList(), before);
    });

    test('the unique index allows many NULLs and refuses a repeated hash', () {
      for (final id in ['a', 'b']) {
        db.execute(
          'INSERT INTO orders (id, customer_name, status, placed_at, '
          "items_json) VALUES (?, 'N', 'preparing', '2026-12-01T10:00', '[]')",
          [id],
        );
      }
      db.execute("UPDATE orders SET customer_key_hash = 'h' WHERE id = 'a'");
      expect(
        () => db.execute(
          "UPDATE orders SET customer_key_hash = 'h' WHERE id = 'b'",
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('the step 13 comment carries the dated-backup note', () {
      final source = File('lib/database.dart').readAsStringSync();
      final start = source.indexOf('// Step 13');
      final end = source.indexOf('if (db.userVersion < 13)');
      expect(start, greaterThan(0));
      expect(source.substring(start, end), contains('dated backup'));
    });
  });

  group('POST /orders and the key', () {
    test('the reply is the stored order plus a 43-character base64url '
        'customerKey, never cached', () async {
      final r = await send('POST', '/orders', body: _order('1'));
      expect(r.statusCode, 200);
      expect(r.headers['cache-control'], 'no-store');
      final reply = await json(r) as Map;
      final key = reply['customerKey'] as String;
      expect(key, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(base64Url.decode('$key='), hasLength(32));

      final list = await json(await send('GET', '/orders')) as List;
      expect(list.single, withoutKey(reply));
      expect((list.single as Map).containsKey('customerKey'), isFalse);
      expect(jsonEncode(list), isNot(contains(_sha256Hex(key))));
      expect(jsonEncode(list), isNot(contains('customer_key_hash')));
    });

    test('two orders never share a key', () async {
      final keys = <String>{};
      for (var i = 0; i < 30; i++) {
        keys.add(await place(_order('o$i')));
      }
      expect(keys, hasLength(30));
    });

    test(
      'only the SHA-256 hex is stored; no column anywhere holds the key '
      'in any form, and the hash is only in orders.customer_key_hash',
      () async {
        final key = await place(_order('1', transfer: true));
        // Some activity that writes to the status log too.
        final r = await send(
          'POST',
          '/orders/1/switch-to-cash',
          headers: {orderKeyHeader: key},
        );
        expect(r.statusCode, 200);

        final hash = _sha256Hex(key);
        expect(row('1')['customer_key_hash'], hash);
        expect(hashOrderKey(key), hash);

        final bytes = base64Url.decode('$key=');
        final forms = {
          key,
          base64Url.encode(bytes),
          base64.encode(bytes),
          bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        };
        final tables = db
            .select("SELECT name FROM sqlite_master WHERE type = 'table'")
            .map((r) => r['name'] as String);
        for (final table in tables) {
          for (final stored in db.select('SELECT * FROM "$table"')) {
            for (final column in stored.keys) {
              final value = '${stored[column]}';
              for (final form in forms) {
                expect(value, isNot(contains(form)), reason: '$table.$column');
              }
              if (!(table == 'orders' && column == 'customer_key_hash')) {
                expect(value, isNot(contains(hash)), reason: '$table.$column');
              }
            }
          }
        }
      },
    );
  });

  group('no stream event ever carries the key', () {
    late HttpServer server;
    late Uri base;

    setUp(() async {
      server = await io.serve(api.handler, InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');
    });
    tearDown(() => server.close(force: true));

    test('/orders/stream: the published order is the reply minus the key, '
        'and a later change has no key either', () async {
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final streamRequest = await client.getUrl(base.resolve('/orders/stream'));
      streamRequest.headers.set(staffSessionHeader, feed.token);
      final streamResponse = await streamRequest.close();
      final frames = StreamIterator(
        streamResponse
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .where((l) => l.isNotEmpty),
      );
      Future<String> next() async {
        expect(
          await frames.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return frames.current;
      }

      expect(await next(), ': connected');

      final post = await client.postUrl(base.resolve('/orders'));
      post.headers.contentType = ContentType.json;
      post.write(jsonEncode(_order('42')));
      final postResponse = await post.close();
      final reply = jsonDecode(await utf8.decodeStream(postResponse)) as Map;
      final key = reply['customerKey'] as String;

      final created = await next();
      expect(created, isNot(contains(key)));
      expect(created, isNot(contains(_sha256Hex(key))));
      expect(created, isNot(contains('customerKey')));
      expect(jsonDecode(created.substring('data: '.length)), withoutKey(reply));

      await send(
        'PATCH',
        '/orders/42',
        body: {'status': 'finished'},
        headers: _staff,
      );
      final changed = await next();
      expect(changed, isNot(contains(key)));
      expect(changed, isNot(contains('customerKey')));
      await frames.cancel();
    });

    test('/my-orders/stream: events carry no key', () async {
      final key = await place(_order('a'));
      final s = await _Stream.open(base, key);
      addTearDown(s.close);
      expect(s.statusCode, 200);
      expect(await s.next(), ': connected');
      await send(
        'PATCH',
        '/orders/a',
        body: {'status': 'finished'},
        headers: _staff,
      );
      final event = await s.nextEvent();
      expect(event['id'], 'a');
      expect(event.containsKey('customerKey'), isFalse);
      expect(jsonEncode(event), isNot(contains(key)));
      expect(jsonEncode(event), isNot(contains(_sha256Hex(key))));
    });
  });

  group('the key on switch-to-cash, renew-payment and payment-qr', () {
    // An overdue transfer order the sweep has not reached: with the right
    // key every route would act on it (the lazy check cancels it first).
    Future<String> overdue(String id) async {
      final key = await place(_order(id, transfer: true));
      clock = clock.add(const Duration(minutes: 6));
      return key;
    }

    final routes = [
      ('POST', 'switch-to-cash'),
      ('POST', 'renew-payment'),
      ('GET', 'payment-qr'),
    ];

    test('the right key: today\'s behaviour', () async {
      final a = await place(_order('a', transfer: true));
      final b = await place(_order('b', transfer: true));
      final qr = await send(
        'GET',
        '/orders/a/payment-qr',
        headers: {orderKeyHeader: a},
      );
      expect(qr.statusCode, 200);
      expect((await json(qr) as Map)['amount'], 50000);

      final switched = await send(
        'POST',
        '/orders/a/switch-to-cash',
        headers: {orderKeyHeader: a},
      );
      expect(switched.statusCode, 200);
      expect((await json(switched) as Map)['paymentMethod'], 'cash');

      clock = clock.add(const Duration(minutes: 6));
      expect(api.expireOverdue(), 1);
      final renewed = await send(
        'POST',
        '/orders/b/renew-payment',
        headers: {orderKeyHeader: b},
      );
      expect(renewed.statusCode, 200);
      expect((await json(renewed) as Map)['status'], 'awaiting_payment');
    });

    for (final (method, route) in routes) {
      test('$route: no header, a wrong key, another order\'s key, a '
          'malformed key or two keys -> the unknown-id 404, order unchanged '
          '(not even expired), nothing logged', () async {
        final other = await place(_order('other'));
        final key = await overdue('t');
        final notFound = await unknownIdBody();
        final before = row('t');
        final logs = logCount();

        final bad = <String, Map<String, Object>?>{
          'no header': null,
          'wrong key': {orderKeyHeader: _unknownKey},
          "another order's key": {orderKeyHeader: other},
          '42 characters': {orderKeyHeader: key.substring(1)},
          '44 characters': {orderKeyHeader: '${key}A'},
          'a + character': {orderKeyHeader: '+${key.substring(1)}'},
          'padded': {orderKeyHeader: '${key.substring(1)}='},
          'empty': {orderKeyHeader: ''},
          'the key twice in one header': {orderKeyHeader: '$key,$key'},
          'the header repeated': {
            orderKeyHeader: [key, key],
          },
          'in the URL instead': null,
        };
        for (final MapEntry(key: label, value: headers) in bad.entries) {
          final path = label == 'in the URL instead'
              ? '/orders/t/$route?key=$key&x-order-key=$key'
              : '/orders/t/$route';
          final r = await send(method, path, headers: headers);
          expect(r.statusCode, 404, reason: label);
          final text = await r.readAsString();
          expect(text, notFound, reason: label);
          expect(text, isNot(contains(key)), reason: label);
        }
        expect(row('t'), before);
        expect(row('t')['status'], 'awaiting_payment');
        expect(logCount(), logs);

        // And the right key does reach the order.
        final r = await send(
          method,
          '/orders/t/$route',
          headers: {orderKeyHeader: key},
        );
        expect(r.statusCode, route == 'payment-qr' ? 409 : 200);
      });

      test('$route: an order stored before step 13 (no hash) -> 404, '
          'unchanged', () async {
        db.execute(
          'INSERT INTO orders (id, customer_name, status, placed_at, '
          'items_json, payment_method, payment_due_at) VALUES '
          "('old', 'N', 'awaiting_payment', '2026-12-04T12:00:00.000', "
          '\'[{"id":"xoi-thit","name":"Xôi thịt","quantity":1,"price":25000}]\', '
          "'bank_transfer', '2026-12-04T08:00:00.000Z')",
        );
        clock = clock.add(const Duration(minutes: 1));
        final before = row('old');
        for (final headers in [
          null,
          {orderKeyHeader: _unknownKey},
        ]) {
          final r = await send(method, '/orders/old/$route', headers: headers);
          expect(r.statusCode, 404);
          expect(await r.readAsString(), await unknownIdBody());
        }
        expect(row('old'), before);
        expect(logCount(), 0);
      });

      test('$route: an unknown id with a real key of another order -> '
          'the same 404', () async {
        final key = await place(_order('a', transfer: true));
        final r = await send(
          method,
          '/orders/nope/$route',
          headers: {orderKeyHeader: key},
        );
        expect(r.statusCode, 404);
        expect(await r.readAsString(), await unknownIdBody());
      });
    }

    test('the staff routes need no key and stay as they were', () async {
      await place(_order('a', transfer: true));
      await place(_order('b', transfer: true));
      final confirm = await send(
        'POST',
        '/orders/a/confirm-payment',
        headers: _staff,
      );
      expect(confirm.statusCode, 200);
      final staffSwitch = await send(
        'POST',
        '/orders/b/staff-switch-to-cash',
        headers: _staff,
      );
      expect(staffSwitch.statusCode, 200);
      final logged = db.select(
        "SELECT actor_kind FROM order_status_log WHERE via = 'switch-to-cash'",
      );
      expect(logged, isEmpty);
    });

    test('the customer routes still log actor customer', () async {
      final key = await place(_order('a', transfer: true));
      await send(
        'POST',
        '/orders/a/switch-to-cash',
        headers: {orderKeyHeader: key},
      );
      final logged = db
          .select("SELECT * FROM order_status_log WHERE via = 'switch-to-cash'")
          .single;
      expect(logged['actor_kind'], 'customer');
      expect(logged['session_id'], isNull);
    });
  });

  group('GET /my-orders', () {
    test('exactly the orders of the given keys, newest first, unknown keys '
        'skipped, never cached, no key in the reply', () async {
      final a = await place(_order('a'));
      await place(_order('b'));
      final c = await place(_order('c'));
      final logs = logCount();
      final r = await send(
        'GET',
        '/my-orders',
        headers: {orderKeysHeader: '$a,$_unknownKey,$c'},
      );
      expect(r.statusCode, 200);
      expect(r.headers['cache-control'], 'no-store');
      expect(r.headers['content-type'], contains('application/json'));
      final text = await r.readAsString();
      final list = jsonDecode(text) as List;
      expect(list.map((o) => (o as Map)['id']), ['c', 'a']);
      final all = await json(await send('GET', '/orders')) as List;
      expect(list, [all[0], all[2]]);
      expect(text, isNot(contains('customerKey')));
      expect(text, isNot(contains(a)));
      expect(text, isNot(contains(_sha256Hex(a))));
      expect(logCount(), logs, reason: 'GET /my-orders writes nothing');
    });

    test('no key matches -> 200 with an empty list', () async {
      await place(_order('a'));
      final r = await send(
        'GET',
        '/my-orders',
        headers: {orderKeysHeader: _unknownKey},
      );
      expect(r.statusCode, 200);
      expect(await json(r), isEmpty);
    });

    test('20 keys are allowed', () async {
      final keys = [for (var i = 0; i < 20; i++) await place(_order('o$i'))];
      final r = await send(
        'GET',
        '/my-orders',
        headers: {orderKeysHeader: keys.join(',')},
      );
      expect(r.statusCode, 200);
      expect(await json(r), hasLength(20));
    });

    test('an order from before step 13 is never listed', () async {
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, '
        "items_json) VALUES ('old', 'N', 'preparing', '2026-12-01T10:00', "
        "'[]')",
      );
      final r = await send(
        'GET',
        '/my-orders',
        headers: {orderKeysHeader: _unknownKey},
      );
      expect(await json(r), isEmpty);
    });

    group('400 with a fixed text for a bad header', () {
      final key = 'a' * 43;
      final other = 'b' * 43;
      final cases = <String, Map<String, Object>?>{
        'missing': null,
        'empty': {orderKeysHeader: ''},
        '21 keys': {
          orderKeysHeader: [
            for (var i = 0; i < 21; i++) i.toString().padLeft(43, 'k'),
          ].join(','),
        },
        'a duplicate': {orderKeysHeader: '$key,$other,$key'},
        '42 characters': {orderKeysHeader: key.substring(1)},
        '44 characters': {orderKeysHeader: '${key}a'},
        'a + character': {orderKeysHeader: '+${key.substring(1)}'},
        'a / character': {orderKeysHeader: '/${key.substring(1)}'},
        'padding': {orderKeysHeader: '${key.substring(1)}='},
        'a blank between commas': {orderKeysHeader: '$key,,$other'},
        'a trailing comma': {orderKeysHeader: '$key,'},
        'a space after the comma': {orderKeysHeader: '$key, $other'},
        'the header repeated': {
          orderKeysHeader: [key, other],
        },
      };
      for (final MapEntry(key: label, value: headers) in cases.entries) {
        test(label, () async {
          final r = await send('GET', '/my-orders', headers: headers);
          expect(r.statusCode, 400);
          final text = await r.readAsString();
          expect(text, badOrderKeysMessage);
          expect(text, isNot(contains(key)));
        });
      }
    });
  });

  group('GET /my-orders/stream', () {
    late HttpServer server;
    late Uri base;

    Future<void> serve() async {
      server = await io.serve(api.handler, InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');
    }

    setUp(serve);
    tearDown(() => server.close(force: true));

    Future<void> finish(String id) async {
      final r = await send(
        'PATCH',
        '/orders/$id',
        body: {'status': 'finished'},
        headers: _staff,
      );
      expect(r.statusCode, 200);
    }

    test('400 before the hijack, with the fixed text; no slot taken', () async {
      for (final keys in [null, '', 'x' * 42, '${'a' * 43},${'a' * 43}']) {
        final s = await _Stream.open(base, keys);
        expect(s.statusCode, 400, reason: '$keys');
        expect(s.body, badOrderKeysMessage);
        expect(
          s.response.headers.contentType?.mimeType,
          isNot('text/event-stream'),
        );
      }
      expect(slots.openStreams, 0);
    });

    test('only unknown keys -> 404 with the per-order routes\' body, before '
        'the hijack; no slot taken', () async {
      await place(_order('a'));
      final s = await _Stream.open(base, '$_unknownKey,${'Y' * 43}');
      expect(s.statusCode, 404);
      expect(s.body, await unknownIdBody());
      expect(slots.openStreams, 0);
    });

    test('200 SSE with the events of its own orders only', () async {
      final a = await place(_order('a'));
      await place(_order('b'));
      final s = await _Stream.open(base, a);
      addTearDown(s.close);
      expect(s.statusCode, 200);
      expect(s.response.headers.contentType?.mimeType, 'text/event-stream');
      expect(await s.next(), ': connected');

      await finish('b'); // not written to this stream
      await finish('a');
      final event = await s.nextEvent();
      expect(event['id'], 'a');
      expect(event['status'], 'finished');
    });

    test('one known and one unknown key -> 200, events of the known order '
        'only', () async {
      final a = await place(_order('a'));
      await place(_order('b'));
      final s = await _Stream.open(base, '$_unknownKey,$a');
      addTearDown(s.close);
      expect(s.statusCode, 200);
      expect(await s.next(), ': connected');
      await finish('b');
      await finish('a');
      expect((await s.nextEvent())['id'], 'a');
    });

    test('per order: three streams listing A pass, a fourth gets 503 (also '
        'with B in it), a stream of B alone passes, and closing one of A\'s '
        'frees a place', () async {
      final a = await place(_order('a'));
      final b = await place(_order('b'));
      final open = <_Stream>[];
      addTearDown(() {
        for (final s in open) {
          s.close();
        }
      });
      for (var i = 0; i < 3; i++) {
        final s = await _Stream.open(base, a);
        open.add(s);
        expect(s.statusCode, 200, reason: 'stream $i');
        expect(await s.next(), ': connected');
      }
      expect(slots.openFor('a'), 3);

      for (final keys in [a, '$b,$a']) {
        final s = await _Stream.open(base, keys);
        expect(s.statusCode, 503);
        expect(s.body, 'Too many open streams');
      }
      expect(slots.openStreams, 3);
      expect(slots.openFor('b'), 0);

      final onlyB = await _Stream.open(base, b);
      open.add(onlyB);
      expect(onlyB.statusCode, 200);
      expect(await onlyB.next(), ': connected');

      open.first.close();
      await _waitFor(() => slots.openFor('a') == 2);
      final again = await _Stream.open(base, a);
      open.add(again);
      expect(again.statusCode, 200);
    });

    test('in total (cap injected small): the next stream gets 503, a refused '
        'one holds no slot, a closed one frees its slot, and every counter '
        'returns to zero', () async {
      await server.close(force: true);
      await api.close();
      db.close();
      open(streamSlots: CustomerStreamSlots(maxTotal: 2));
      await serve();

      final a = await place(_order('a'));
      final b = await place(_order('b'));
      final c = await place(_order('c'));
      final sa = await _Stream.open(base, a);
      final sb = await _Stream.open(base, b);
      addTearDown(sa.close);
      addTearDown(sb.close);
      expect([sa.statusCode, sb.statusCode], [200, 200]);
      await sa.next();
      await sb.next();

      final refused = await _Stream.open(base, c);
      expect(refused.statusCode, 503);
      expect(refused.body, 'Too many open streams');
      final missing = await _Stream.open(base, _unknownKey);
      expect(missing.statusCode, 404);
      final bad = await _Stream.open(base, 'nope');
      expect(bad.statusCode, 400);
      expect(slots.openStreams, 2);
      expect(slots.openFor('c'), 0);

      sa.close();
      await _waitFor(() => slots.openStreams == 1);
      expect(slots.openFor('a'), 0);
      final sc = await _Stream.open(base, c);
      addTearDown(sc.close);
      expect(sc.statusCode, 200);
      await sc.next();

      sb.close();
      sc.close();
      await _waitFor(() => slots.openStreams == 0);
      for (final id in ['a', 'b', 'c']) {
        expect(slots.openFor(id), 0, reason: id);
      }
    });
  });

  group('CustomerStreamSlots', () {
    test('release counts once, however often it is called', () {
      final s = CustomerStreamSlots(maxPerOrder: 1, maxTotal: 5);
      final slot = s.tryOpen({'a', 'b'})!;
      expect(s.tryOpen({'a'}), isNull);
      slot
        ..release()
        ..release();
      expect(s.openStreams, 0);
      expect(s.openFor('a'), 0);
      expect(s.tryOpen({'a'}), isNotNull);
      expect(s.openStreams, 1);
    });
  });

  test('the key appears in no log line (request log or stderr) and no '
      'error body', () async {
    final printed = <String>[];
    final captured = _CapturedStderr();
    final handler = const Pipeline()
        .addMiddleware(logRequests())
        .addHandler(api.handler);
    Future<Response> go(
      String method,
      String path, {
      Object? body,
      Map<String, Object>? headers,
    }) => Future.sync(
      () => handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
      ),
    );

    late String key;
    final bodies = <String>[];
    await IOOverrides.runZoned(
      () => runZoned(
        () async {
          final placed = await go(
            'POST',
            '/orders',
            body: _order('t', transfer: true),
          );
          key =
              (jsonDecode(await placed.readAsString()) as Map)['customerKey']
                  as String;
          // A stored order with the key's sibling whose items can't be read,
          // so payment-qr logs its fixed line.
          final brokenKey = 'B' * 43;
          db.execute(
            'INSERT INTO orders (id, customer_name, status, placed_at, '
            'items_json, payment_method, payment_due_at, customer_key_hash) '
            "VALUES ('broken', 'N', 'awaiting_payment', "
            "'2026-12-04T12:00:00.000', '{bad', 'bank_transfer', "
            "'2026-12-04T09:00:00.000Z', ?)",
            [hashOrderKey(brokenKey)],
          );
          for (final r in [
            await go(
              'GET',
              '/orders/t/payment-qr',
              headers: {orderKeyHeader: key},
            ),
            await go(
              'GET',
              '/orders/t/payment-qr',
              headers: {orderKeyHeader: '${key}x'},
            ),
            await go(
              'POST',
              '/orders/x/switch-to-cash',
              headers: {orderKeyHeader: key},
            ),
            await go(
              'POST',
              '/orders/t/renew-payment',
              headers: {orderKeyHeader: key},
            ),
            await go('GET', '/my-orders', headers: {orderKeysHeader: key}),
            await go(
              'GET',
              '/my-orders',
              headers: {orderKeysHeader: '$key,$key'},
            ),
            await go('GET', '/my-orders', headers: {orderKeysHeader: '$key,'}),
            await go(
              'GET',
              '/my-orders/stream',
              headers: {orderKeysHeader: '$key '},
            ),
            await go(
              'GET',
              '/orders/broken/payment-qr',
              headers: {orderKeyHeader: brokenKey},
            ),
            await go(
              'POST',
              '/orders/t/switch-to-cash',
              headers: {orderKeyHeader: key},
            ),
          ]) {
            if (r.statusCode != 200) bodies.add(await r.readAsString());
          }
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      ),
      stderr: () => captured,
    );

    final log = [...printed, ...captured.lines].join('\n');
    expect(printed, isNotEmpty, reason: 'logRequests wrote its lines');
    expect(captured.lines.join(), contains('"broken"'));
    expect(bodies, isNotEmpty);
    for (final secret in [key, _sha256Hex(key), 'B' * 43]) {
      expect(log, isNot(contains(secret)));
      for (final body in bodies) {
        expect(body, isNot(contains(secret)));
      }
    }
  });

  test('a cross-origin preflight does not allow x-order-key or '
      'x-order-keys', () async {
    for (final path in ['/orders/o1/switch-to-cash', '/my-orders']) {
      final r = await send(
        'OPTIONS',
        path,
        headers: {
          'origin': 'https://evil.example',
          'access-control-request-method': 'GET',
          'access-control-request-headers': 'x-order-key, x-order-keys',
        },
      );
      final allowed = (r.headers['access-control-allow-headers'] ?? '')
          .toLowerCase();
      expect(allowed, isNot(contains('x-order-key')), reason: path);
    }
  });
}
