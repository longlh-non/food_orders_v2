import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Two well-formed customer keys (43 base64url characters each).
const keyA = 'AAAAkeyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA-_';
const keyB = 'BBBBkeyBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB_-';

/// A staff session header and a second one (a new sign-in).
const staff = {'X-Staff-Session': 'session-token-one'};
const staff2 = {'X-Staff-Session': 'session-token-two'};

/// A short reconnect wait, so the retry tests run fast.
const quick = Duration(milliseconds: 10);

Map<String, Object?> orderJson(String id, {String status = 'preparing'}) => {
  'id': id,
  'customerName': 'An',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': status,
  'placedAt': '2026-12-05T08:00:00.000',
  'paymentMethod': 'cash',
  'paymentDueAt': null,
};

final order = Order.fromJson(orderJson('o1'));

http.Response json(Object? body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// One SSE event chunk for [id].
List<int> event(String id, {String status = 'preparing'}) =>
    utf8.encode('data: ${jsonEncode(orderJson(id, status: status))}\n\n');

/// The header names of [request], lower-cased.
List<String> headerNames(http.BaseRequest request) => [
  for (final k in request.headers.keys) k.toLowerCase(),
];

/// A streaming mock server that records every request. [respond] answers
/// each one; by default an open stream that never ends until aborted.
class FakeServer {
  FakeServer(this.respond);

  Future<http.StreamedResponse> Function(http.BaseRequest request) respond;
  final requests = <http.BaseRequest>[];

  /// Abort triggers seen, one per request, and whether each has fired.
  final aborted = <bool>[];

  OrderApiClient client() => OrderApiClient(
    retryDelay: quick,
    client: MockClient.streaming((request, body) async {
      requests.add(request);
      final index = aborted.length;
      aborted.add(false);
      if (request case http.Abortable(:final abortTrigger?)) {
        unawaited(abortTrigger.whenComplete(() => aborted[index] = true));
      }
      return respond(request);
    }),
  );
}

/// An open SSE body that sends [chunks] and then stays open until the
/// request's abort trigger fires (then it ends, like a real client).
http.StreamedResponse openStream(
  http.BaseRequest request, [
  List<List<int>> chunks = const [],
]) {
  final body = StreamController<List<int>>();
  for (final c in chunks) {
    body.add(c);
  }
  if (request case http.Abortable(:final abortTrigger?)) {
    abortTrigger.whenComplete(() {
      body.addError(http.RequestAbortedException(request.url));
      body.close();
    });
  }
  return http.StreamedResponse(body.stream, 200);
}

http.StreamedResponse plain(int status, [String text = 'refused']) =>
    http.StreamedResponse(Stream.value(utf8.encode(text)), status);

/// Listens to [stream] until it ends; returns the orders and errors seen.
Future<(List<Order>, List<Object>)> drain(Stream<Order> stream) async {
  final orders = <Order>[];
  final errors = <Object>[];
  final done = Completer<void>();
  stream.listen(orders.add, onError: errors.add, onDone: done.complete);
  await done.future.timeout(const Duration(seconds: 5));
  return (orders, errors);
}

Future<void> expectStatus(Future<Object?> call, int? status) => expectLater(
  call,
  throwsA(
    isA<OrderRequestException>().having((e) => e.statusCode, 'status', status),
  ),
);

void main() {
  group('placeOrder returns the order and its customer key', () {
    test('parses order + key', () async {
      final api = OrderApiClient(
        client: MockClient(
          (_) async => json({...orderJson('o1'), 'customerKey': keyA}),
        ),
      );
      final placed = await api.placeOrder(order);
      expect(placed.order.id, 'o1');
      expect(placed.key, keyA);
      expect(placed.toString(), isNot(contains(keyA)));
    });

    for (final (label, key) in <(String, Object?)>[
      ('missing', #missing),
      ('null', null),
      ('short', keyA.substring(1)),
      ('long', '${keyA}A'),
      ('not base64url', '${keyA.substring(1)}='),
      ('a number', 42),
    ]) {
      test(
        '$label key is an invalid reply; the key is in no message',
        () async {
          final reply = {
            ...orderJson('o1'),
            if (key != #missing) 'customerKey': key,
          };
          final api = OrderApiClient(
            client: MockClient((_) async => json(reply)),
          );
          try {
            await api.placeOrder(order);
            fail('should throw');
          } on OrderRequestException catch (e) {
            expect(e.statusCode, 200);
            expect(e.message, contains('invalid'));
            if (key is String) {
              expect('${e.message} $e', isNot(contains(key)));
            }
          }
        },
      );
    }

    test(
      'an error reply that echoes a key never puts it in the exception',
      () async {
        final api = OrderApiClient(
          client: MockClient((_) async => http.Response('bad $keyA', 400)),
        );
        try {
          await api.placeOrder(order);
          fail('should throw');
        } on OrderRequestException catch (e) {
          expect('${e.message} $e', isNot(contains(keyA)));
        }
      },
    );
  });

  test('Order.fromJson ignores customerKey', () {
    final o = Order.fromJson({...orderJson('o1'), 'customerKey': keyA});
    expect(o.id, 'o1');
    expect(jsonEncode(o.toJson()), isNot(contains(keyA)));
  });

  group('customer key calls', () {
    test('fetchMyOrders sends exactly one X-Order-Keys header, joined by ","; '
        'never in the URL', () async {
      final sent = <http.Request>[];
      final api = OrderApiClient(
        client: MockClient((r) async {
          sent.add(r);
          return json([orderJson('o2'), orderJson('o1')]);
        }),
      );
      final orders = await api.fetchMyOrders([keyA, keyB]);
      expect(orders.map((o) => o.id), ['o2', 'o1']);
      final r = sent.single;
      expect(r.method, 'GET');
      expect(r.url.path, '/api/my-orders');
      expect(r.url.hasQuery, isFalse);
      expect(r.url.toString(), isNot(contains(keyA)));
      expect(headerNames(r).where((h) => h == 'x-order-keys').length, 1);
      expect(r.headers['X-Order-Keys'], '$keyA,$keyB');
      expect(headerNames(r), isNot(contains('authorization')));
    });

    test(
      'fetchMyOrders: a 400 is an OrderRequestException without the keys',
      () async {
        final api = OrderApiClient(
          client: MockClient((_) async => http.Response('bad $keyA', 400)),
        );
        try {
          await api.fetchMyOrders([keyA]);
          fail('should throw');
        } on OrderRequestException catch (e) {
          expect(e.statusCode, 400);
          expect('${e.message} $e', isNot(contains(keyA)));
        }
      },
    );

    test('switchToCash and renewPayment send X-Order-Key', () async {
      final sent = <http.Request>[];
      final api = OrderApiClient(
        client: MockClient((r) async {
          sent.add(r);
          return json(orderJson('o1'));
        }),
      );
      await api.switchToCash('o1', key: keyA);
      await api.renewPayment('o1', key: keyB);
      expect(sent.map((r) => r.url.path), [
        '/api/orders/o1/switch-to-cash',
        '/api/orders/o1/renew-payment',
      ]);
      expect(sent[0].headers['X-Order-Key'], keyA);
      expect(sent[1].headers['X-Order-Key'], keyB);
      for (final r in sent) {
        expect(r.url.hasQuery, isFalse);
        expect(headerNames(r), isNot(contains('x-staff-session')));
      }
    });

    test('a 404 for a wrong key never shows the key', () async {
      final api = OrderApiClient(
        client: MockClient((_) async => http.Response('Order not found', 404)),
      );
      for (final call in [
        () => api.switchToCash('o1', key: keyA),
        () => api.renewPayment('o1', key: keyA),
      ]) {
        try {
          await call();
          fail('should throw');
        } on OrderRequestException catch (e) {
          expect(e.statusCode, 404);
          expect('${e.message} $e', isNot(contains(keyA)));
        }
      }
    });
  });

  group('streamMyOrders', () {
    test('sends one X-Order-Keys header and parses events', () async {
      final server = FakeServer(
        (r) async =>
            openStream(r, [utf8.encode(': connected\n\n'), event('o1')]),
      );
      final first = await server
          .client()
          .streamMyOrders([keyA, keyB])
          .first
          .timeout(const Duration(seconds: 5));
      expect(first.id, 'o1');
      final r = server.requests.single;
      expect(r.url.path, '/api/my-orders/stream');
      expect(r.url.hasQuery, isFalse);
      expect(headerNames(r).where((h) => h == 'x-order-keys').length, 1);
      expect(r.headers['X-Order-Keys'], '$keyA,$keyB');
    });

    for (final status in [503, 404, 400]) {
      test(
        'a $status ends the stream at once, reports it, never retries',
        () async {
          final server = FakeServer((_) async => plain(status));
          final (orders, errors) = await drain(
            server.client().streamMyOrders([keyA]),
          );
          expect(orders, isEmpty);
          expect(errors, [
            isA<StreamRefusedException>().having(
              (e) => e.statusCode,
              'statusCode',
              status,
            ),
          ]);
          // Wait longer than several reconnect delays: still one request.
          await Future<void>.delayed(quick * 10);
          expect(server.requests, hasLength(1));
          expect(errors.single.toString(), isNot(contains(keyA)));
        },
      );
    }

    test('a 500 retries after the delay', () async {
      var calls = 0;
      final server = FakeServer((r) async {
        calls++;
        return calls < 3 ? plain(500) : openStream(r, [event('o1')]);
      });
      final first = await server
          .client()
          .streamMyOrders([keyA])
          .first
          .timeout(const Duration(seconds: 5));
      expect(first.id, 'o1');
      expect(server.requests, hasLength(3));
    });

    test('a dropped connection and no answer both retry', () async {
      var calls = 0;
      final server = FakeServer((r) async {
        calls++;
        if (calls == 1) throw http.ClientException('down');
        if (calls == 2) {
          // Connected, then the connection drops.
          return http.StreamedResponse(
            Stream.fromIterable([utf8.encode(': connected\n\n')]),
            200,
          );
        }
        return openStream(r, [event('o1')]);
      });
      final first = await server
          .client()
          .streamMyOrders([keyA])
          .first
          .timeout(const Duration(seconds: 5));
      expect(first.id, 'o1');
      expect(server.requests, hasLength(3));
    });
  });

  group('staff feed calls', () {
    test('fetchOrders sends the staff headers', () async {
      final sent = <http.Request>[];
      final api = OrderApiClient(
        client: MockClient((r) async {
          sent.add(r);
          return json([orderJson('o1')]);
        }),
      );
      final orders = await api.fetchOrders(staffHeaders: staff);
      expect(orders.single.id, 'o1');
      expect(sent.single.url.path, '/api/orders');
      expect(sent.single.headers['X-Staff-Session'], 'session-token-one');
    });

    test(
      'fetchOrders: a 401 is an OrderRequestException without the token',
      () async {
        final api = OrderApiClient(
          client: MockClient(
            (_) async => http.Response('session-token-one', 401),
          ),
        );
        try {
          await api.fetchOrders(staffHeaders: staff);
          fail('should throw');
        } on OrderRequestException catch (e) {
          expect(e.statusCode, 401);
          expect('${e.message} $e', isNot(contains('session-token-one')));
        }
      },
    );

    test('streamUpdates sends the staff headers', () async {
      final server = FakeServer((r) async => openStream(r, [event('o1')]));
      await server
          .client()
          .streamUpdates(staffHeaders: staff)
          .first
          .timeout(const Duration(seconds: 5));
      final r = server.requests.single;
      expect(r.url.path, '/api/orders/stream');
      expect(r.headers['X-Staff-Session'], 'session-token-one');
    });

    for (final status in [401, 403]) {
      test('streamUpdates: a $status ends the stream, never retries', () async {
        final server = FakeServer((_) async => plain(status));
        final (_, errors) = await drain(
          server.client().streamUpdates(staffHeaders: staff),
        );
        expect(errors.single, isA<StreamRefusedException>());
        expect((errors.single as StreamRefusedException).statusCode, status);
        expect(errors.single.toString(), isNot(contains('session-token-one')));
        await Future<void>.delayed(quick * 10);
        expect(server.requests, hasLength(1));
      });
    }

    test('streamUpdates: a 500 retries', () async {
      var calls = 0;
      final server = FakeServer((r) async {
        calls++;
        return calls == 1 ? plain(500) : openStream(r, [event('o1')]);
      });
      await server
          .client()
          .streamUpdates(staffHeaders: staff)
          .first
          .timeout(const Duration(seconds: 5));
      expect(server.requests, hasLength(2));
    });
  });

  group('cancelling a stream aborts the request', () {
    for (final (name, open)
        in <(String, Stream<Order> Function(OrderApiClient))>[
          ('streamMyOrders', (api) => api.streamMyOrders([keyA])),
          ('streamUpdates', (api) => api.streamUpdates(staffHeaders: staff)),
        ]) {
      test(
        '$name: cancel fires the abort trigger of the open request',
        () async {
          final server = FakeServer((r) async => openStream(r, [event('o1')]));
          final got = Completer<void>();
          final sub = open(server.client()).listen((_) {
            if (!got.isCompleted) got.complete();
          });
          await got.future.timeout(const Duration(seconds: 5));
          expect(server.aborted, [false]);

          await sub.cancel();
          await pumpEventQueue();

          expect(server.aborted, [true]);
          // And it does not reconnect.
          await Future<void>.delayed(quick * 10);
          expect(server.requests, hasLength(1));
        },
      );
    }

    test('cancel while the request is still in flight aborts it too', () async {
      final answer = Completer<http.StreamedResponse>();
      final server = FakeServer((_) => answer.future);
      final sub = server.client().streamMyOrders([keyA]).listen((_) {});
      await pumpEventQueue();
      expect(server.requests, hasLength(1));

      await sub.cancel();
      await pumpEventQueue();
      expect(server.aborted, [true]);
      answer.complete(plain(500));
      await Future<void>.delayed(quick * 10);
      expect(server.requests, hasLength(1));
    });

    test('cancel during the reconnect wait stops it: no new request', () async {
      final server = FakeServer((_) async => plain(500));
      final api = OrderApiClient(
        retryDelay: const Duration(milliseconds: 200),
        client: MockClient.streaming((r, _) async {
          server.requests.add(r);
          return server.respond(r);
        }),
      );
      final sub = api.streamUpdates(staffHeaders: staff).listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(server.requests, hasLength(1));
      await sub.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(server.requests, hasLength(1));
    });
  });

  group('OrderRepository staff feed', () {
    final repo = OrderRepository.instance;

    setUp(() => repo.setOrdersForTest(const []));
    tearDown(() async {
      await repo.stop();
      repo.setApiForTest(OrderApiClient());
    });

    /// A server for `GET /orders` ([onList]) and `GET /orders/stream`
    /// ([onStream]).
    FakeServer serve({
      required Future<http.StreamedResponse> Function(http.BaseRequest) onList,
      Future<http.StreamedResponse> Function(http.BaseRequest)? onStream,
    }) {
      final server = FakeServer(
        (r) => r.url.path == '/api/orders/stream'
            ? (onStream ?? (r) async => openStream(r))(r)
            : onList(r),
      );
      repo.setApiForTest(server.client());
      return server;
    }

    Future<http.StreamedResponse> list(http.BaseRequest _) async =>
        http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode([orderJson('o1')]))),
          200,
        );

    test('start fetches, then streams, both with the staff headers', () async {
      final server = serve(
        onList: list,
        onStream: (r) async => openStream(r, [event('o2')]),
      );
      final got = Completer<void>();
      void listener() {
        if (repo.orders.length == 2 && !got.isCompleted) got.complete();
      }

      repo.addListener(listener);
      addTearDown(() => repo.removeListener(listener));
      await repo.start(staffHeaders: staff, onUnauthorized: () {});
      await got.future.timeout(const Duration(seconds: 5));

      expect(repo.running, isTrue);
      expect(repo.orders.map((o) => o.id), ['o2', 'o1']);
      expect(server.requests.map((r) => r.url.path), [
        '/api/orders',
        '/api/orders/stream',
      ]);
      for (final r in server.requests) {
        expect(r.headers['X-Staff-Session'], 'session-token-one');
      }
    });

    test('start is idempotent for the same headers', () async {
      final server = serve(onList: list);
      await repo.start(staffHeaders: staff, onUnauthorized: () {});
      await repo.start(staffHeaders: Map.of(staff), onUnauthorized: () {});
      await pumpEventQueue();
      expect(server.requests.map((r) => r.url.path), [
        '/api/orders',
        '/api/orders/stream',
      ]);
    });

    test(
      'a 401 on the fetch calls onUnauthorized once and opens no stream',
      () async {
        final server = serve(onList: (_) async => plain(401));
        var calls = 0;
        await repo.start(staffHeaders: staff, onUnauthorized: () => calls++);
        await Future<void>.delayed(quick * 10);
        expect(calls, 1);
        expect(repo.running, isFalse);
        expect(server.requests.map((r) => r.url.path), ['/api/orders']);
      },
    );

    test('a 401 on the stream calls onUnauthorized once, no retry', () async {
      final server = serve(onList: list, onStream: (_) async => plain(401));
      var calls = 0;
      await repo.start(staffHeaders: staff, onUnauthorized: () => calls++);
      await Future<void>.delayed(quick * 10);
      expect(calls, 1);
      expect(repo.running, isFalse);
      expect(
        server.requests.where((r) => r.url.path == '/api/orders/stream'),
        hasLength(1),
      );
      // A refresh after that sends nothing (the feed ended).
      await repo.refresh();
      expect(server.requests, hasLength(2));
      expect(calls, 1);
    });

    test(
      'refresh uses the feed headers and calls onUnauthorized on 401',
      () async {
        var listCalls = 0;
        final server = serve(
          onList: (r) async {
            listCalls++;
            return listCalls == 1 ? list(r) : plain(401);
          },
        );
        var calls = 0;
        await repo.start(staffHeaders: staff, onUnauthorized: () => calls++);
        await repo.refresh();
        expect(calls, 1);
        final refreshes = server.requests.where(
          (r) => r.url.path == '/api/orders',
        );
        expect(refreshes, hasLength(2));
        expect(refreshes.last.headers['X-Staff-Session'], 'session-token-one');
      },
    );

    test(
      'stop clears the list with one notification and aborts the stream',
      () async {
        final server = serve(onList: list);
        await repo.start(staffHeaders: staff, onUnauthorized: () {});
        await pumpEventQueue();
        expect(repo.orders, hasLength(1));
        var notified = 0;
        void listener() => notified++;
        repo.addListener(listener);
        addTearDown(() => repo.removeListener(listener));

        await repo.stop();
        await pumpEventQueue();

        expect(repo.orders, isEmpty);
        expect(notified, 1);
        expect(repo.running, isFalse);
        // The stream request (the second one) was aborted.
        expect(server.aborted.last, isTrue);
        await Future<void>.delayed(quick * 10);
        expect(server.requests, hasLength(2));
      },
    );

    test('start with new headers cancels the old stream first', () async {
      final server = serve(onList: list);
      await repo.start(staffHeaders: staff, onUnauthorized: () {});
      await pumpEventQueue();
      await repo.start(staffHeaders: staff2, onUnauthorized: () {});
      await pumpEventQueue();

      final streams = [
        for (var i = 0; i < server.requests.length; i++)
          if (server.requests[i].url.path == '/api/orders/stream') i,
      ];
      expect(streams, hasLength(2));
      expect(server.aborted[streams.first], isTrue);
      expect(server.aborted[streams.last], isFalse);
      expect(
        server.requests[streams.last].headers['X-Staff-Session'],
        'session-token-two',
      );
    });
  });

  group('OrderRepository feed ends and races', () {
    final repo = OrderRepository.instance;

    setUp(() => repo.setOrdersForTest(const []));
    tearDown(() async {
      await repo.stop();
      repo.setApiForTest(OrderApiClient());
    });

    http.StreamedResponse listOf(List<String> ids) => http.StreamedResponse(
      Stream.value(
        utf8.encode(jsonEncode([for (final i in ids) orderJson(i)])),
      ),
      200,
    );

    List<String> paths(FakeServer server) => [
      for (final r in server.requests) r.url.path,
    ];

    test('a stream 403 ends the feed without onUnauthorized; a second start '
        'with the same headers reconnects', () async {
      var streams = 0;
      final server = FakeServer((r) async {
        if (r.url.path != '/api/orders/stream') return listOf(['o1']);
        streams++;
        return streams == 1 ? plain(403) : openStream(r);
      });
      repo.setApiForTest(server.client());
      var calls = 0;
      await repo.start(staffHeaders: staff, onUnauthorized: () => calls++);
      await Future<void>.delayed(quick * 10);
      expect(calls, 0);
      expect(repo.running, isFalse);
      // No retry of the refused stream.
      expect(streams, 1);

      await repo.start(staffHeaders: staff, onUnauthorized: () => calls++);
      await Future<void>.delayed(quick * 10);
      expect(repo.running, isTrue);
      expect(streams, 2);
      expect(calls, 0);
    });

    test('stop while the first GET /orders is pending: late answer is '
        'dropped and no stream opens', () async {
      final pending = Completer<http.StreamedResponse>();
      final server = FakeServer((r) => pending.future);
      repo.setApiForTest(server.client());
      final starting = repo.start(staffHeaders: staff, onUnauthorized: () {});
      await pumpEventQueue();
      await repo.stop();
      pending.complete(listOf(['o1']));
      await starting;
      await Future<void>.delayed(quick * 5);
      expect(repo.orders, isEmpty);
      expect(repo.running, isFalse);
      expect(paths(server), ['/api/orders']);
    });

    test('start with other headers while the first GET is pending: only the '
        'second feed lands', () async {
      final first = Completer<http.StreamedResponse>();
      var lists = 0;
      final server = FakeServer((r) async {
        if (r.url.path == '/api/orders/stream') return openStream(r);
        return ++lists == 1 ? first.future : listOf(['o2']);
      });
      repo.setApiForTest(server.client());
      final starting = repo.start(staffHeaders: staff, onUnauthorized: () {});
      await pumpEventQueue();
      await repo.start(staffHeaders: staff2, onUnauthorized: () {});
      await pumpEventQueue();
      first.complete(listOf(['o1']));
      await starting;
      await pumpEventQueue();

      expect(repo.orders.map((o) => o.id), ['o2']);
      final streamRequests = server.requests.where(
        (r) => r.url.path == '/api/orders/stream',
      );
      expect(streamRequests, hasLength(1));
      expect(
        streamRequests.single.headers['X-Staff-Session'],
        'session-token-two',
      );
    });

    test('a late 401 from an old generation calls nobody', () async {
      final first = Completer<http.StreamedResponse>();
      var lists = 0;
      final server = FakeServer((r) async {
        if (r.url.path == '/api/orders/stream') return openStream(r);
        return ++lists == 1 ? first.future : listOf(['o2']);
      });
      repo.setApiForTest(server.client());
      var oldCalls = 0;
      var newCalls = 0;
      final starting = repo.start(
        staffHeaders: staff,
        onUnauthorized: () => oldCalls++,
      );
      await pumpEventQueue();
      await repo.start(staffHeaders: staff2, onUnauthorized: () => newCalls++);
      first.complete(plain(401));
      await starting;
      await pumpEventQueue();
      expect(oldCalls, 0);
      expect(newCalls, 0);
      expect(repo.running, isTrue);
    });

    test('initialLoads counts a successful first list only', () async {
      var failing = true;
      final server = FakeServer((r) async {
        if (r.url.path == '/api/orders/stream') return openStream(r);
        return failing ? plain(500) : listOf(['o1']);
      });
      repo.setApiForTest(server.client());
      final before = repo.initialLoads;
      await repo.start(staffHeaders: staff, onUnauthorized: () {});
      expect(repo.initialLoads, before);
      await repo.stop();
      failing = false;
      await repo.start(staffHeaders: staff, onUnauthorized: () {});
      expect(repo.initialLoads, before + 1);
    });
  });

  group('OrderRepository customer stopgap', () {
    final repo = OrderRepository.instance;
    tearDown(() {
      repo
        ..setApiForTest(OrderApiClient())
        ..setOrdersForTest(const [])
        ..clearCustomerKeysForTest();
    });

    test('placeOrder keeps the key; switchToCash and refresh use it', () async {
      final sent = <http.Request>[];
      repo.setApiForTest(
        OrderApiClient(
          client: MockClient((r) async {
            sent.add(r);
            if (r.url.path == '/api/orders') {
              return json({...orderJson('o1'), 'customerKey': keyA});
            }
            if (r.url.path == '/api/my-orders') {
              return json([orderJson('o1', status: 'finished')]);
            }
            return json(orderJson('o1'));
          }),
        ),
      );
      await repo.placeOrder(order);
      await repo.switchToCash('o1');
      await repo.refresh();

      expect(sent.map((r) => r.url.path), [
        '/api/orders',
        '/api/orders/o1/switch-to-cash',
        '/api/my-orders',
      ]);
      expect(sent[1].headers['X-Order-Key'], keyA);
      expect(sent[2].headers['X-Order-Keys'], keyA);
      expect(repo.orders.single.status, OrderStatus.finished);
    });

    test('with no kept key: a 404, and nothing is sent', () async {
      final sent = <http.Request>[];
      repo.setApiForTest(
        OrderApiClient(
          client: MockClient((r) async {
            sent.add(r);
            return json(orderJson('o1'));
          }),
        ),
      );
      await expectStatus(repo.switchToCash('o1'), 404);
      await expectStatus(repo.renewPayment('o1'), 404);
      await repo.refresh();
      expect(sent, isEmpty);
    });
  });
}
