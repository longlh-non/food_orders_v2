// The abuse limits on `POST /orders` and the customer stream backstop
// (order-abuse-limits-backend, decisions PS-12 to PS-16 and PS-23): the
// per-client rate limit, the global ceiling with its reservation, the
// body-read deadline, the unpaid static cap and the per-address stream cap.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

import 'client_peer_helper.dart';
import 'staff_feed_helper.dart';

const _qr = 'qr-thanh-toan.png';

Map<String, dynamic> _order(String id, {bool static = false}) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-12-05T08:00:00.000',
  if (static) 'paymentMethod': 'bank_transfer_static',
};

/// Polls until [done] is true, for at most 2 s (no fixed sleeps).
Future<void> _waitFor(bool Function() done) async {
  final end = DateTime.now().add(const Duration(seconds: 2));
  while (!done() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'condition not reached in 2 s');
}

void main() {
  late Database db;
  late OrdersApi api;
  late FeedSession feed;
  late Directory images;
  late List<String> logged;
  late DateTime clock;
  late CustomerStreamSlots slots;

  void open({
    OrderLimits limits = const OrderLimits(),
    CustomerStreamSlots? streamSlots,
  }) {
    clock = DateTime.utc(2026, 12, 5, 8, 0);
    db = openDatabase(':memory:');
    feed = feedSession(db);
    logged = [];
    slots = streamSlots ?? CustomerStreamSlots();
    api = OrdersApi(
      db,
      shopSettings: ShopSettings({'STATIC_QR_IMAGE': _qr}),
      imagesDir: images,
      now: () => clock,
      staffGate: feed.gate,
      orderLimits: limits,
      customerStreamSlots: slots,
      log: logged.add,
    );
  }

  Future<void> reopen({
    OrderLimits limits = const OrderLimits(),
    CustomerStreamSlots? streamSlots,
  }) async {
    await api.close();
    db.close();
    open(limits: limits, streamSlots: streamSlots);
  }

  setUp(() {
    images = Directory.systemTemp.createTempSync('abuse_limits_test');
    File('${images.path}/$_qr').writeAsBytesSync([1, 2, 3]);
    open();
  });
  tearDown(() async {
    await api.close();
    db.close();
    images.deleteSync(recursive: true);
  });

  /// `POST /orders` from [peer] (a direct TCP peer, as `shelf_io` reports
  /// it). [body] is a map (JSON-encoded), a string, or a byte stream.
  Future<Response> post(
    Object body, {
    String? peer = '203.0.113.1',
    String? forwardedFor,
  }) => Future.sync(
    () => api.handler(
      Request(
        'POST',
        Uri.parse('http://localhost/orders'),
        headers: {'x-forwarded-for': ?forwardedFor},
        body: body is Map ? jsonEncode(body) : body,
        context: peerContext(peer),
      ),
    ),
  );

  Future<Response> staff(String method, String path, [Object? body]) =>
      Future.sync(
        () => api.handler(
          Request(
            method,
            Uri.parse('http://localhost$path'),
            headers: {staffSessionHeader: feed.token},
            body: body == null ? null : jsonEncode(body),
          ),
        ),
      );

  int storedOrders() =>
      db.select('SELECT COUNT(*) AS n FROM orders').first['n'] as int;

  Future<void> expectTooMany(Response r, {String? retryAfter}) async {
    expect(r.statusCode, 429);
    expect(await r.readAsString(), 'Too many orders, try again later');
    final header = r.headers['retry-after'];
    expect(header, isNotNull);
    expect(int.parse(header!), greaterThanOrEqualTo(1));
    if (retryAfter != null) expect(header, retryAfter);
  }

  group('per-client rate limit (3 per 10 minutes injected)', () {
    setUp(
      () => reopen(
        limits: const OrderLimits(ordersPerClient: 3, globalCeiling: 1000),
      ),
    );

    test('the 3rd POST passes, the 4th is 429 with Retry-After; after the '
        'window it passes again', () async {
      for (var i = 0; i < 3; i++) {
        expect((await post(_order('o$i'))).statusCode, 200);
      }
      await expectTooMany(await post(_order('o3')), retryAfter: '600');
      clock = clock.add(const Duration(minutes: 4));
      await expectTooMany(await post(_order('o3')), retryAfter: '360');
      clock = clock.add(const Duration(minutes: 6));
      expect((await post(_order('o3'))).statusCode, 200);
    });

    test('a 400, a 409 and a 503 count too', () async {
      expect((await post('not json')).statusCode, 400);
      expect((await post(_order('a'))).statusCode, 200);
      expect((await post(_order('a'))).statusCode, 409);
      await expectTooMany(await post(_order('b')));
      expect(storedOrders(), 1);
    });

    test('a 429 is not counted: posting while refused does not push the '
        'window out', () async {
      for (var i = 0; i < 3; i++) {
        expect((await post(_order('o$i'))).statusCode, 200);
      }
      clock = clock.add(const Duration(minutes: 5));
      for (var i = 0; i < 10; i++) {
        await expectTooMany(await post(_order('x$i')));
      }
      clock = clock.add(const Duration(minutes: 5));
      for (var i = 0; i < 3; i++) {
        expect((await post(_order('n$i'))).statusCode, 200, reason: 'n$i');
      }
      await expectTooMany(await post(_order('n3')));
    });

    test('another address is unaffected', () async {
      for (var i = 0; i < 3; i++) {
        expect((await post(_order('o$i'))).statusCode, 200);
      }
      await expectTooMany(await post(_order('o3')));
      expect(
        (await post(_order('other'), peer: '203.0.113.2')).statusCode,
        200,
      );
    });

    test('the limiter answers before the body is read', () async {
      for (var i = 0; i < 3; i++) {
        expect((await post(_order('o$i'))).statusCode, 200);
      }
      var touched = false;
      final body = StreamController<List<int>>(onListen: () => touched = true);
      // Never awaited: with no listener, close() never completes.
      addTearDown(() => unawaited(body.close()));
      await expectTooMany(await post(body.stream));
      expect(touched, isFalse);
    });

    test('behind a trusted proxy each forwarded address has its own bucket; '
        'a forged header from an untrusted peer is ignored', () async {
      for (var i = 0; i < 3; i++) {
        final r = await post(
          _order('p$i'),
          peer: '127.0.0.1',
          forwardedFor: '198.51.100.1',
        );
        expect(r.statusCode, 200);
      }
      await expectTooMany(
        await post(
          _order('p3'),
          peer: '127.0.0.1',
          forwardedFor: '198.51.100.1',
        ),
      );
      // The proxy itself and another forwarded client are other buckets.
      expect(
        (await post(
          _order('q'),
          peer: '127.0.0.1',
          forwardedFor: '198.51.100.1, 198.51.100.2',
        )).statusCode,
        200,
      );
      // An untrusted peer can't pick a fresh bucket with the header.
      for (var i = 0; i < 3; i++) {
        final r = await post(
          _order('u$i'),
          peer: '192.0.2.9',
          forwardedFor: '10.9.9.$i',
        );
        expect(r.statusCode, 200);
      }
      await expectTooMany(
        await post(_order('u3'), peer: '192.0.2.9', forwardedFor: '10.9.9.9'),
      );
      expect(logged, [
        'X-Forwarded-For from an untrusted peer ignored; check '
            'TRUSTED_PROXIES',
      ]);
    });

    test('two IPv6 clients in one /56 share a bucket', () async {
      for (var i = 0; i < 3; i++) {
        final r = await post(_order('v$i'), peer: '2001:db8:0:ab0$i::1');
        expect(r.statusCode, 200);
      }
      await expectTooMany(await post(_order('v3'), peer: '2001:db8:0:abff::7'));
      expect(
        (await post(_order('w'), peer: '2001:db8:0:ac00::1')).statusCode,
        200,
      );
    });

    test('a full table of live entries: new addresses share the overflow '
        'bucket and its limit', () async {
      await reopen(
        limits: const OrderLimits(
          ordersPerClient: 3,
          globalCeiling: 1000,
          maxTrackedClients: 2,
        ),
      );
      expect((await post(_order('a'), peer: '10.0.0.1')).statusCode, 200);
      expect((await post(_order('b'), peer: '10.0.0.2')).statusCode, 200);
      // 10.0.0.3, .4 and .5 land in one overflow bucket of 3.
      expect((await post(_order('c'), peer: '10.0.0.3')).statusCode, 200);
      expect((await post(_order('d'), peer: '10.0.0.4')).statusCode, 200);
      expect((await post(_order('e'), peer: '10.0.0.5')).statusCode, 200);
      await expectTooMany(await post(_order('f'), peer: '10.0.0.6'));
      // The tracked entries are not pushed out and keep their own count.
      expect((await post(_order('g'), peer: '10.0.0.1')).statusCode, 200);
      // After the window, the stale entries make room again.
      clock = clock.add(const Duration(minutes: 10));
      expect((await post(_order('h'), peer: '10.0.0.6')).statusCode, 200);
    });
  });

  group('global ceiling', () {
    test('the ceiling-th stored order passes, the next is 429 from any '
        'address', () async {
      await reopen(limits: const OrderLimits(globalCeiling: 2));
      expect((await post(_order('a'), peer: '10.0.0.1')).statusCode, 200);
      expect((await post(_order('b'), peer: '10.0.0.2')).statusCode, 200);
      await expectTooMany(
        await post(_order('c'), peer: '10.0.0.3'),
        retryAfter: '600',
      );
      await expectTooMany(await post(_order('c'), peer: '10.0.0.1'));
      clock = clock.add(const Duration(minutes: 10));
      expect((await post(_order('c'), peer: '10.0.0.3')).statusCode, 200);
    });

    test(
      'a request refused later (400, 409, 503) gives its slot back',
      () async {
        await reopen(limits: const OrderLimits(globalCeiling: 2));
        expect((await post(_order('a'))).statusCode, 200);
        expect((await post('[]')).statusCode, 400);
        expect((await post(_order('a'))).statusCode, 409);
        final suspended = {..._order('t'), 'status': 'awaiting_payment'}
          ..['paymentMethod'] = 'bank_transfer';
        expect((await post(suspended)).statusCode, 503);
        expect((await post(_order('b'))).statusCode, 200);
        await expectTooMany(await post(_order('c')));
      },
    );

    test('a body read that throws gives the slot back', () async {
      await reopen(limits: const OrderLimits(globalCeiling: 1));
      await expectLater(
        post(Stream<List<int>>.error(const SocketException('gone'))),
        throwsA(isA<SocketException>()),
      );
      expect((await post(_order('a'))).statusCode, 200);
    });

    test('a body that never completes: 400 "Request body took too long" '
        'after the deadline, and the reserved slot is given back', () async {
      await reopen(
        limits: const OrderLimits(
          globalCeiling: 1,
          bodyReadTimeout: Duration(milliseconds: 100),
        ),
      );
      final never = StreamController<List<int>>();
      addTearDown(() => unawaited(never.close()));
      never.add(utf8.encode('{"id": "slow"'));
      final slow = post(never.stream, peer: '10.0.0.1');
      // While it waits, its reservation holds the only place.
      await expectTooMany(
        await post(_order('x'), peer: '10.0.0.2'),
        retryAfter: '1',
      );
      final r = await slow;
      expect(r.statusCode, 400);
      expect(await r.readAsString(), 'Request body took too long');
      expect(storedOrders(), 0);
      expect((await post(_order('a'), peer: '10.0.0.2')).statusCode, 200);
    });

    test('the default body-read deadline is 10 seconds', () {
      expect(const OrderLimits().bodyReadTimeout, const Duration(seconds: 10));
      expect(defaultBodyReadTimeout, const Duration(seconds: 10));
    });

    /// [n] posts started together; [listened] says, per post, whether its
    /// body was ever read.
    Future<List<Response>> parallel(int n, {List<bool>? listened}) async {
      final read = listened ?? [];
      read
        ..clear()
        ..addAll(List.filled(n, false));
      final bodies = [
        for (var i = 0; i < n; i++)
          StreamController<List<int>>(onListen: () => read[i] = true),
      ];
      // All start together: each passes (or fails) the first check while
      // every body is still open.
      final futures = [
        for (var i = 0; i < n; i++)
          post(bodies[i].stream, peer: '10.1.${i ~/ 200}.${i % 200 + 1}'),
      ];
      await Future<void>.delayed(Duration.zero);
      for (var i = 0; i < n; i++) {
        bodies[i].add(utf8.encode(jsonEncode(_order('p$i'))));
        // Not awaited: a refused request never listens to its body.
        unawaited(bodies[i].close());
      }
      return Future.wait(futures);
    }

    test('parallel posts from different addresses store at most the '
        'ceiling (3 injected), the rest get 429', () async {
      await reopen(limits: const OrderLimits(globalCeiling: 3));
      final listened = <bool>[];
      final results = await parallel(10, listened: listened);
      final codes = [for (final r in results) r.statusCode];
      expect(codes.where((c) => c == 200), hasLength(3));
      expect(codes.where((c) => c == 429), hasLength(7));
      expect(storedOrders(), 3);
      // Every 429 came from the reservation, before the body read (not
      // from the second check, which runs after it).
      for (var i = 0; i < codes.length; i++) {
        expect(listened[i], codes[i] == 200, reason: 'post $i');
      }
    });

    test(
      'with the real constants: 80 parallel posts store at most 60',
      () async {
        expect(defaultGlobalOrderCeiling, 60);
        final listened = <bool>[];
        final results = await parallel(80, listened: listened);
        final codes = [for (final r in results) r.statusCode];
        expect(codes.where((c) => c == 200), hasLength(60));
        expect(codes.where((c) => c == 429), hasLength(20));
        expect(storedOrders(), 60);
        for (var i = 0; i < codes.length; i++) {
          if (codes[i] == 429) expect(listened[i], isFalse, reason: 'post $i');
        }
      },
    );

    test('cancelling a stored order does not free its slot', () async {
      await reopen(limits: const OrderLimits(globalCeiling: 1));
      expect((await post(_order('a'))).statusCode, 200);
      final cancel = await staff('PATCH', '/orders/a', {'status': 'cancelled'});
      expect(cancel.statusCode, 200);
      await expectTooMany(await post(_order('b')));
    });

    test('"global order ceiling reached" is logged once per window, with no '
        'address and no count', () async {
      await reopen(limits: const OrderLimits(globalCeiling: 1));
      expect((await post(_order('a'), peer: '10.0.0.1')).statusCode, 200);
      await expectTooMany(await post(_order('b'), peer: '10.0.0.2'));
      clock = clock.add(const Duration(minutes: 5));
      await expectTooMany(await post(_order('b'), peer: '10.0.0.3'));
      expect(logged, ['global order ceiling reached']);

      clock = clock.add(const Duration(minutes: 5));
      expect((await post(_order('c'), peer: '10.0.0.2')).statusCode, 200);
      await expectTooMany(await post(_order('d'), peer: '10.0.0.4'));
      expect(logged, [
        'global order ceiling reached',
        'global order ceiling reached',
      ]);
    });
  });

  group('unpaid static cap (3 in total, 2 per address injected)', () {
    setUp(
      () => reopen(
        limits: const OrderLimits(
          unpaidStaticTotal: 3,
          unpaidStaticPerClient: 2,
          globalCeiling: 1000,
          ordersPerClient: 1000,
        ),
      ),
    );

    Future<void> expectStaticFull(Response r) async {
      expect(r.statusCode, 503);
      expect(await r.readAsString(), 'Too many unpaid transfer orders');
    }

    test('the global cap: 503 for static, cash still 200; a confirm and a '
        'cancel each free a place', () async {
      for (final (id, peer) in [('s1', '10.0.0.1'), ('s2', '10.0.0.2')]) {
        expect(
          (await post(_order(id, static: true), peer: peer)).statusCode,
          200,
        );
      }
      expect(
        (await post(_order('s3', static: true), peer: '10.0.0.3')).statusCode,
        200,
      );
      await expectStaticFull(
        await post(_order('s4', static: true), peer: '10.0.0.4'),
      );
      expect((await post(_order('cash'), peer: '10.0.0.4')).statusCode, 200);

      expect(
        (await staff('POST', '/orders/s1/confirm-payment')).statusCode,
        200,
      );
      expect(
        (await post(_order('s4', static: true), peer: '10.0.0.4')).statusCode,
        200,
      );
      await expectStaticFull(
        await post(_order('s5', static: true), peer: '10.0.0.5'),
      );
      final cancel = await staff('PATCH', '/orders/s2', {
        'status': 'cancelled',
      });
      expect(cancel.statusCode, 200);
      expect(
        (await post(_order('s5', static: true), peer: '10.0.0.5')).statusCode,
        200,
      );
    });

    test('the per-address cap, and the count drops when an order leaves '
        'awaiting_payment', () async {
      expect((await post(_order('a1', static: true))).statusCode, 200);
      expect((await post(_order('a2', static: true))).statusCode, 200);
      await expectStaticFull(await post(_order('a3', static: true)));
      expect((await post(_order('cash'))).statusCode, 200);
      expect(
        (await post(_order('b1', static: true), peer: '10.0.0.9')).statusCode,
        200,
      );
      final cancel = await staff('PATCH', '/orders/a1', {'status': 'finished'});
      expect(cancel.statusCode, 200);
      expect((await post(_order('a3', static: true))).statusCode, 200);
    });

    test('a cash order in awaiting_payment is never counted, in total or per '
        'address', () async {
      for (var i = 0; i < 5; i++) {
        final r = await post(_order('c$i'));
        expect(r.statusCode, 200);
      }
      // Same address, after 5 unpaid cash orders: its full 2 places are free.
      expect((await post(_order('s1', static: true))).statusCode, 200);
      expect((await post(_order('s2', static: true))).statusCode, 200);
      await expectStaticFull(await post(_order('s3', static: true)));
    });

    test('a customer or staff switch to cash frees the place, in total and '
        'per address', () async {
      final placed = await post(_order('a1', static: true));
      expect(placed.statusCode, 200);
      final key =
          (jsonDecode(await placed.readAsString()) as Map)['customerKey']
              as String;
      expect((await post(_order('a2', static: true))).statusCode, 200);
      expect(
        (await post(_order('b1', static: true), peer: '10.0.0.9')).statusCode,
        200,
      );
      // 3 in total and 2 for the default address: both caps are reached.
      await expectStaticFull(await post(_order('a3', static: true)));
      await expectStaticFull(
        await post(_order('c1', static: true), peer: '10.0.0.8'),
      );

      final byCustomer = await api.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/orders/a1/switch-to-cash'),
          headers: {orderKeyHeader: key},
        ),
      );
      expect(byCustomer.statusCode, 200);
      expect((await post(_order('a3', static: true))).statusCode, 200);
      await expectStaticFull(await post(_order('a4', static: true)));

      final byStaff = await staff('POST', '/orders/a2/staff-switch-to-cash');
      expect(byStaff.statusCode, 200);
      expect((await post(_order('a4', static: true))).statusCode, 200);
    });

    test('the overflow bucket shares one per-address count', () async {
      await reopen(
        limits: const OrderLimits(
          unpaidStaticTotal: 30,
          unpaidStaticPerClient: 2,
          globalCeiling: 1000,
          ordersPerClient: 1000,
          maxTrackedClients: 1,
        ),
      );
      expect((await post(_order('cash'), peer: '10.0.0.1')).statusCode, 200);
      for (final (id, peer) in [('o1', '10.0.0.2'), ('o2', '10.0.0.3')]) {
        expect(
          (await post(_order(id, static: true), peer: peer)).statusCode,
          200,
        );
      }
      await expectStaticFull(
        await post(_order('o3', static: true), peer: '10.0.0.4'),
      );
      // The tracked address has its own count.
      expect(
        (await post(_order('t1', static: true), peer: '10.0.0.1')).statusCode,
        200,
      );
    });
  });

  group('per-address stream backstop (2 injected), over a real socket', () {
    late HttpServer server;
    late Uri base;
    final clients = <HttpClient>[];

    setUp(() async {
      await reopen(
        limits: const OrderLimits(ordersPerClient: 1000),
        streamSlots: CustomerStreamSlots(maxPerClient: 2),
      );
      server = await io.serve(api.handler, InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');
    });
    tearDown(() async {
      for (final c in clients) {
        c.close(force: true);
      }
      clients.clear();
      await server.close(force: true);
    });

    Future<String> place(String id) async {
      final r = await post(_order(id));
      return (jsonDecode(await r.readAsString()) as Map)['customerKey']
          as String;
    }

    /// Opens a customer stream for [key] that the proxy (127.0.0.1, a
    /// trusted peer) says came from [client].
    Future<(HttpClient, HttpClientResponse)> stream(
      String key,
      String client,
    ) async {
      final http = HttpClient();
      clients.add(http);
      final request = await http.getUrl(base.resolve('/my-orders/stream'));
      request.headers.set(orderKeysHeader, key);
      request.headers.set('x-forwarded-for', client);
      return (http, await request.close());
    }

    test('the next stream from the same address over the backstop is 503 '
        'before the hijack; another address is unaffected; a closed '
        'stream frees its place', () async {
      final a = await place('a');
      final b = await place('b');
      final (first, firstResponse) = await stream(a, '198.51.100.1');
      expect(firstResponse.statusCode, 200);
      final (_, second) = await stream(b, '198.51.100.1');
      expect(second.statusCode, 200);
      await _waitFor(() => slots.openStreams == 2);

      final (_, refused) = await stream(a, '198.51.100.1');
      expect(refused.statusCode, 503);
      expect(refused.headers.contentType?.mimeType, isNot('text/event-stream'));
      expect(await utf8.decodeStream(refused), 'Too many open streams');
      expect(slots.openStreams, 2);

      final (_, other) = await stream(a, '198.51.100.2');
      expect(other.statusCode, 200);
      await _waitFor(() => slots.openStreams == 3);

      first.close(force: true);
      await _waitFor(() => slots.openStreams == 2);
      final (_, again) = await stream(b, '198.51.100.1');
      expect(again.statusCode, 200);
    });

    test('the default backstop is 32 per address', () {
      expect(CustomerStreamSlots().maxPerClient, 32);
    });
  });
}
