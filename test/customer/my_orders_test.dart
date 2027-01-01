import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/customer/state/order_key_storage_logic.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String key(int n) => 'k${n.toString().padLeft(2, '0')}'.padRight(43, 'A');

final now = DateTime(2026, 12, 6, 12);

Map<String, Object?> orderJson(
  String id, {
  String status = 'preparing',
  Duration age = const Duration(hours: 1),
  String method = 'cash',
  DateTime? due,
}) => {
  'id': id,
  'customerName': 'An',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': status,
  'placedAt': now.subtract(age).toIso8601String(),
  'paymentMethod': method,
  'paymentDueAt': due?.toUtc().toIso8601String(),
};

class FakeTimer implements Timer {
  FakeTimer(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
  bool fired = false;

  @override
  bool get isActive => !cancelled && !fired;

  @override
  int get tick => 0;

  @override
  void cancel() => cancelled = true;

  void fire() {
    fired = true;
    callback();
  }
}

class Fixture {
  Fixture({List<StoredOrderKey> stored = const []})
    : storage = List.of(stored) {
    for (final pair in stored) {
      server[pair.key] = orderJson(pair.id);
    }
    api = OrderApiClient(
      retryDelay: const Duration(milliseconds: 10),
      client: MockClient.streaming(_handle),
    );
    orders = MyOrders(
      api: api,
      now: () => now,
      readKeys: () => storage,
      writeKeys: (pairs) {
        written.add(List.of(pairs));
        storage = List.of(pairs);
      },
      startTimer: (delay, callback) {
        final timer = FakeTimer(delay, callback);
        timers.add(timer);
        return timer;
      },
    );
  }

  /// What `localStorage` holds; another "tab" may change it.
  List<StoredOrderKey> storage;

  /// When set, `GET /my-orders` computes its answer, then waits for this.
  Completer<void>? holdFetch;

  /// When set, `POST /orders` waits for this before it answers.
  Completer<void>? holdPost;

  late final OrderApiClient api;
  late final MyOrders orders;

  /// What the server knows: customer key -> order JSON.
  final server = <String, Map<String, Object?>>{};

  final timers = <FakeTimer>[];
  final written = <List<StoredOrderKey>>[];

  /// Every `GET /my-orders`: the keys sent.
  final fetches = <List<String>>[];

  /// Every stream request: the keys sent, and whether it was aborted.
  final streams = <List<String>>[];
  final aborted = <bool>[];

  /// Every other request, as `METHOD path` with its headers.
  final others = <http.BaseRequest>[];

  bool fetchFails = false;

  /// Answers a per-order call (switch, renew) instead of the default.
  Future<http.StreamedResponse> Function(String id)? onAction;
  int placed = 0;

  /// Answers each stream request, by its index; default: an open stream.
  http.StreamedResponse Function(int index, http.BaseRequest request)? onStream;

  /// The next key `POST /orders` hands out.
  String Function() nextKey = () => '';

  Future<http.StreamedResponse> _handle(
    http.BaseRequest request,
    http.ByteStream body,
  ) async {
    final path = request.url.path;
    if (path == '/api/my-orders') {
      final keys = request.headers['X-Order-Keys']!.split(',');
      fetches.add(keys);
      if (fetchFails) throw http.ClientException('down');
      final answer = [
        for (final k in keys)
          if (server[k] != null) server[k],
      ];
      await holdFetch?.future;
      return _json(answer);
    }
    if (path == '/api/my-orders/stream') {
      final index = streams.length;
      streams.add(request.headers['X-Order-Keys']!.split(','));
      aborted.add(false);
      if (request case http.Abortable(:final abortTrigger?)) {
        unawaited(abortTrigger.whenComplete(() => aborted[index] = true));
      }
      return (onStream ?? _open)(index, request);
    }
    others.add(request);
    if (path == '/api/orders' && request.method == 'POST') {
      final sent = jsonDecode(utf8.decode(await body.toBytes())) as Map;
      final id = sent['id'] as String;
      final k = nextKey();
      server[k] = orderJson(id);
      await holdPost?.future;
      return _json({...orderJson(id), 'customerKey': k});
    }
    final id = path.split('/')[3];
    if (onAction != null) return onAction!(id);
    final sentKey = request.headers['X-Order-Key'];
    final entry = server.entries.where((e) => e.value['id'] == id).firstOrNull;
    if (entry == null || entry.key != sentKey) {
      return http.StreamedResponse(const Stream.empty(), 404);
    }
    return _json({
      ...entry.value,
      'status': 'awaiting_payment',
      'paymentMethod': 'cash',
    });
  }

  http.StreamedResponse _json(Object? body, [int status = 200]) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  http.StreamedResponse _open(int index, http.BaseRequest request) =>
      open(request);

