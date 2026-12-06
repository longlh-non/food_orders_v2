import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/api/staff_session_client.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';
import 'package:food_orders/restaurant/state/order_feed_binding.dart';
import 'package:food_orders/restaurant/state/staff_session_controller.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/l10n_app.dart';
import 'helpers/staff_session.dart';

Map<String, Object?> orderJson(
  String id, {
  String status = 'preparing',
  String method = 'cash',
}) => {
  'id': id,
  'customerName': 'Khach $id',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': status,
  'placedAt': '2026-12-05T08:00:00.000',
  'paymentMethod': method,
  'paymentDueAt': null,
};

/// A fake backend for `GET /orders` and `GET /orders/stream` that records
/// every request, and lets a test push stream events.
class FeedServer {
  FeedServer({
    this.listStatus = 200,
    this.streamStatus = 200,
    List<Map<String, Object?>> orders = const [],
  }) : orders = List.of(orders);

  int listStatus;
  int streamStatus;
  final List<Map<String, Object?>> orders;
  final requests = <http.BaseRequest>[];
  final aborted = <bool>[];
  final _bodies = <StreamController<List<int>>>[];

  /// A list answer a test releases by hand, once set.
  Completer<http.StreamedResponse>? holdList;

  List<http.BaseRequest> get lists =>
      requests.where((r) => r.url.path == '/api/orders').toList();
  List<http.BaseRequest> get streams =>
      requests.where((r) => r.url.path == '/api/orders/stream').toList();

  /// Pushes one event to the newest open stream.
  void push(Map<String, Object?> order) =>
      _bodies.last.add(utf8.encode('data: ${jsonEncode(order)}\n\n'));

  http.StreamedResponse listAnswer() => http.StreamedResponse(
    Stream.value(utf8.encode(jsonEncode(orders))),
    listStatus,
  );

  OrderApiClient client() => OrderApiClient(
    retryDelay: const Duration(milliseconds: 10),
    client: MockClient.streaming((request, body) async {
      requests.add(request);
      final index = aborted.length;
      aborted.add(false);
      if (request.url.path == '/api/orders') {
        final hold = holdList;
        if (hold != null) return hold.future;
        return listAnswer();
      }
      if (streamStatus != 200) {
        return http.StreamedResponse(
          Stream.value(utf8.encode('no')),
          streamStatus,
        );
      }
      final body = StreamController<List<int>>();
      _bodies.add(body);
      if (request case http.Abortable(:final abortTrigger?)) {
        unawaited(
          abortTrigger.whenComplete(() {
            aborted[index] = true;
            body.addError(http.RequestAbortedException(request.url));
            body.close();
          }),
        );
      }
      return http.StreamedResponse(body.stream, 200);
    }),
  );
}

