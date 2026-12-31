import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/pages/order_status_dialogs.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/l10n_app.dart';
import 'helpers/orders_page.dart';
import 'helpers/staff_session.dart';

// qr-static-restaurant-orders: how staff see and confirm a no-amount
// (bank_transfer_static) order, and the `paid` status.

final now = DateTime.utc(2026, 11, 19, 10);

Order make(
  String id,
  OrderStatus status, {
  PaymentMethod method = PaymentMethod.bank_transfer_static,
  DateTime? due,
}) => Order(
  id: id,
  customerName: 'An',
  items: [OrderItem(name: 'Xôi thịt', quantity: 1, price: 25000)],
  status: status,
  placedAt: DateTime(2026, 11, 19),
  paymentMethod: method,
  paymentDueAt: due,
);

http.Response json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Finder confirmButton() =>
    find.widgetWithText(FilledButton, 'Đã nhận thanh toán');
Finder methodButton() =>
    find.widgetWithText(TextButton, 'Đổi phương thức thanh toán');
Finder cancelButton() => find.widgetWithText(OutlinedButton, 'Hủy đơn này');
Finder pickerButton() => find.widgetWithText(TextButton, 'Đổi trạng thái');
Finder mainButton() => find.widgetWithText(FilledButton, 'Đánh dấu đã phục vụ');