  /// A stream that stays open (and sends [chunks]) until aborted.
  static http.StreamedResponse open(
    http.BaseRequest request, [
    List<List<int>> chunks = const [],
  ]) {
    final body = StreamController<List<int>>();
    chunks.forEach(body.add);
    if (request case http.Abortable(:final abortTrigger?)) {
      abortTrigger.whenComplete(() {
        body.addError(http.RequestAbortedException(request.url));
        body.close();
      });
    }
    return http.StreamedResponse(body.stream, 200);
  }

  static http.StreamedResponse refuse(int status) =>
      http.StreamedResponse(Stream.value(utf8.encode('refused')), status);

  Future<void> settle() => pumpEventQueue(times: 50);
}

List<StoredOrderKey> pairs(Iterable<int> ns) => [
  for (final n in ns) StoredOrderKey('o$n', key(n)),
];

void main() {
  group('unpaidTransferOrders', () {
    final due = now.add(const Duration(minutes: 3));
    for (final (status, method, blocks) in [
      ('awaiting_payment', 'bank_transfer_static', true),
      ('awaiting_payment', 'bank_transfer', true),
      ('awaiting_payment', 'cash', false),
      ('preparing', 'bank_transfer_static', false),
      ('paid', 'bank_transfer_static', false),
      ('finished', 'bank_transfer_static', false),
      ('cancelled', 'bank_transfer_static', false),
      // Cancelled by the payment expiry, still inside the renew window.
      ('cancelled', 'bank_transfer', false),
    ]) {
      test('$method, $status: ${blocks ? 'blocks' : 'allowed'}', () async {
        final f = Fixture(stored: pairs([1]));
        f.server[key(1)] = orderJson(
          'o1',
          status: status,
          method: method,
          due: method == 'bank_transfer' ? due : null,
        );
        await f.orders.start();
        expect(f.orders.orders, hasLength(1));
        expect(f.orders.unpaidTransferOrders, hasLength(blocks ? 1 : 0));
        f.orders.dispose();
      });
    }

    test('oldest first', () async {
      final f = Fixture(stored: pairs([1, 2]));
      for (final (n, hours) in [(1, 1), (2, 5)]) {
        f.server[key(n)] = orderJson(
          'o$n',
          status: 'awaiting_payment',
          method: 'bank_transfer_static',
          age: Duration(hours: hours),
        );
      }
      await f.orders.start();
      expect(
        [for (final o in f.orders.unpaidTransferOrders) o.id],
        ['o2', 'o1'],
      );
      f.orders.dispose();
    });
  });

  group('checkForUnpaid', () {
    Map<String, Object?> unpaid(String id) => orderJson(
      id,
      status: 'awaiting_payment',
      method: 'bank_transfer_static',
    );

    test('no stored keys: asks nothing', () async {
      final f = Fixture();
      await f.orders.start();
      await f.orders.checkForUnpaid();
      expect(f.fetches, isEmpty);
      expect(f.streams, isEmpty);
      f.orders.dispose();
    });

    test('an old copy: one request brings it up to date', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      f.server[key(1)] = unpaid('o1');
      f.fetches.clear();
      await f.orders.checkForUnpaid();
      expect(f.fetches, hasLength(1));
      expect(f.orders.unpaidTransferOrders.single.id, 'o1');
      f.orders.dispose();
    });

    test('an order of another tab: found, and the stream follows it', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      f.server[key(2)] = unpaid('o2');
      f.storage = pairs([1, 2]);
      f.fetches.clear();
      await f.orders.checkForUnpaid();
      await f.settle();
      expect(f.fetches, [
        [key(1), key(2)],
      ]);
      expect(f.orders.unpaidTransferOrders.single.id, 'o2');
      expect(f.streams.last, [key(1), key(2)]);
      expect(f.streams, hasLength(2));
      expect(f.aborted, [true, false]); // the old stream is closed
      f.orders.dispose();
      await f.settle();
      expect(f.aborted, [true, true]);
      expect(f.timers.where((t) => t.isActive), isEmpty);
    });

    test('an answer that arrives after a new order was placed: the new key '
        'is kept', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      f.nextKey = () => key(2);
      final hold = f.holdFetch = Completer<void>();
      final check = f.orders.checkForUnpaid();
      await f.settle();
      await f.orders.placeOrder(
        Order.fromJson(orderJson('o2', status: 'awaiting_payment')),
      );
      hold.complete(); // the old answer knows nothing of o2
      await check;
      await f.settle();
      expect(f.orders.keyFor('o2'), key(2));
      expect([for (final p in f.storage) p.id], ['o1', 'o2']);
      expect(f.orders.orders.map((o) => o.id), contains('o2'));
      f.orders.dispose();
    });

    test('an answer older than a live update does not block again', () async {
      final f = Fixture(stored: pairs([1]));
      f.server[key(1)] = unpaid('o1');
      final events = StreamController<List<int>>();
      f.onStream = (_, _) => http.StreamedResponse(events.stream, 200);
      await f.orders.start();
      await f.settle();
      final hold = f.holdFetch = Completer<void>();
      final check = f.orders.checkForUnpaid(); // will answer "unpaid"
      await f.settle();
      final paid = orderJson(
        'o1',
        status: 'preparing',
        method: 'bank_transfer_static',
      );
      events.add(utf8.encode('data: ${jsonEncode(paid)}\n\n'));
      await f.settle();
      expect(f.orders.unpaidTransferOrders, isEmpty);
      hold.complete();
      await check;
      expect(f.orders.unpaidTransferOrders, isEmpty);
      f.orders.dispose();
      await events.close();
    });