StaffSessionController newController(FakeStaffStorage storage) =>
    StaffSessionController(
      client: StaffSessionClient(
        client: MockClient((_) async => http.Response('', 204)),
      ),
      readSession: storage.read,
      writeSession: storage.write,
    );

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  final repo = OrderRepository.instance;
  late FakeStaffStorage storage;
  late StaffSessionController controller;
  late VoidCallback unbind;
  late FeedServer server;

  setUp(() async {
    await repo.stop();
    storage = FakeStaffStorage();
    controller = newController(storage);
    StaffSessionController.setInstanceForTest(controller);
    server = FeedServer(orders: [orderJson('o1')]);
    repo.setApiForTest(server.client());
    unbind = bindOrderFeed();
  });

  tearDown(() async {
    unbind();
    await repo.stop();
    repo.setApiForTest(OrderApiClient());
    resetStaffSession();
  });

  group('the feed follows the staff session', () {
    test('signed out: no order request at all', () async {
      await settle();
      expect(server.requests, isEmpty);
      expect(repo.running, isFalse);
    });

    test('signed in: the list and the stream carry X-Staff-Session', () async {
      controller.signIn(fakeStaffSession());
      await settle();
      expect(server.lists, hasLength(1));
      expect(server.streams, hasLength(1));
      for (final r in server.requests) {
        expect(r.headers['X-Staff-Session'], fakeStaffToken);
      }
      expect(repo.orders.map((o) => o.id), ['o1']);
    });

    test('a session restored before binding starts the feed at once', () async {
      unbind();
      controller.signIn(fakeStaffSession());
      unbind = bindOrderFeed();
      await settle();
      expect(server.lists, hasLength(1));
      expect(repo.running, isTrue);
    });

    test('sign-out stops the feed: cache cleared, stream cancelled', () async {
      controller.signIn(fakeStaffSession());
      await settle();
      expect(repo.orders, isNotEmpty);

      await controller.signOut();
      await settle();

      expect(repo.orders, isEmpty);
      expect(repo.running, isFalse);
      expect(
        server.aborted[server.requests.indexOf(server.streams.single)],
        isTrue,
      );
      // No reconnect after the cancel.
      expect(server.streams, hasLength(1));
    });

    test('sign in again after sign-out: one new feed', () async {
      controller.signIn(fakeStaffSession());
      await settle();
      await controller.signOut();
      await settle();
      controller.signIn(
        fakeStaffSession(token: 'SECONDtokenAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'),
      );
      await settle();
      expect(server.lists, hasLength(2));
      expect(server.streams, hasLength(2));
      expect(
        server.streams.last.headers['X-Staff-Session'],
        'SECONDtokenAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
      );
      expect(repo.orders.map((o) => o.id), ['o1']);
    });

    test('a 401 on the list ends the session and clears the cache', () async {
      server.listStatus = 401;
      controller.signIn(fakeStaffSession());
      await settle();
      expect(controller.signedIn, isFalse);
      expect(controller.sessionEnded, isTrue);
      expect(repo.orders, isEmpty);
      expect(repo.running, isFalse);
      expect(server.streams, isEmpty);
    });

    test('a 401 on the stream ends the session and clears the cache', () async {
      server.streamStatus = 401;
      controller.signIn(fakeStaffSession());
      await settle();
      expect(controller.signedIn, isFalse);
      expect(controller.sessionEnded, isTrue);
      expect(repo.orders, isEmpty);
      expect(repo.running, isFalse);
      expect(server.streams, hasLength(1));
    });

    test('a 401 from refresh ends the session and clears the cache', () async {
      controller.signIn(fakeStaffSession());
      await settle();
      server.listStatus = 401;
      await repo.refresh();
      expect(controller.signedIn, isFalse);
      expect(controller.sessionEnded, isTrue);
      expect(repo.orders, isEmpty);
    });

    test('a refresh while signed in sends the session header', () async {
      controller.signIn(fakeStaffSession());
      await settle();
      await repo.refresh();
      expect(server.lists, hasLength(2));
      expect(server.lists.last.headers['X-Staff-Session'], fakeStaffToken);
    });

    test('a late 401 for an old token does not end a newer session', () async {
      server.holdList = Completer<http.StreamedResponse>();
      controller.signIn(fakeStaffSession());
      await settle();
      // The first list is still pending; staff sign in again.
      final held = server.holdList!;
      server.holdList = null;
      const newer = 'NEWERtokenAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      controller.signIn(fakeStaffSession(token: newer));
      await settle();
      held.complete(http.StreamedResponse(Stream.value(utf8.encode('x')), 401));
      await settle();
      expect(controller.signedIn, isTrue);
      expect(controller.session!.token, newer);
      expect(repo.running, isTrue);
      expect(repo.orders.map((o) => o.id), ['o1']);
    });

    test('the controller ignores a 401 for a token it no longer holds', () {
      controller.signIn(
        fakeStaffSession(token: 'NEWERtokenAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'),
      );
      controller.endLocally(token: fakeStaffToken);
      expect(controller.signedIn, isTrue);
    });
  });

  group('no chime storm', () {
    Future<void> pumpPage(WidgetTester tester, void Function() chime) async {
      await tester.pumpWidget(l10nApp(home: OrdersPage(chime: chime)));
    }

    testWidgets('signing in with 3 preparing orders rings zero times; a new '
        'one rings once', (tester) async {
      server = FeedServer(
        orders: [orderJson('a1'), orderJson('a2'), orderJson('a3')],
      );
      repo.setApiForTest(server.client());
      var rings = 0;
      await tester.runAsync(() async {
        await pumpPage(tester, () => rings++);
        controller.signIn(fakeStaffSession());
        await settle();
        await tester.pump();
        expect(repo.orders, hasLength(3));
        expect(rings, 0);

        server.push(orderJson('a4'));
        await settle();
        await tester.pump();
        expect(repo.orders, hasLength(4));
        expect(rings, 1);
      });
      // Remove the page so its listener is gone before teardown.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a second sign-in after a sign-out does not ring for the '
        'orders loaded again', (tester) async {
      server = FeedServer(orders: [orderJson('a1'), orderJson('a2')]);
      repo.setApiForTest(server.client());
      var rings = 0;
      await tester.runAsync(() async {
        await pumpPage(tester, () => rings++);
        controller.signIn(fakeStaffSession());
        await settle();
        await tester.pump();
        await controller.signOut();
        await settle();
        await tester.pump();
        server.orders.add(orderJson('a3'));
        controller.signIn(fakeStaffSession());
        await settle();
        await tester.pump();
        expect(repo.orders, hasLength(3));
        expect(rings, 0);
      });
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an unpaid transfer order from the first load still rings '
        'once when it is paid', (tester) async {
      server = FeedServer(
        orders: [
          orderJson(
            't1',
            status: 'awaiting_payment',
            method: 'bank_transfer_static',
          ),
        ],
      );
      repo.setApiForTest(server.client());
      var rings = 0;
      await tester.runAsync(() async {
        await pumpPage(tester, () => rings++);
        controller.signIn(fakeStaffSession());
        await settle();
        await tester.pump();
        expect(rings, 0);

        server.push(
          orderJson('t1', status: 'paid', method: 'bank_transfer_static'),
        );
        await settle();
        await tester.pump();
        expect(rings, 1);

        server.push(
          orderJson('t1', status: 'preparing', method: 'bank_transfer_static'),
        );
        await settle();
        await tester.pump();
        expect(rings, 1);
      });
      await tester.pumpWidget(const SizedBox());
    });
  });
}