void main() {
  late List<http.Request> posts;
  late Future<http.Response> Function(http.Request) onPost;

  setUp(() {
    useFakeStaffSession();
    posts = [];
    onPost = (r) async {
      final patch = r.method == 'PATCH';
      final segments = r.url.pathSegments;
      final id = segments[segments.length - (patch ? 1 : 2)];
      final current = OrderRepository.instance.orders.firstWhere(
        (o) => o.id == id,
      );
      if (patch) {
        final status = (jsonDecode(r.body) as Map)['status'] as String;
        return json(
          current.copyWith(status: OrderStatus.values.byName(status)).toJson(),
        );
      }
      return json(
        switch (segments.last) {
          'staff-switch-to-cash' => current.copyWith(
            status: OrderStatus.awaiting_payment,
            paymentMethod: PaymentMethod.cash,
          ),
          _ => current,
        }.toJson(),
      );
    };
    OrderRepository.instance.setApiForTest(
      OrderApiClient(
        client: MockClient((r) async {
          if (r.method == 'GET') return json([]);
          posts.add(r);
          return onPost(r);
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
    double width = 800,
    double textScale = 1.0,
    void Function()? chime,
  }) async {
    OrderRepository.instance.setOrdersForTest(orders);
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      l10nApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: OrdersPage(now: () => now, chime: chime ?? () {}),
      ),
    );
  }

  group('an awaiting static order', () {
    testWidgets('label, unpaid chip, total, the three unpaid buttons in '
        'order; no DH line, no expired state; counts in the badge', (
      tester,
    ) async {
      await pump(tester, [make('order-482913', OrderStatus.awaiting_payment)]);
      expect(find.text('Chuyển khoản'), findsOneWidget);
      expect(find.text('Chưa thanh toán'), findsOneWidget);
      expect(find.text('Tổng: 25.000 VNĐ'), findsOneWidget);
      expect(find.textContaining('DH'), findsNothing);
      expect(find.textContaining('Nội dung chuyển khoản'), findsNothing);
      expect(find.text('Hết hạn thanh toán'), findsNothing);
      expect(find.text('Đã giao'), findsNothing);
      expect(confirmButton(), findsOneWidget);
      expect(methodButton(), findsOneWidget);
      expect(cancelButton(), findsOneWidget);
      final confirm = tester.getTopLeft(confirmButton());
      final cancel = tester.getTopLeft(cancelButton());
      final method = tester.getTopLeft(methodButton());
      expect(cancel.dy, greaterThan(confirm.dy));
      expect(method.dy, greaterThan(cancel.dy));
      expect(bellCount(1), findsOneWidget); // badge
    });

    testWidgets('exactly one cancel button; none on a cancelled one, which '
        'also has no picker and no payment buttons', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.awaiting_payment)]);
      expect(cancelButton(), findsOneWidget);
      await pump(tester, [make('order-0002', OrderStatus.cancelled)]);
      expect(find.text('Đã hủy'), findsOneWidget);
      expect(cancelButton(), findsNothing);
      expect(pickerButton(), findsNothing);
      expect(confirmButton(), findsNothing);
      expect(methodButton(), findsNothing);
      expect(find.text('Hết hạn thanh toán'), findsNothing);
    });

    testWidgets('fits at 360 px, text x2.0', (tester) async {
      await pump(
        tester,
        [make('order-0001', OrderStatus.awaiting_payment)],
        width: 360,
        textScale: 2.0,
      );
      await openWaitingTab(tester);
      expect(tester.takeException(), isNull);
      expect(confirmButton(), findsOneWidget);
      expect(cancelButton(), findsOneWidget);
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the item line: a price that fits keeps its own width on one '
      'line, and the name gets all the rest (not a fixed share)', (
    tester,
  ) async {
    // 1400 px: the test font draws every character as a square, so a price
    // only fits within a third of the line in a wide column here.
    await pump(tester, [
      Order(
        id: 'order-0009',
        customerName: 'An',
        items: [
          OrderItem(name: 'Xôi thịt kho trứng', quantity: 50, price: 25000),
        ],
        status: OrderStatus.preparing,
        placedAt: DateTime(2026, 11, 19),
      ),
    ], width: 1400);
    expect(tester.takeException(), isNull);
    final name = find.text('50× Xôi thịt kho trứng');
    final price = tester.getSize(find.text('1.250.000 VNĐ'));
    final oneLine = tester.getSize(find.text('Tiền mặt')).height;
    expect(price.height, lessThan(oneLine * 1.5));
    final row = tester.getSize(
      find.ancestor(of: name, matching: find.byType(Row)).first,
    );
    final nameBox = tester.getSize(
      find.ancestor(of: name, matching: find.byType(Expanded)).first,
    );
    expect(nameBox.width, closeTo(row.width - price.width - 8, 1));
  });

  group('a paid order', () {
    testWidgets('paid chip and "Đánh dấu đã phục vụ", sent at once; counts in '
        'the badge', (tester) async {
      onPost = (r) async =>
          json(make('order-0001', OrderStatus.finished).toJson());
      await pump(tester, [make('order-0001', OrderStatus.paid)]);
      expect(find.text('Đã thanh toán'), findsOneWidget);
      expect(bellCount(1), findsOneWidget);
      await tester.tap(mainButton());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect((jsonDecode(posts.single.body) as Map)['status'], 'finished');
    });
  });

  group('allowedTargets: one test per method, equal to the backend rule', () {
    test('static: paid and awaiting_payment both offered', () {
      expect(allowedTargets(make('a', OrderStatus.awaiting_payment)), [
        OrderStatus.preparing,
        OrderStatus.paid,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]);
      expect(allowedTargets(make('a', OrderStatus.paid)), [
        OrderStatus.awaiting_payment,
        OrderStatus.preparing,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]);
    });

    test('old transfer: paid, never awaiting_payment', () {
      expect(
        allowedTargets(
          make('a', OrderStatus.preparing, method: PaymentMethod.bank_transfer),
        ),
        [OrderStatus.paid, OrderStatus.finished, OrderStatus.cancelled],
      );
    });

    test('cash: awaiting_payment and paid both offered', () {
      expect(
        allowedTargets(
          make('a', OrderStatus.preparing, method: PaymentMethod.cash),
        ),
        [
          OrderStatus.awaiting_payment,
          OrderStatus.paid,
          OrderStatus.finished,
          OrderStatus.cancelled,
        ],
      );
    });

    test('cancelled: none', () {
      expect(allowedTargets(make('a', OrderStatus.cancelled)), isEmpty);
    });
  });

  group('chime', () {
    testWidgets('rings once on arrival as awaiting_payment, with "chờ chuyển '
        'khoản", and not again when paid', (tester) async {
      var rings = 0;
      await pump(tester, [], chime: () => rings++);
      OrderRepository.instance.setOrdersForTest([
        make('order-0001', OrderStatus.awaiting_payment),
      ]);
      await tester.pump();
      expect(rings, 1);
      expect(find.text('Đơn mới từ An — chờ chuyển khoản'), findsOneWidget);
      OrderRepository.instance.setOrdersForTest([
        make('order-0001', OrderStatus.paid),
      ]);
      await tester.pump();
      expect(rings, 1);
    });

    testWidgets('orders already on screen at open don\'t ring; one that was '
        'waiting rings once when it becomes paid (CLAUDE.md), never again', (
      tester,
    ) async {
      var rings = 0;
      await pump(tester, [
        make('order-0001', OrderStatus.awaiting_payment),
        make('order-0002', OrderStatus.paid),
      ], chime: () => rings++);
      await tester.pump();
      expect(rings, 0);
      OrderRepository.instance.setOrdersForTest([
        make('order-0001', OrderStatus.paid),
        make('order-0002', OrderStatus.paid),
      ]);
      await tester.pump();
      expect(rings, 1);
      OrderRepository.instance.setOrdersForTest([
        make('order-0001', OrderStatus.preparing),
        make('order-0002', OrderStatus.paid),
      ]);
      await tester.pump();
      expect(rings, 1);
    });

    testWidgets('a null deadline is still valid: no crash, no expiry, it '
        'stays in the badge', (tester) async {
      await pump(tester, [
        make('order-0001', OrderStatus.awaiting_payment),
        make('order-0002', OrderStatus.awaiting_payment),
      ]);
      expect(tester.takeException(), isNull);
      expect(bellCount(2), findsOneWidget);
      expect(find.text('Hết hạn thanh toán'), findsNothing);
    });
  });
}