    test('two requests at once: the one asked last wins, whichever answers '
        'first', () async {
      for (final lastAnswersFirst in [true, false]) {
        final f = Fixture(stored: pairs([1]));
        await f.orders.start();
        await f.settle();
        f.server[key(1)] = unpaid('o1');
        final holdPoll = f.holdFetch = Completer<void>();
        final poll = f.orders.refresh(); // will answer "unpaid"
        await f.settle();
        f.server[key(1)] = orderJson('o1');
        final holdCheck = f.holdFetch = Completer<void>();
        final check = f.orders.checkForUnpaid(); // will answer "preparing"
        await f.settle();
        final holds = [holdPoll, holdCheck];
        for (final hold in lastAnswersFirst ? holds.reversed : holds) {
          hold.complete();
          await f.settle();
        }
        await Future.wait([poll, check]);
        expect(f.orders.unpaidTransferOrders, isEmpty);
        f.orders.dispose();
      }
    });

    test('the request fails: keeps what it knew, does not throw', () async {
      final f = Fixture(stored: pairs([1]));
      f.server[key(1)] = unpaid('o1');
      await f.orders.start();
      f.fetchFails = true;
      await f.orders.checkForUnpaid();
      expect(f.orders.unpaidTransferOrders, hasLength(1));
      f.orders.dispose();
    });
  });

  group('start', () {
    test(
      'two stored pairs: one fetch with both keys, a stream with both',
      () async {
        final f = Fixture(stored: pairs([1, 2]));
        await f.orders.start();
        await f.settle();
        expect(f.fetches, [
          [key(1), key(2)],
        ]);
        expect(f.streams, [
          [key(1), key(2)],
        ]);
        expect({for (final o in f.orders.orders) o.id}, {'o1', 'o2'});
        expect(f.orders.ids, {'o1', 'o2'});
        expect(f.orders.keyFor('o2'), key(2));
        expect(f.orders.contains('o1'), isTrue);
        expect(f.orders.keyFor('zz'), isNull);
        f.orders.dispose();
      },
    );

    test('is idempotent', () async {
      final f = Fixture(stored: pairs([1]));
      await Future.wait([f.orders.start(), f.orders.start()]);
      await f.orders.start();
      await f.settle();
      expect(f.fetches, hasLength(1));
      expect(f.streams, hasLength(1));
      f.orders.dispose();
    });

    test('nothing stored: no request at all', () async {
      final f = Fixture();
      await f.orders.start();
      await f.settle();
      expect(f.fetches, isEmpty);
      expect(f.streams, isEmpty);
      f.orders.dispose();
    });

    test('a stored key of the wrong shape is never sent', () async {
      final f = Fixture(
        stored: [
          StoredOrderKey('o1', key(1)),
          const StoredOrderKey('bad', 'short'),
          StoredOrderKey('', key(3)),
          StoredOrderKey('x' * 65, key(4)),
        ],
      );
      await f.orders.start();
      await f.settle();
      expect(f.fetches, [
        [key(1)],
      ]);
      expect(f.streams, [
        [key(1)],
      ]);
      expect(f.orders.ids, {'o1'});
      f.orders.dispose();
    });

    test('a failed first fetch drops nothing and polls', () async {
      final f = Fixture(stored: pairs([1]))..fetchFails = true;
      await f.orders.start();
      await f.settle();
      expect(f.orders.ids, {'o1'});
      expect(f.streams, isEmpty);
      expect(f.timers.single.delay, const Duration(seconds: 15));
      f.fetchFails = false;
      f.timers.single.fire();
      await f.settle();
      expect(f.orders.orders, hasLength(1));
      expect(f.streams, hasLength(1));
      f.orders.dispose();
    });
  });

  group('placeOrder', () {
    test(
      'stores the key before notifying, merges, reconnects with 3 keys',
      () async {
        final f = Fixture(stored: pairs([1, 2]));
        await f.orders.start();
        await f.settle();
        f.nextKey = () => key(3);

        final seenKeys = <String?>[];
        f.orders.addListener(() => seenKeys.add(f.orders.keyFor('o3')));
        await f.orders.placeOrder(Order.fromJson(orderJson('o3')));
        await f.settle();

        expect(seenKeys, isNotEmpty);
        expect(seenKeys.every((k) => k == key(3)), isTrue);
        expect(f.written.last.map((p) => p.id), ['o1', 'o2', 'o3']);
        expect(f.orders.orders.map((o) => o.id), contains('o3'));
        expect(f.streams, hasLength(2));
        expect(f.streams.last, [key(1), key(2), key(3)]);
        expect(f.aborted, [true, false]);
        f.orders.dispose();
      },
    );

    test('a refused order stores nothing and changes nothing', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      final api = OrderApiClient(
        client: MockClient((_) async => http.Response('no', 400)),
      );
      final broken = MyOrders(
        api: api,
        readKeys: () => const [],
        writeKeys: f.written.add,
      );
      await expectLater(
        broken.placeOrder(Order.fromJson(orderJson('o9'))),
        throwsA(isA<OrderRequestException>()),
      );
      expect(broken.ids, isEmpty);
      expect(f.written, isEmpty);
      broken.dispose();
      f.orders.dispose();
    });

    test('the 21st pair drops the oldest', () async {
      final f = Fixture();
      var n = 0;
      f.nextKey = () => key(++n);
      for (var i = 1; i <= 21; i++) {
        await f.orders.placeOrder(Order.fromJson(orderJson('o$i')));
      }
      await f.settle();
      expect(f.orders.ids, hasLength(20));
      expect(f.orders.contains('o1'), isFalse);
      expect(f.orders.contains('o21'), isTrue);
      expect(f.written.last, hasLength(20));
      expect(f.streams.last, hasLength(20));
      f.orders.dispose();
    });
  });

  group('stream events', () {
    test('update a remembered order, ignore a foreign one', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => Fixture.open(r, [
        utf8.encode(
          'data: ${jsonEncode(orderJson('o1', status: 'finished'))}\n\n',
        ),
        utf8.encode('data: ${jsonEncode(orderJson('zz'))}\n\n'),
      ]);
      await f.orders.start();
      await f.settle();
      expect(f.orders.orders.map((o) => o.id), ['o1']);
      expect(f.orders.orders.single.status, OrderStatus.finished);
      f.orders.dispose();
    });
  });

  group('a payment method switch', () {
    late StreamController<List<int>> live;

    void event(String method) => live.add(
      utf8.encode(
        'data: ${jsonEncode({...orderJson('o1', status: 'awaiting_payment', method: method), 'customerKey': 'never-kept'})}\n\n',
      ),
    );

    Future<Fixture> open(String method) async {
      live = StreamController<List<int>>();
      final f = Fixture(stored: pairs([1]));
      f.server[key(1)] = orderJson(
        'o1',
        status: 'awaiting_payment',
        method: method,
      );
      f.onStream = (_, _) => http.StreamedResponse(live.stream, 200);
      await f.orders.start();
      await f.settle();
      return f;
    }

    PaymentMethod methodOf(Fixture f) => f.orders.orders.single.paymentMethod;

    test('by staff arrives on the stream, is not ours, and keeps no key from '
        'the event', () async {
      final f = await open('cash');
      event('bank_transfer_static');
      await f.settle();
      expect(methodOf(f), PaymentMethod.bank_transfer_static);
      expect(
        jsonEncode(f.orders.orders.single.toJson()),
        isNot(contains('customerKey')),
      );
      expect(f.orders.keyFor('o1'), key(1));

      event('cash');
      await f.settle();
      expect(methodOf(f), PaymentMethod.cash);
      expect(f.orders.switchedToCashHere('o1'), isFalse);
      f.orders.dispose();
    });

    test('by the customer is ours even when the event beats the reply; a '
        'later staff switch is not', () async {
      final f = await open('bank_transfer_static');
      final reply = Completer<void>();
      f.onAction = (_) async {
        await reply.future;
        return f._json(
          orderJson('o1', status: 'awaiting_payment', method: 'cash'),
        );
      };
      final done = f.orders.switchToCash('o1');
      event('cash');
      await f.settle();
      expect(methodOf(f), PaymentMethod.cash);
      expect(f.orders.switchedToCashHere('o1'), isTrue);
      reply.complete();
      await done;
      expect(f.orders.switchedToCashHere('o1'), isTrue);

      event('bank_transfer_static');
      await f.settle();
      expect(f.orders.switchedToCashHere('o1'), isFalse);
      event('cash');
      await f.settle();
      expect(f.orders.switchedToCashHere('o1'), isFalse);
      f.orders.dispose();
    });

    test('refused is not ours; without an answer it stays ours, also after a '
        'refused retry', () async {
      final f = await open('bank_transfer_static');
      f.onAction = (_) async => Fixture.refuse(500);
      await expectLater(
        f.orders.switchToCash('o1'),
        throwsA(isA<OrderRequestException>()),
      );
      expect(f.orders.switchedToCashHere('o1'), isFalse);

      f.onAction = (_) async => throw http.ClientException('down');
      await expectLater(
        f.orders.switchToCash('o1'),
        throwsA(isA<OrderRequestException>()),
      );
      expect(f.orders.switchedToCashHere('o1'), isTrue);

      f.onAction = (_) async => Fixture.refuse(409);
      await expectLater(
        f.orders.switchToCash('o1'),
        throwsA(isA<OrderRequestException>()),
      );
      expect(f.orders.switchedToCashHere('o1'), isTrue);
      f.orders.dispose();
    });
  });

  group('refused stream', () {
    test(
      '503: polls at 15 s then 30 s, one stream try per poll, never at 2 s',
      () async {
        final f = Fixture(stored: pairs([1]));
        f.onStream = (i, r) => Fixture.refuse(503);
        await f.orders.start();
        await f.settle();
        // Only the first stream try so far, and a 15 s timer.
        expect(f.streams, hasLength(1));
        expect(f.timers.map((t) => t.delay), [const Duration(seconds: 15)]);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(f.streams, hasLength(1), reason: 'no 2 s style retry');

        f.timers[0].fire();
        await f.settle();
        expect(f.fetches, hasLength(2));
        expect(f.streams, hasLength(2));
        expect(f.timers[1].delay, const Duration(seconds: 30));

        f.timers[1].fire();
        await f.settle();
        expect(f.fetches, hasLength(3));
        expect(f.streams, hasLength(3));
        expect(f.timers[2].delay, const Duration(seconds: 30));
        f.orders.dispose();
      },
    );

    test('400 is treated like 503', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => Fixture.refuse(400);
      await f.orders.start();
      await f.settle();
      expect(f.timers.single.delay, const Duration(seconds: 15));
      expect(f.streams, hasLength(1));
      f.orders.dispose();
    });

    test('polling stops once a retried stream is accepted', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => i == 0 ? Fixture.refuse(503) : Fixture.open(r);
      await f.orders.start();
      await f.settle();
      f.timers[0].fire();
      await f.settle();
      expect(f.streams, hasLength(2));
      f.timers[1].fire();
      await f.settle();
      expect(f.fetches, hasLength(2), reason: 'no poll fetch after accept');
      expect(f.timers, hasLength(2));
      f.orders.dispose();
    });

    test(
      '404: one refetch, missing keys dropped, no stream when none left',
      () async {
        final f = Fixture(stored: pairs([1, 2]));
        f.onStream = (i, r) => Fixture.refuse(404);
        await f.orders.start();
        // The server forgets both orders before the stream opens.
        f.server.clear();
        await f.settle();
        expect(f.fetches, hasLength(2));
        expect(f.orders.ids, isEmpty);
        expect(f.written.last, isEmpty);
        expect(f.streams, hasLength(1), reason: 'no stream with no keys');
        expect(f.timers.where((t) => t.isActive), isEmpty);
        f.orders.dispose();
      },
    );

    test('404: the stream reopens with the keys that remain', () async {
      final f = Fixture(stored: pairs([1, 2]));
      f.onStream = (i, r) => i == 0 ? Fixture.refuse(404) : Fixture.open(r);
      await f.orders.start();
      f.server.remove(key(2));
      await f.settle();
      expect(f.orders.ids, {'o1'});
      expect(f.streams, [
        [key(1), key(2)],
        [key(1)],
      ]);
      f.orders.dispose();
    });

    test('404 then a failed refetch drops nothing and polls', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => Fixture.refuse(404);
      await f.orders.start();
      f.fetchFails = true;
      await f.settle();
      expect(f.orders.ids, {'o1'});
      expect(f.written, isEmpty);
      expect(f.timers.single.delay, const Duration(seconds: 15));
      expect(f.streams, hasLength(1));
      f.orders.dispose();
    });

    test('a second 404 in a row polls instead of looping', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => Fixture.refuse(404);
      await f.orders.start();
      await f.settle();
      expect(f.streams, hasLength(2));
      expect(f.timers.single.delay, const Duration(seconds: 15));
      f.orders.dispose();
    });

    test(
      'a refused stream after an accepted one polls at 15 s again',
      () async {
        final f = Fixture(stored: pairs([1]));
        final body = StreamController<List<int>>();
        f.onStream = (i, r) => switch (i) {
          0 => Fixture.refuse(503),
          1 => http.StreamedResponse(body.stream, 200),
          _ => Fixture.refuse(503),
        };
        await f.orders.start();
        await f.settle();
        f.timers[0].fire();
        await f.settle();
        expect(f.timers[1].delay, const Duration(seconds: 30));
        f.timers[1].fire(); // accepted: polling stops
        await f.settle();
        expect(f.timers, hasLength(2));
        // The stream drops, the client retries and is refused.
        await body.close();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await f.settle();
        expect(f.timers, hasLength(3));
        expect(f.timers[2].delay, const Duration(seconds: 15));
        f.orders.dispose();
      },
    );

    test('a 404 on the stream tried in a poll only refetches', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => i == 0
          ? Fixture.refuse(503)
          : i == 1
          ? Fixture.refuse(404)
          : Fixture.open(r);
      await f.orders.start();
      await f.settle();
      f.timers[0].fire();
      await f.settle();
      expect(f.streams, hasLength(2));
      expect(f.fetches, hasLength(3), reason: 'start, poll, 404 refetch');
      expect(f.timers.where((t) => t.isActive), hasLength(1));
      f.timers[1].fire();
      await f.settle();
      expect(f.streams, hasLength(3), reason: 'next poll tries again');
      f.orders.dispose();
    });

    test('a key-set change cancels the poll timer', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => i == 0 ? Fixture.refuse(503) : Fixture.open(r);
      await f.orders.start();
      await f.settle();
      final timer = f.timers.single;
      expect(timer.isActive, isTrue);
      f.nextKey = () => key(2);
      await f.orders.placeOrder(Order.fromJson(orderJson('o2')));
      await f.settle();
      expect(timer.cancelled, isTrue);
      expect(f.streams.last, [key(1), key(2)]);
      f.orders.dispose();
    });

    test('dispose cancels the stream and the timer', () async {
      final f = Fixture(stored: pairs([1]));
      f.onStream = (i, r) => Fixture.refuse(503);
      await f.orders.start();
      await f.settle();
      f.orders.dispose();
      expect(f.timers.single.cancelled, isTrue);

      final g = Fixture(stored: pairs([1]));
      await g.orders.start();
      await g.settle();
      g.orders.dispose();
      await g.settle();
      expect(g.aborted, [true]);
    });
  });

  group('pruning', () {
    test('a pair missing from a successful reply is dropped', () async {
      final f = Fixture(stored: pairs([1, 2]));
      await f.orders.start();
      await f.settle();
      f.server.remove(key(2));
      await f.orders.refresh();
      await f.settle();
      expect(f.orders.ids, {'o1'});
      expect(f.written.last.map((p) => p.id), ['o1']);
      expect(f.streams.last, [key(1)]);
      f.orders.dispose();
    });

    test('a network error drops nothing', () async {
      final f = Fixture(stored: pairs([1, 2]));
      await f.orders.start();
      await f.settle();
      f.fetchFails = true;
      await f.orders.refresh();
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.orders.orders, hasLength(2));
      f.orders.dispose();
    });

    test('a pair added while a fetch was in flight is kept', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      f.nextKey = () => key(2);
      final hold = f.holdFetch = Completer<void>();
      final refresh = f.orders.refresh();
      await f.settle();
      expect(f.fetches, hasLength(2), reason: 'the GET is in flight');
      await f.orders.placeOrder(Order.fromJson(orderJson('o2')));
      expect(f.orders.ids, {'o1', 'o2'});
      hold.complete();
      await refresh;
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.storage.map((p) => p.id), ['o1', 'o2']);
      f.orders.dispose();
    });

    test('an order of an unknown status is not an omitted order', () async {
      final f = Fixture(stored: pairs([1, 2]));
      await f.orders.start();
      await f.settle();
      f.server[key(1)] = orderJson('o1', status: 'brand_new');
      await f.orders.refresh();
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.written, isEmpty);
      // Nothing is dropped from that reply, even an order really absent.
      f.server.remove(key(2));
      await f.orders.refresh();
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.written, isEmpty);
      // Once every entry reads, the absent one goes and the other stays.
      f.server[key(1)] = orderJson('o1');
      await f.orders.refresh();
      expect(f.orders.ids, {'o1'});
      expect(f.storage.map((p) => p.id), ['o1']);
      f.orders.dispose();
    });

    test('404 refetch with an unknown status keeps the pair', () async {
      final f = Fixture(stored: pairs([1, 2]));
      f.onStream = (i, r) => i == 0 ? Fixture.refuse(404) : Fixture.open(r);
      await f.orders.start();
      f.server[key(1)] = orderJson('o1', status: 'brand_new');
      f.server.remove(key(2));
      await f.settle();
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.written, isEmpty);
      f.orders.dispose();
    });

    test('a poll with an unknown status keeps the pair', () async {
      final f = Fixture(stored: pairs([1, 2]));
      f.onStream = (i, r) => Fixture.refuse(503);
      await f.orders.start();
      await f.settle();
      f.server[key(1)] = orderJson('o1', status: 'brand_new');
      f.server.remove(key(2));
      f.timers[0].fire();
      await f.settle();
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.written, isEmpty);
      f.orders.dispose();
    });

    test('a reply older than a merged event does not overwrite it', () async {
      final f = Fixture(stored: pairs([1]));
      f.server[key(1)] = orderJson(
        'o1',
        status: 'awaiting_payment',
        method: 'bank_transfer_static',
      );
      await f.orders.start();
      await f.settle();
      final hold = f.holdFetch = Completer<void>();
      final refresh = f.orders.refresh();
      await f.settle();
      // Answered awaiting_payment, still held; now a newer copy arrives.
      await f.orders.switchToCash('o1');
      expect(f.orders.orders.single.paymentMethod, PaymentMethod.cash);
      expect(f.orders.orders.single.status, OrderStatus.awaiting_payment);
      hold.complete();
      await refresh;
      expect(f.orders.orders.single.paymentMethod, PaymentMethod.cash);
      expect(f.orders.orders.single.status, OrderStatus.awaiting_payment);
      f.orders.dispose();
    });

    test('two tabs: storage changed in between is merged, not lost', () async {
      final f = Fixture(stored: pairs([1, 2]));
      await f.orders.start();
      await f.settle();
      // Another tab adds o3 and this tab prunes o2.
      f.storage = [
        ...f.storage,
        ...pairs([3]),
      ];
      f.server[key(3)] = orderJson('o3');
      f.server.remove(key(2));
      await f.orders.refresh();
      expect(f.storage.map((p) => p.id), ['o1', 'o3']);
      expect(f.orders.ids, {'o1', 'o3'});
      expect(f.streams.last, [key(1), key(3)]);

      // Another tab adds o4 while this tab places o5.
      f.storage = [
        ...f.storage,
        ...pairs([4]),
      ];
      f.nextKey = () => key(5);
      await f.orders.placeOrder(Order.fromJson(orderJson('o5')));
      expect(f.storage.map((p) => p.id).toSet(), {'o1', 'o3', 'o4', 'o5'});
      expect(f.orders.ids, {'o1', 'o3', 'o4', 'o5'});
      f.orders.dispose();
    });

    test('merging still keeps at most 20 pairs', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      f.storage = [...pairs(List.generate(20, (i) => i + 10))];
      f.nextKey = () => key(60);
      await f.orders.placeOrder(Order.fromJson(orderJson('o60')));
      expect(f.storage, hasLength(20));
      expect(f.storage.last.id, 'o60');
      f.orders.dispose();
    });

    test('placeOrder does not wait on a hung first GET /my-orders: the key '
        'is stored, and the late load keeps the new order', () async {
      final f = Fixture(stored: pairs([1]));
      f.nextKey = () => key(2);
      final hold = f.holdFetch = Completer<void>();

      // start() was never awaited: the first load is held at the server.
      await f.orders
          .placeOrder(Order.fromJson(orderJson('o2')))
          .timeout(const Duration(seconds: 5));
      expect(f.fetches, hasLength(1), reason: 'the first load is in flight');
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.storage.map((p) => p.id), ['o1', 'o2']);
      expect(f.orders.keyFor('o2'), key(2));
      expect(f.orders.orders.map((o) => o.id), ['o2']);

      // The held load answers now; it asked about o1 only.
      hold.complete();
      await f.settle();
      expect(f.orders.ids, {'o1', 'o2'});
      expect(f.orders.orders.map((o) => o.id).toSet(), {'o1', 'o2'});
      expect(f.storage.map((p) => p.id), ['o1', 'o2']);
      f.orders.dispose();
    });

    test(
      'a refused order stores nothing even while the first load is held',
      () async {
        final f = Fixture(stored: pairs([1]));
        final broken = MyOrders(
          api: OrderApiClient(
            retryDelay: const Duration(milliseconds: 10),
            client: MockClient.streaming(
              (request, _) async => request.url.path == '/api/orders'
                  ? Fixture.refuse(409)
                  : Fixture.open(request),
            ),
          ),
          readKeys: () => f.storage,
          writeKeys: (p) => f.written.add(p),
          startTimer: (d, c) => FakeTimer(d, c),
        );
        await expectLater(
          broken
              .placeOrder(Order.fromJson(orderJson('o2')))
              .timeout(const Duration(seconds: 5)),
          throwsA(isA<OrderRequestException>()),
        );
        expect(broken.ids, {'o1'});
        expect(f.written, isEmpty);
        broken.dispose();
        f.orders.dispose();
      },
    );

    test('placeOrder disposed while the POST is in flight: no throw, the '
        'key is still stored, nothing is told or opened', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      f.nextKey = () => key(2);
      f.holdPost = Completer<void>();
      final streamsBefore = f.streams.length;

      final placing = f.orders.placeOrder(Order.fromJson(orderJson('o2')));
      await f.settle();
      // The POST has reached the server and is waiting there.
      expect(f.others.where((r) => r.method == 'POST'), hasLength(1));
      f.orders.dispose();
      f.holdPost!.complete();
      await placing;
      await f.settle();

      expect(f.written.last.map((p) => p.id), ['o1', 'o2']);
      expect(f.streams, hasLength(streamsBefore));
    });

    test('pairs another tab stored are loaded at once: orders, not only ids, '
        'after a placeOrder', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      // Another tab placed o3; this tab places o5.
      f.storage = [
        ...f.storage,
        ...pairs([3]),
      ];
      f.server[key(3)] = orderJson('o3');
      f.nextKey = () => key(5);
      await f.orders.placeOrder(Order.fromJson(orderJson('o5')));
      await f.settle();

      expect(f.orders.ids, {'o1', 'o3', 'o5'});
      expect(f.orders.orders.map((o) => o.id), containsAll(['o1', 'o3', 'o5']));
      expect(f.fetches.last, contains(key(3)));
      f.orders.dispose();
    });

    test(
      'pairs another tab stored are loaded at once after a prune too',
      () async {
        final f = Fixture(stored: pairs([1, 2]));
        await f.orders.start();
        await f.settle();
        f.storage = [
          ...f.storage,
          ...pairs([3]),
        ];
        f.server[key(3)] = orderJson('o3');
        f.server.remove(key(2)); // this tab prunes o2 ...
        await f.orders.refresh(); // ... and adopts o3 while writing
        await f.settle();

        expect(f.orders.ids, {'o1', 'o3'});
        expect(f.orders.orders.map((o) => o.id), containsAll(['o1', 'o3']));
        f.orders.dispose();
      },
    );

    test('merge numbers of a dropped or capped pair are forgotten', () async {
      final f = Fixture(stored: pairs([1, 2]));
      await f.orders.start();
      await f.settle();
      var n = 2;
      f.nextKey = () => key(++n);
      // Every remembered order has one merge number: 2 loaded, 3 placed ...
      for (var i = 0; i < 3; i++) {
        await f.orders.placeOrder(Order.fromJson(orderJson('p$i')));
      }
      expect(f.orders.mergeMarksForTest, 5);
      // ... one is pruned by a reply that no longer has it ...
      f.server.remove(key(3));
      await f.orders.refresh();
      expect(f.orders.contains('p0'), isFalse);
      expect(f.orders.mergeMarksForTest, 4);
      // ... and the 20-pair cap drops the oldest ones with theirs.
      for (var i = 10; i < 30; i++) {
        await f.orders.placeOrder(Order.fromJson(orderJson('q$i')));
      }
      expect(f.orders.ids, hasLength(20));
      expect(f.orders.mergeMarksForTest, 20);
      f.orders.dispose();
    });

    test('finished 25 h ago is dropped, 23 h ago kept', () async {
      final f = Fixture(stored: pairs([1, 2, 3]));
      f.server[key(1)] = orderJson(
        'o1',
        status: 'finished',
        age: const Duration(hours: 25),
      );
      f.server[key(2)] = orderJson(
        'o2',
        status: 'finished',
        age: const Duration(hours: 23),
      );
      f.server[key(3)] = orderJson('o3', age: const Duration(hours: 30));
      await f.orders.start();
      await f.settle();
      // o3 is still preparing: kept however old.
      expect(f.orders.ids, {'o2', 'o3'});
      expect(f.written.last.map((p) => p.id), ['o2', 'o3']);
      f.orders.dispose();
    });

    test('an expired order is kept while its renew window is open', () async {
      final f = Fixture(stored: pairs([1, 2]));
      f.server[key(1)] = orderJson(
        'o1',
        status: 'cancelled',
        method: 'bank_transfer',
        age: const Duration(hours: 30),
        due: now.subtract(const Duration(minutes: 10)),
      );
      f.server[key(2)] = orderJson(
        'o2',
        status: 'cancelled',
        method: 'bank_transfer',
        age: const Duration(hours: 30),
        due: now.subtract(const Duration(hours: 26)),
      );
      await f.orders.start();
      await f.settle();
      expect(f.orders.ids, {'o1'});
      f.orders.dispose();
    });
  });

  group('payment calls', () {
    test('send the key of that id and merge the reply', () async {
      final f = Fixture(stored: pairs([1, 2]));
      await f.orders.start();
      await f.settle();
      await f.orders.switchToCash('o2');
      await f.orders.renewPayment('o1');
      expect(f.others.map((r) => r.url.path), [
        '/api/orders/o2/switch-to-cash',
        '/api/orders/o1/renew-payment',
      ]);
      expect(f.others[0].headers['X-Order-Key'], key(2));
      expect(f.others[1].headers['X-Order-Key'], key(1));
      f.orders.dispose();
    });

    test('a 404 leaves state unchanged and shows no key', () async {
      final f = Fixture(stored: pairs([1]));
      await f.orders.start();
      await f.settle();
      f.server[key(1)] = {...f.server[key(1)]!, 'id': 'other'};
      var notified = 0;
      f.orders.addListener(() => notified++);
      Object? error;
      try {
        await f.orders.switchToCash('o1');
      } on OrderRequestException catch (e) {
        error = e;
      }
      expect((error as OrderRequestException).statusCode, 404);
      expect(error.toString(), isNot(contains(key(1))));
      expect(notified, 0);
      expect(f.orders.ids, {'o1'});
      f.orders.dispose();
    });

    test('no key for the id: 404 without any request', () async {
      final f = Fixture();
      await expectLater(
        f.orders.switchToCash('nope'),
        throwsA(
          isA<OrderRequestException>().having((e) => e.statusCode, 's', 404),
        ),
      );
      expect(f.others, isEmpty);
      f.orders.dispose();
    });
  });

  test('toString shows no key', () async {
    final f = Fixture(stored: pairs([1]));
    await f.orders.start();
    await f.settle();
    expect(f.orders.toString(), isNot(contains(key(1))));
    expect(f.orders.orders.single.toString(), isNot(contains(key(1))));
    f.orders.dispose();
  });
}
