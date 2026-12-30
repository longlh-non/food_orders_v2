import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/pages/order_status_dialogs.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';
import 'package:food_orders/restaurant/state/staff_session_controller.dart';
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

const checkPaid = 'Vui lòng kiểm tra nếu đơn hàng đã được thanh toán';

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
    find.widgetWithText(OutlinedButton, 'Đã nhận chuyển khoản');
Finder switchButton() =>
    find.widgetWithText(OutlinedButton, 'Chuyển sang tiền mặt');
Finder cancelButton() => find.widgetWithText(TextButton, 'Hủy đơn');
Finder pickerButton() => find.widgetWithText(TextButton, 'Đổi trạng thái');
Finder mainButton() => find.widgetWithText(FilledButton, 'Đánh dấu đã phục vụ');
Finder yes() => find.widgetWithText(FilledButton, 'Xác nhận');
Finder no() => find.widgetWithText(TextButton, 'Quay lại');

void main() {
  late List<http.Request> posts;
  late Future<http.Response> Function(http.Request) onPost;

  setUp(() {
    useFakeStaffSession();
    posts = [];
    onPost = (r) async {
      final id = r.url.pathSegments[r.url.pathSegments.length - 2];
      final current = OrderRepository.instance.orders.firstWhere(
        (o) => o.id == id,
      );
      final action = r.url.pathSegments.last;
      return json(
        switch (action) {
          'confirm-payment' => current.copyWith(status: OrderStatus.paid),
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
    testWidgets('label, unpaid chip, total, the two payment buttons then '
        'cancel; no DH line, no expired state; counts in the badge', (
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
      expect(switchButton(), findsOneWidget);
      expect(cancelButton(), findsOneWidget);
      final confirm = tester.getTopLeft(confirmButton());
      final cash = tester.getTopLeft(switchButton());
      final cancel = tester.getTopLeft(cancelButton());
      // Reading order: confirm first, then cash. At 800 px the test font
      // (square glyphs) makes the two buttons too wide for one row, so they
      // may wrap onto two lines instead of sitting side by side.
      expect(
        confirm.dy < cash.dy || (confirm.dy == cash.dy && confirm.dx < cash.dx),
        isTrue,
      );
      expect(cancel.dy, greaterThan(cash.dy));
      expect(bellCount(1), findsOneWidget); // badge
    });

    testWidgets('"Đã nhận chuyển khoản" asks the check-payment question; No '
        'sends nothing; Yes confirms with the session and the card becomes '
        'paid', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.awaiting_payment)]);
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      expect(find.text(checkPaid), findsOneWidget);
      await tester.tap(no());
      await tester.pumpAndSettle();
      expect(posts, isEmpty);

      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      await tester.tap(yes());
      await tester.pumpAndSettle();
      expect(posts.single.url.path, '/api/orders/order-0001/confirm-payment');
      expect(posts.single.headers['X-Staff-Session'], fakeStaffToken);
      // The card is paid now: paid chip, main button, no payment buttons.
      expect(find.text('Đã thanh toán'), findsOneWidget);
      expect(mainButton(), findsOneWidget);
      expect(confirmButton(), findsNothing);
      expect(bellCount(1), findsOneWidget); // still in the badge
    });

    testWidgets('a 401 on confirm ends the session; no credential dialog', (
      tester,
    ) async {
      onPost = (_) async => http.Response('x', 401);
      await pump(tester, [make('order-0001', OrderStatus.awaiting_payment)]);
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      await tester.tap(yes());
      await tester.pumpAndSettle();
      expect(posts, hasLength(1));
      expect(StaffSessionController.instance.signedIn, isFalse);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('an order paid elsewhere while the dialog is open: Yes sends '
        'nothing', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.awaiting_payment)]);
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      OrderRepository.instance.setOrdersForTest([
        make('order-0001', OrderStatus.paid),
      ]);
      await tester.pump();
      await tester.tap(yes());
      await tester.pumpAndSettle();
      expect(posts, isEmpty);
      expect(find.text('Đơn này đã được xử lý'), findsOneWidget);
    });

    testWidgets('"Chuyển sang tiền mặt" switches with no dialog; the card '
        'moves on', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.awaiting_payment)]);
      await tester.tap(switchButton());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        posts.single.url.path,
        '/api/orders/order-0001/staff-switch-to-cash',
      );
      expect(find.text('Tiền mặt'), findsOneWidget);
      expect(confirmButton(), findsNothing);
      // Now an unpaid cash order: staff still confirm the money.
      expect(find.text('Chưa thanh toán'), findsOneWidget);
      expect(find.text('Đã nhận tiền mặt'), findsOneWidget);
    });

    testWidgets('the old transfer\'s confirm keeps working without a dialog', (
      tester,
    ) async {
      await pump(tester, [
        make(
          'order-0001',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer,
          due: now.add(const Duration(minutes: 3)),
        ),
      ]);
      expect(find.textContaining('DH'), findsOneWidget);
      onPost = (r) async => json(
        make(
          'order-0001',
          OrderStatus.preparing,
          method: PaymentMethod.bank_transfer,
        ).toJson(),
      );
      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(posts, hasLength(1));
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
      expect(switchButton(), findsNothing);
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
    testWidgets('paid chip and "Đánh dấu đã phục vụ" with the check-payment '
        'question; counts in the badge', (tester) async {
      onPost = (r) async =>
          json(make('order-0001', OrderStatus.finished).toJson());
      await pump(tester, [make('order-0001', OrderStatus.paid)]);
      expect(find.text('Đã thanh toán'), findsOneWidget);
      expect(bellCount(1), findsOneWidget);
      await tester.tap(mainButton());
      await tester.pumpAndSettle();
      expect(find.text(checkPaid), findsOneWidget);
      await tester.tap(yes());
      await tester.pumpAndSettle();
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

    test('cash: awaiting_payment, never paid', () {
      expect(
        allowedTargets(
          make('a', OrderStatus.preparing, method: PaymentMethod.cash),
        ),
        [
          OrderStatus.awaiting_payment,
          OrderStatus.finished,
          OrderStatus.cancelled,
        ],
      );
    });

    test('cancelled: none', () {
      expect(allowedTargets(make('a', OrderStatus.cancelled)), isEmpty);
    });

    test(
      'paid needs a confirmation, preparing and awaiting_payment don\'t',
      () {
        expect(needsConfirmation(OrderStatus.paid), isTrue);
        expect(needsConfirmation(OrderStatus.preparing), isFalse);
        expect(needsConfirmation(OrderStatus.awaiting_payment), isFalse);
      },
    );
  });

  group('the picker on a static card', () {
    Finder option(String label) => find.descendant(
      of: find.byType(SimpleDialog),
      matching: find.text(label),
    );

    testWidgets('picking preparing sends at once; picking paid asks first', (
      tester,
    ) async {
      final patches = <http.Request>[];
      onPost = (r) async => http.Response('x', 500);
      OrderRepository.instance.setApiForTest(
        OrderApiClient(
          client: MockClient((r) async {
            if (r.method == 'GET') return json([]);
            patches.add(r);
            final body = jsonDecode(r.body) as Map<String, dynamic>;
            return json(
              make(
                'order-0001',
                OrderStatus.values.byName(body['status'] as String),
              ).toJson(),
            );
          }),
        ),
      );
      await pump(tester, [make('order-0001', OrderStatus.awaiting_payment)]);
      await tester.tap(pickerButton());
      await tester.pumpAndSettle();
      expect(option('Đã thanh toán'), findsOneWidget);
      expect(option('Đang chuẩn bị'), findsOneWidget);
      expect(option('Chờ thanh toán'), findsNothing);
      await tester.tap(option('Đã thanh toán'));
      await tester.pumpAndSettle();
      expect(find.text(checkPaid), findsOneWidget);
      await tester.tap(no());
      await tester.pumpAndSettle();
      expect(patches, isEmpty);

      await tester.tap(pickerButton());
      await tester.pumpAndSettle();
      await tester.tap(option('Đang chuẩn bị'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect((jsonDecode(patches.single.body) as Map)['status'], 'preparing');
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
