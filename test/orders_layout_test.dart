import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:food_orders/shared/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/l10n_app.dart';
import 'helpers/orders_page.dart';
import 'helpers/staff_session.dart';

// orders-split-restaurant-layout: the orders screen as two columns or two
// tabs, and the function that splits and sorts the orders.

final now = DateTime.utc(2026, 12, 30, 12);

Order make(
  String id,
  OrderStatus status, {
  PaymentMethod method = PaymentMethod.cash,
  DateTime? due,
  DateTime? placedAt,
  DateTime? paidAt,
}) => Order(
  id: id,
  customerName: 'Khách $id',
  items: [OrderItem(name: 'Trà đá', quantity: 1, price: 4000)],
  status: status,
  placedAt: placedAt ?? now.subtract(const Duration(hours: 1)),
  paymentMethod: method,
  paymentDueAt: due,
  paymentFinishedAt: paidAt,
);

Order lapsed(String id, {DateTime? placedAt}) => make(
  id,
  OrderStatus.awaiting_payment,
  method: PaymentMethod.bank_transfer,
  due: now.subtract(const Duration(seconds: 1)),
  placedAt: placedAt,
);

List<String> ids(List<Order> orders) => [for (final o in orders) o.id];

void main() {
  group('splitOrders', () {
    test('each status goes to its list; a cash paid order is handled', () {
      final split = splitOrders([
        for (final s in OrderStatus.values) make(s.name, s),
      ], now);
      expect(ids(split.waiting), ['awaiting_payment']);
      expect(ids(split.handled).toSet(), {
        'preparing',
        'paid',
        'finished',
        'cancelled',
      });
    });

    test('an unpaid order waits, whatever its method, until it lapses', () {
      final split = splitOrders([
        make('cash', OrderStatus.awaiting_payment),
        make(
          'static',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer_static,
        ),
        make(
          'live',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer,
          due: now.add(const Duration(seconds: 1)),
        ),
        lapsed('lapsed'),
      ], now);
      expect(ids(split.waiting).toSet(), {'cash', 'static', 'live'});
      expect(ids(split.handled), ['lapsed']);
    });

    test('handled: by status first, whatever the payment time', () {
      DateTime at(int minutes) => now.add(Duration(minutes: minutes));
      final split = splitOrders([
        make('cancelled', OrderStatus.cancelled, paidAt: at(1)),
        make('finished', OrderStatus.finished, paidAt: at(2)),
        make('paid', OrderStatus.paid, paidAt: at(3)),
        make('preparing', OrderStatus.preparing, paidAt: at(4)),
      ], now);
      expect(ids(split.handled), [
        'preparing',
        'paid',
        'finished',
        'cancelled',
      ]);
    });

    test('handled: inside each status the earliest payment is on top', () {
      for (final status in [
        OrderStatus.preparing,
        OrderStatus.paid,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]) {
        final split = splitOrders([
          make('1', status, paidAt: now.add(const Duration(minutes: 5))),
          make('2', status, paidAt: now),
          make('3', status, paidAt: now.add(const Duration(minutes: 2))),
        ], now);
        expect(ids(split.handled), ['2', '3', '1'], reason: status.name);
      }
    });

    test('handled: a lapsed order sorts among the cancelled by time', () {
      final split = splitOrders([
        make(
          'late',
          OrderStatus.cancelled,
          placedAt: now.subtract(const Duration(minutes: 5)),
        ),
        lapsed('mid', placedAt: now.subtract(const Duration(minutes: 10))),
        make(
          'early',
          OrderStatus.cancelled,
          placedAt: now.subtract(const Duration(minutes: 15)),
        ),
      ], now);
      expect(ids(split.handled), ['early', 'mid', 'late']);
    });

    test('handled: without a payment time the placed time counts', () {
      final split = splitOrders([
        make('old', OrderStatus.finished, placedAt: now),
        make(
          'later',
          OrderStatus.finished,
          placedAt: now.subtract(const Duration(hours: 9)),
          paidAt: now.add(const Duration(minutes: 1)),
        ),
        make(
          'earlier',
          OrderStatus.finished,
          placedAt: now.subtract(const Duration(hours: 9)),
          paidAt: now.subtract(const Duration(minutes: 1)),
        ),
      ], now);
      expect(ids(split.handled), ['earlier', 'old', 'later']);
    });

    test('handled: equal status and time go by id, a lapsed order counts as '
        'cancelled', () {
      final orders = [
        make('1', OrderStatus.cancelled, placedAt: now),
        lapsed('2', placedAt: now),
        make('3', OrderStatus.finished, placedAt: now),
        make('4', OrderStatus.paid, placedAt: now),
        make('5', OrderStatus.preparing, placedAt: now),
        make('6', OrderStatus.preparing, placedAt: now),
      ];
      const sorted = ['5', '6', '4', '3', '1', '2'];
      expect(ids(splitOrders(orders, now).handled), sorted);
      expect(ids(splitOrders(orders.reversed.toList(), now).handled), sorted);
    });

    test('the same moment in UTC and in local time is a tie', () {
      // Same status, so only the time and then the id can decide.
      final orders = [
        make('1', OrderStatus.preparing, paidAt: now),
        make('2', OrderStatus.preparing, placedAt: now.toLocal()),
      ];
      expect(ids(splitOrders(orders, now).handled), ['1', '2']);
      expect(ids(splitOrders(orders.reversed.toList(), now).handled), [
        '1',
        '2',
      ]);
    });

    test('waiting: the newest placed first, then by id', () {
      final split = splitOrders([
        make('1', OrderStatus.awaiting_payment, placedAt: now),
        make('2', OrderStatus.awaiting_payment, placedAt: now),
        make(
          '3',
          OrderStatus.awaiting_payment,
          placedAt: now.add(const Duration(minutes: 1)),
        ),
      ], now);
      expect(ids(split.waiting), ['3', '2', '1']);
    });
  });

  group('the screen', () {
    late int rings;
    late DateTime clock;

    setUp(() {
      rings = 0;
      clock = now;
      useFakeStaffSession();
      // Answers a status change like the server does.
      OrderRepository.instance.setApiForTest(
        OrderApiClient(
          client: MockClient((r) async {
            final id = r.url.pathSegments.last;
            final order = OrderRepository.instance.orders.firstWhere(
              (o) => o.id == id,
            );
            final status = (jsonDecode(r.body) as Map)['status'] as String;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(
                  order
                      .copyWith(status: OrderStatus.values.byName(status))
                      .toJson(),
                ),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
    });
    tearDown(() {
      resetStaffSession();
      OrderRepository.instance
        ..setApiForTest(OrderApiClient())
        ..setOrdersForTest(const []);
    });

    Future<void> pump(
      WidgetTester tester,
      List<Order> orders, {
      required double width,
      double height = 800,
      double textScale = 1.0,
    }) async {
      OrderRepository.instance.setOrdersForTest(orders);
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        l10nApp(
          theme: restaurantTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: OrdersPage(now: () => clock, chime: () => rings++),
        ),
      );
    }

    Future<void> arrive(WidgetTester tester, List<Order> orders) async {
      OrderRepository.instance.setOrdersForTest(orders);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Finder card(String id) => find.textContaining('Khách $id');
    TabController tabs(WidgetTester tester) =>
        DefaultTabController.of(tester.element(find.byType(TabBar)));

    final cooking = make('cook', OrderStatus.preparing);
    final unpaid = make('wait', OrderStatus.awaiting_payment);

    testWidgets('1000 px: two columns with their names, the count in red on '
        'the right one', (tester) async {
      await pump(tester, [cooking, unpaid], width: 1000);
      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(ListView), findsNWidgets(2));
      final left = tester.getRect(find.text('Đơn đã nhận'));
      final right = tester.getRect(find.text('Chờ xác nhận thanh toán'));
      // Left takes 3 of 5 parts of the width.
      expect(tester.getRect(card('cook')).right, lessThan(600));
      expect(tester.getRect(card('wait')).left, greaterThan(600));
      expect(left.right, lessThan(600));
      expect(right.left, greaterThan(600));

      expect(find.byType(WaitingCountCircle), findsOneWidget);
      expect(waitingCount('1'), findsOneWidget);
      expect(
        tester.getRect(find.byType(WaitingCountCircle)).left,
        greaterThan(right.left),
      );
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(WaitingCountCircle),
          matching: find.byType(Container),
        ),
      );
      expect((box.decoration! as ShapeDecoration).color, Colors.red);
      expect(
        tester.widget<Text>(waitingCount('1')).style!.color,
        restaurantTheme().scaffoldBackgroundColor,
      );
    });

    testWidgets('the width decides: columns from 720 px, tabs below', (
      tester,
    ) async {
      await pump(tester, [cooking], width: kTwoColumnMinWidth);
      expect(find.byType(TabBar), findsNothing);
      await pump(tester, [cooking], width: kTwoColumnMinWidth - 1);
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('400 px: two tabs; the waiting order is on the second one, '
        'which has the count', (tester) async {
      await pump(tester, [cooking, unpaid], width: 400);
      expect(card('cook'), findsOneWidget);
      expect(card('wait'), findsNothing);
      expect(
        find.descendant(of: find.byType(Tab).last, matching: waitingCount('1')),
        findsOneWidget,
      );
      await openWaitingTab(tester);
      expect(card('wait'), findsOneWidget);
      expect(card('cook'), findsNothing);
    });

    for (final (name, width) in [('two columns', 1000.0), ('tabs', 400.0)]) {
      testWidgets('$name: a new unpaid order rings once, shows one snackbar '
          'and counts; the open tab stays', (tester) async {
        await pump(tester, [cooking, unpaid], width: width);
        await arrive(tester, [
          make('new', OrderStatus.awaiting_payment),
          cooking,
          unpaid,
        ]);
        expect(rings, 1);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('Đơn mới từ Khách new'), findsOneWidget);
        expect(find.byType(SnackBarAction), findsNothing);
        expect(waitingCount('2'), findsOneWidget);
        expect(card('cook'), findsOneWidget);
        if (width < kTwoColumnMinWidth) expect(tabs(tester).index, 0);
      });

      testWidgets('$name: confirming the cash moves the card and removes the '
          'circle', (tester) async {
        await pump(tester, [unpaid], width: width);
        if (width < kTwoColumnMinWidth) await openWaitingTab(tester);
        expect(waitingCount('1'), findsOneWidget);
        await tester.tap(find.text('Đã nhận thanh toán'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chuyển sang Đang chuẩn bị'));
        await tester.pumpAndSettle();
        expect(find.byType(WaitingCountCircle), findsNothing);
        expect(
          find.text('Không có đơn nào chờ xác nhận thanh toán.'),
          findsOneWidget,
        );
      });
    }

    testWidgets('marking the top order as served moves it below the ones '
        'still cooking', (tester) async {
      await pump(tester, [
        make(
          'second',
          OrderStatus.preparing,
          paidAt: now.add(const Duration(minutes: 1)),
        ),
        make('first', OrderStatus.preparing, paidAt: now),
      ], width: 1000);
      double top(String id) => tester.getTopLeft(card(id)).dy;
      expect(top('first'), lessThan(top('second')));

      await tester.tap(find.text('Đánh dấu đã phục vụ').first);
      await tester.pumpAndSettle();
      expect(find.text('Đánh dấu đã phục vụ'), findsOneWidget);
      expect(top('first'), greaterThan(top('second')));
    });

    testWidgets('a cancel removes the circle too', (tester) async {
      await pump(tester, [unpaid], width: 1000);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Hủy đơn này'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Có'));
      await tester.pumpAndSettle();
      expect(find.byType(WaitingCountCircle), findsNothing);
      expect(tester.getRect(card('wait')).right, lessThan(600));
    });

    testWidgets('a changed payment method keeps the count and rings nothing', (
      tester,
    ) async {
      await pump(tester, [unpaid], width: 1000);
      await arrive(tester, [
        make(
          'wait',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer_static,
        ),
      ]);
      expect(waitingCount('1'), findsOneWidget);
      expect(rings, 0);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('an order that lapses moves to the left list by itself', (
      tester,
    ) async {
      await pump(tester, [
        make(
          'late',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer,
          due: now.add(const Duration(seconds: 30)),
        ),
      ], width: 1000);
      expect(waitingCount('1'), findsOneWidget);
      expect(tester.getRect(card('late')).left, greaterThan(600));
      clock = now.add(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 31));
      expect(find.byType(WaitingCountCircle), findsNothing);
      expect(tester.getRect(card('late')).right, lessThan(600));
    });

    testWidgets('99+ above 99, with the full number for screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      List<Order> many(int n) => [
        for (var i = 0; i < n; i++) make('$i', OrderStatus.awaiting_payment),
      ];
      await pump(tester, many(99), width: 1000);
      expect(waitingCount('99'), findsOneWidget);
      await arrive(tester, many(120));
      expect(waitingCount('99+'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('120 đơn chờ xác nhận thanh toán')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('each column has its own empty message; with no orders at all '
        'the whole screen has one', (tester) async {
      const all = 'Chưa có đơn hàng nào. Đang chờ khách…';
      await pump(tester, [unpaid], width: 1000);
      expect(find.text('Chưa có đơn nào đã nhận.'), findsOneWidget);
      expect(find.text(all), findsNothing);
      await arrive(tester, [cooking]);
      expect(find.text('Chưa có đơn nào đã nhận.'), findsNothing);
      expect(
        find.text('Không có đơn nào chờ xác nhận thanh toán.'),
        findsOneWidget,
      );
      for (final width in [1000.0, 400.0]) {
        await pump(tester, [], width: width);
        expect(find.text(all), findsOneWidget);
        expect(find.byType(TabBar), findsNothing);
        expect(find.text('Đơn đã nhận'), findsNothing);
      }
    });

    testWidgets('the chosen tab survives an update, an empty list and a '
        'rotation', (tester) async {
      await pump(tester, [cooking, unpaid], width: 400);
      await openWaitingTab(tester);
      await arrive(tester, [
        make('new', OrderStatus.awaiting_payment),
        cooking,
        unpaid,
      ]);
      expect(card('new'), findsWidgets);
      expect(tabs(tester).index, 1);

      await arrive(tester, []);
      await arrive(tester, [cooking, unpaid]);
      expect(tabs(tester).index, 1);
      expect(card('wait'), findsOneWidget);

      tester.view.physicalSize = const Size(1000, 400);
      await tester.pump();
      expect(find.byType(TabBar), findsNothing);
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      expect(tabs(tester).index, 1);
      expect(card('wait'), findsOneWidget);
    });

    testWidgets('each list keeps its scroll position over an update and a '
        'tab change', (tester) async {
      final orders = [
        for (var i = 10; i < 30; i++) ...[
          make('c$i', OrderStatus.preparing),
          make('w$i', OrderStatus.awaiting_payment),
        ],
      ];
      double offset() => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;
      await pump(tester, orders, width: 400);
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      final scrolled = offset();
      expect(scrolled, greaterThan(500));

      await arrive(tester, [...orders, make('z', OrderStatus.cancelled)]);
      expect(offset(), scrolled);

      await openWaitingTab(tester);
      expect(offset(), 0);
      await tester.tap(find.text('Đơn đã nhận'));
      await tester.pumpAndSettle();
      expect(offset(), scrolled);
    });

    testWidgets('the two columns scroll apart from each other', (tester) async {
      await pump(tester, [
        for (var i = 10; i < 30; i++) ...[
          make('c$i', OrderStatus.preparing),
          make('w$i', OrderStatus.awaiting_payment),
        ],
      ], width: 1000);
      ScrollPosition at(int i) => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(ListView).at(i),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(at(0).pixels, greaterThan(300));
      expect(at(1).pixels, 0);
    });

    for (final (width, scale) in [
      (360.0, 1.0),
      (360.0, 2.0),
      (720.0, 1.0),
      (720.0, 2.0),
    ]) {
      testWidgets('fits at ${width.toInt()} px, text x$scale', (tester) async {
        final orders = [
          cooking,
          make('done', OrderStatus.finished),
          for (var i = 0; i < 100; i++)
            make('w$i', OrderStatus.awaiting_payment),
        ];
        await pump(tester, orders, width: width, textScale: scale);
        expect(tester.takeException(), isNull);
        if (width < kTwoColumnMinWidth) {
          await openWaitingTab(tester);
          expect(tester.takeException(), isNull);
        }
        expect(find.text('Đã nhận thanh toán'), findsWidgets);
      });
    }
  });
}
