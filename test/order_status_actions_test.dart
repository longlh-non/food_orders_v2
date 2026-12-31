import 'dart:async';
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

// status-finished-restaurant: the main button, the cancel button, the
// "Đổi trạng thái" picker and their confirmations.

const checkPaid = 'Vui lòng kiểm tra nếu đơn hàng đã được thanh toán';
const reportNote = 'Thao tác này sẽ thay đổi báo cáo tháng.';
const cancelQuestion =
    'Bạn có thực sự muốn hủy đơn hàng này? Vui lòng kiểm tra lại với khách '
    'hàng.';
const paidNote =
    'Khách có thể đã thanh toán. Nếu có hoàn tiền, hãy xử lý thủ công ngoài '
    'ứng dụng.';
const finalNote = 'Đơn đã hủy không thể đổi lại.';
const updateFailed = 'Không thể cập nhật đơn hàng. Thử lại.';
const notAllowed = 'Không thể đổi trạng thái đơn này.';

final now = DateTime.utc(2026, 11, 19, 10);
final soon = now.add(const Duration(minutes: 10));
final longAgo = now.subtract(const Duration(days: 1));

Order make(
  String id,
  OrderStatus status, {
  PaymentMethod method = PaymentMethod.cash,
  DateTime? due,
}) => Order(
  id: id,
  customerName: 'An',
  items: [OrderItem(name: 'Trà đá', quantity: 1, price: 4000)],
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

Finder mainButton() => find.widgetWithText(FilledButton, 'Đánh dấu đã phục vụ');
Finder cancelButton() => find.widgetWithText(TextButton, 'Hủy đơn');
// On an unpaid card.
Finder cancelThisButton() => find.widgetWithText(OutlinedButton, 'Hủy đơn này');
Finder pickerButton() => find.widgetWithText(TextButton, 'Đổi trạng thái');
Finder yes() => find.widgetWithText(FilledButton, 'Xác nhận');
Finder no() => find.widgetWithText(TextButton, 'Hủy');
Finder cancelYes() => find.widgetWithText(FilledButton, 'Có');
Finder cancelNo() => find.widgetWithText(TextButton, 'Không');

void main() {
  late List<http.Request> patches;
  late Future<http.Response> Function(http.Request) onPatch;
  late Future<http.Response> Function(http.Request) onGet;

  setUp(() {
    useFakeStaffSession();
    patches = [];
    onGet = (_) async => json([]);
    onPatch = (r) async {
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      final id = r.url.pathSegments.last;
      final current = OrderRepository.instance.orders.firstWhere(
        (o) => o.id == id,
      );
      return json(
        current
            .copyWith(status: OrderStatus.values.byName(body['status']))
            .toJson(),
      );
    };
    OrderRepository.instance.setApiForTest(
      OrderApiClient(
        client: MockClient((r) {
          if (r.method == 'GET') return onGet(r);
          patches.add(r);
          return onPatch(r);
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
    double height = 1200,
    double textScale = 1.0,
    void Function()? chime,
    DateTime Function()? clock,
  }) async {
    OrderRepository.instance.setOrdersForTest(orders);
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      l10nApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: OrdersPage(now: clock ?? () => now, chime: chime ?? () {}),
      ),
    );
  }

  String sentStatus(http.Request r) =>
      (jsonDecode(r.body) as Map<String, dynamic>)['status'] as String;

  group('allowedTargets', () {
    test('cash: every other status, paid included', () {
      expect(allowedTargets(make('a', OrderStatus.preparing)), [
        OrderStatus.awaiting_payment,
        OrderStatus.paid,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]);
      expect(allowedTargets(make('a', OrderStatus.finished)), [
        OrderStatus.awaiting_payment,
        OrderStatus.preparing,
        OrderStatus.paid,
        OrderStatus.cancelled,
      ]);
      expect(allowedTargets(make('a', OrderStatus.paid)), [
        OrderStatus.awaiting_payment,
        OrderStatus.preparing,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]);
    });

    test('a cash order in awaiting_payment', () {
      expect(allowedTargets(make('a', OrderStatus.awaiting_payment)), [
        OrderStatus.preparing,
        OrderStatus.paid,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]);
    });

    test('old transfer: paid, never awaiting_payment', () {
      final live = make(
        'a',
        OrderStatus.awaiting_payment,
        method: PaymentMethod.bank_transfer,
        due: soon,
      );
      expect(allowedTargets(live), [
        OrderStatus.preparing,
        OrderStatus.paid,
        OrderStatus.finished,
        OrderStatus.cancelled,
      ]);
      expect(
        allowedTargets(
          make('a', OrderStatus.preparing, method: PaymentMethod.bank_transfer),
        ),
        [OrderStatus.paid, OrderStatus.finished, OrderStatus.cancelled],
      );
    });

    test('cancelled (also by the expiry) and an expired card: none', () {
      expect(allowedTargets(make('a', OrderStatus.cancelled)), isEmpty);
      final expired = make(
        'a',
        OrderStatus.cancelled,
        method: PaymentMethod.bank_transfer,
        due: longAgo,
      );
      expect(allowedTargets(expired), isEmpty);
      final lapsed = make(
        'a',
        OrderStatus.awaiting_payment,
        method: PaymentMethod.bank_transfer,
        due: longAgo,
      );
      expect(allowedTargets(lapsed, expired: true), isEmpty);
    });
  });

  group('the main button', () {
    for (final method in [PaymentMethod.cash, PaymentMethod.bank_transfer]) {
      testWidgets('${method.name}: sends finished at once, with the session '
          'and no dialog', (tester) async {
        await pump(tester, [
          make('order-0001', OrderStatus.preparing, method: method),
        ]);
        await tester.tap(mainButton());
        await tester.pump();
        expect(find.byType(AlertDialog), findsNothing);
        await tester.pumpAndSettle();
        expect(patches, hasLength(1));
        expect(patches.single.method, 'PATCH');
        expect(sentStatus(patches.single), 'finished');
        expect(patches.single.headers['X-Staff-Session'], fakeStaffToken);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(mainButton(), findsNothing);
      });
    }

    testWidgets('401 ends the session and sends nothing further', (
      tester,
    ) async {
      onPatch = (_) async => http.Response('x', 401);
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await tester.tap(mainButton());
      await tester.pumpAndSettle();
      expect(patches, hasLength(1));
      expect(StaffSessionController.instance.signedIn, isFalse);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('the cancel button', () {
    testWidgets('small on preparing and paid cards, big on unpaid ones; none '
        'on cancelled, expired or finished cards', (tester) async {
      for (final (order, button) in [
        (make('order-0001', OrderStatus.preparing), cancelButton()),
        (make('order-0007', OrderStatus.paid), cancelButton()),
        (
          make(
            'order-0002',
            OrderStatus.awaiting_payment,
            method: PaymentMethod.bank_transfer,
            due: soon,
          ),
          cancelThisButton(),
        ),
        (make('order-0003', OrderStatus.awaiting_payment), cancelThisButton()),
        (make('order-0004', OrderStatus.cancelled), null),
        (
          make(
            'order-0005',
            OrderStatus.cancelled,
            method: PaymentMethod.bank_transfer,
            due: longAgo,
          ),
          null,
        ),
        (make('order-0006', OrderStatus.finished), null),
      ]) {
        await pump(tester, [order]);
        expect(
          find.textContaining('Hủy đơn'),
          button == null ? findsNothing : findsOneWidget,
          reason: order.id,
        );
        if (button != null) expect(button, findsOneWidget, reason: order.id);
      }
    });

    testWidgets('No sends nothing; Yes sends cancelled once, even tapped '
        'twice', (tester) async {
      final hold = Completer<http.Response>();
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      expect(find.text(cancelQuestion), findsOneWidget);
      await tester.tap(cancelNo());
      await tester.pumpAndSettle();
      expect(patches, isEmpty);

      onPatch = (_) => hold.future;
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      await tester.tap(cancelYes());
      // Let the dialog finish closing; the request is still held.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // While it runs, the card's buttons are off: no second dialog, no
      // second request.
      await tester.tap(cancelButton(), warnIfMissed: false);
      await tester.tap(mainButton(), warnIfMissed: false);
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(patches, hasLength(1));
      expect(sentStatus(patches.single), 'cancelled');
      hold.complete(json(make('order-0001', OrderStatus.cancelled).toJson()));
      await tester.pumpAndSettle();
      expect(patches, hasLength(1));
      expect(cancelButton(), findsNothing);
      expect(pickerButton(), findsNothing);
    });

    testWidgets('the order changes while the dialog is open: Yes sends '
        'nothing and says it was already handled', (tester) async {
      await pump(tester, [
        make(
          'order-0001',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer,
          due: soon,
        ),
      ]);
      await tester.tap(cancelThisButton());
      await tester.pumpAndSettle();
      expect(find.text(paidNote), findsNothing);
      // Another tablet confirms the payment meanwhile.
      OrderRepository.instance.setOrdersForTest([
        make(
          'order-0001',
          OrderStatus.preparing,
          method: PaymentMethod.bank_transfer,
        ),
      ]);
      await tester.pump();
      await tester.tap(cancelYes());
      await tester.pumpAndSettle();
      expect(patches, isEmpty);
      expect(find.text('Đơn này đã được xử lý'), findsOneWidget);
    });

    testWidgets('the payment window runs out while the dialog is open: Yes '
        'sends nothing', (tester) async {
      var clock = now;
      await pump(tester, [
        make(
          'order-0001',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer,
          due: now.add(const Duration(seconds: 30)),
        ),
      ], clock: () => clock);
      await tester.tap(cancelThisButton());
      await tester.pumpAndSettle();
      // The deadline passes; the server's sweep hasn't reached it yet.
      clock = now.add(const Duration(minutes: 1));
      await tester.tap(cancelYes());
      await tester.pumpAndSettle();
      expect(patches, isEmpty);
      expect(find.text('Đơn này đã được xử lý'), findsOneWidget);
    });

    testWidgets('the card is busy while its dialog is open: a second tap '
        'opens no second dialog', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await tester.tap(cancelButton());
      await tester.tap(cancelButton(), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a failure shows the existing failure text', (tester) async {
      onPatch = (_) async => http.Response('x', 500);
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      await tester.tap(cancelYes());
      await tester.pumpAndSettle();
      expect(find.text(updateFailed), findsOneWidget);
    });

    testWidgets('the paid note shows for a preparing transfer order and any '
        'paid one, not for cash being prepared; the final line always', (
      tester,
    ) async {
      await pump(tester, [make('order-0004', OrderStatus.paid)]);
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      expect(find.text(paidNote), findsOneWidget);
      expect(find.text(finalNote), findsOneWidget);
      await tester.tap(cancelNo());
      await tester.pumpAndSettle();

      await pump(tester, [
        make(
          'order-0001',
          OrderStatus.preparing,
          method: PaymentMethod.bank_transfer,
        ),
      ]);
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      expect(find.text(paidNote), findsOneWidget);
      expect(find.text(finalNote), findsOneWidget);
      await tester.tap(cancelNo());
      await tester.pumpAndSettle();

      await pump(tester, [make('order-0002', OrderStatus.preparing)]);
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      expect(find.text(paidNote), findsNothing);
      expect(find.text(finalNote), findsOneWidget);
      await tester.tap(cancelNo());
      await tester.pumpAndSettle();

      // An unpaid transfer: nothing was paid yet, so no paid note.
      await pump(tester, [
        make(
          'order-0003',
          OrderStatus.awaiting_payment,
          method: PaymentMethod.bank_transfer,
          due: soon,
        ),
      ]);
      await tester.tap(cancelThisButton());
      await tester.pumpAndSettle();
      expect(find.text(paidNote), findsNothing);
      expect(find.text(finalNote), findsOneWidget);
    });
  });

  group('the picker', () {
    Future<void> openPicker(WidgetTester tester) async {
      await tester.tap(pickerButton());
      await tester.pumpAndSettle();
    }

    Finder option(String label) => find.descendant(
      of: find.byType(SimpleDialog),
      matching: find.text(label),
    );

    testWidgets('no picker on a cancelled, an expired or an unpaid card', (
      tester,
    ) async {
      await pump(tester, [make('order-0001', OrderStatus.cancelled)]);
      expect(pickerButton(), findsNothing);
      await pump(tester, [
        make(
          'order-0002',
          OrderStatus.cancelled,
          method: PaymentMethod.bank_transfer,
          due: longAgo,
        ),
      ]);
      expect(pickerButton(), findsNothing);
      await pump(tester, [make('order-0003', OrderStatus.awaiting_payment)]);
      expect(pickerButton(), findsNothing);
    });

    testWidgets('lists exactly the allowed targets, localized', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await openPicker(tester);
      expect(option('Chờ thanh toán'), findsOneWidget);
      expect(option('Đã thanh toán'), findsOneWidget);
      expect(option('Đã phục vụ'), findsOneWidget);
      expect(option('Đã hủy'), findsOneWidget);
      expect(option('Đang chuẩn bị'), findsNothing);
      // The rows: four statuses plus the close row.
      expect(find.byType(SimpleDialogOption), findsNWidgets(5));
    });

    for (final (from, fromText, pick, sent) in [
      (OrderStatus.finished, 'Đã phục vụ', 'Đang chuẩn bị', 'preparing'),
      (
        OrderStatus.preparing,
        'Đang chuẩn bị',
        'Chờ thanh toán',
        'awaiting_payment',
      ),
      (OrderStatus.preparing, 'Đang chuẩn bị', 'Đã thanh toán', 'paid'),
      (OrderStatus.paid, 'Đã thanh toán', 'Đã phục vụ', 'finished'),
    ]) {
      testWidgets('cash ${from.name} -> $sent asks "từ ... sang ..."; Hủy '
          'sends nothing, Xác nhận sends once', (tester) async {
        final question =
            'Bạn có chắc muốn đổi trạng thái của đơn hàng từ $fromText sang '
            '$pick không?';
        await pump(tester, [make('order-0001', from)]);
        await openPicker(tester);
        await tester.tap(option(pick));
        await tester.pumpAndSettle();
        expect(find.text(question), findsOneWidget);
        await tester.tap(no());
        await tester.pumpAndSettle();
        expect(patches, isEmpty);

        await openPicker(tester);
        await tester.tap(option(pick));
        await tester.pumpAndSettle();
        await tester.tap(yes());
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(patches, hasLength(1));
        expect(sentStatus(patches.single), sent);
      });
    }

    for (final (method, targets) in [
      (
        PaymentMethod.bank_transfer_static,
        ['Chờ thanh toán', 'Đã thanh toán', 'Đã phục vụ', 'Đã hủy'],
      ),
      (PaymentMethod.bank_transfer, ['Đã thanh toán', 'Đã phục vụ', 'Đã hủy']),
    ]) {
      testWidgets('${method.name}, preparing: lists its targets; paid asks '
          'first and sends once', (tester) async {
        await pump(tester, [
          make('order-0001', OrderStatus.preparing, method: method),
        ]);
        await openPicker(tester);
        for (final target in targets) {
          expect(option(target), findsOneWidget, reason: target);
        }
        expect(
          find.byType(SimpleDialogOption),
          findsNWidgets(targets.length + 1), // plus the close row
        );
        await tester.tap(option('Đã thanh toán'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('từ Đang chuẩn bị sang Đã thanh toán'),
          findsOneWidget,
        );
        expect(patches, isEmpty);
        await tester.tap(no());
        await tester.pumpAndSettle();
        expect(patches, isEmpty);

        await openPicker(tester);
        await tester.tap(option('Đã thanh toán'));
        await tester.pumpAndSettle();
        await tester.tap(yes());
        await tester.pumpAndSettle();
        expect(sentStatus(patches.single), 'paid');
      });
    }

    testWidgets('the order changes while the list is open: the pick asks '
        'nothing, sends nothing and says it was already handled', (
      tester,
    ) async {
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await openPicker(tester);
      OrderRepository.instance.setOrdersForTest([
        make('order-0001', OrderStatus.finished),
      ]);
      await tester.pump();
      await tester.tap(option('Đã thanh toán'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(patches, isEmpty);
      expect(find.text('Đơn này đã được xử lý'), findsOneWidget);
    });

    testWidgets('cancelled asks the cancel question, also on a finished card', (
      tester,
    ) async {
      await pump(tester, [make('order-0001', OrderStatus.finished)]);
      await openPicker(tester);
      await tester.tap(option('Đã hủy'));
      await tester.pumpAndSettle();
      expect(find.text(cancelQuestion), findsOneWidget);
      expect(find.textContaining('Bạn có chắc'), findsNothing);
      await tester.tap(cancelNo());
      await tester.pumpAndSettle();
      expect(patches, isEmpty);

      await openPicker(tester);
      await tester.tap(option('Đã hủy'));
      await tester.pumpAndSettle();
      await tester.tap(cancelYes());
      await tester.pumpAndSettle();
      expect(sentStatus(patches.single), 'cancelled');
    });

    testWidgets('closing the picker sends nothing', (tester) async {
      await pump(tester, [make('order-0001', OrderStatus.preparing)]);
      await openPicker(tester);
      await tester.tap(option('Quay lại'));
      await tester.pumpAndSettle();
      expect(find.byType(SimpleDialog), findsNothing);
      expect(patches, isEmpty);
    });

    testWidgets('a 409 shows the not-allowed text', (tester) async {
      onPatch = (_) async => http.Response('x', 409);
      onGet = (_) async =>
          json([make('order-0001', OrderStatus.finished).toJson()]);
      await pump(tester, [make('order-0001', OrderStatus.finished)]);
      await openPicker(tester);
      await tester.tap(option('Đang chuẩn bị'));
      await tester.pumpAndSettle();
      await tester.tap(yes());
      await tester.pumpAndSettle();
      expect(find.text(notAllowed), findsOneWidget);
    });

    testWidgets('a 409 on an order that turned out cancelled says so', (
      tester,
    ) async {
      onPatch = (_) async => http.Response('x', 409);
      onGet = (_) async =>
          json([make('order-0001', OrderStatus.cancelled).toJson()]);
      await pump(tester, [make('order-0001', OrderStatus.finished)]);
      await openPicker(tester);
      await tester.tap(option('Đang chuẩn bị'));
      await tester.pumpAndSettle();
      await tester.tap(yes());
      await tester.pumpAndSettle();
      expect(
        find.text('Đơn đã bị hủy nên không thể thay đổi.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('a cash order first seen in awaiting_payment rings once and '
      'does not say "chờ chuyển khoản"', (tester) async {
    var rings = 0;
    await pump(tester, [], chime: () => rings++);
    OrderRepository.instance.setOrdersForTest([
      make('order-0009', OrderStatus.awaiting_payment),
    ]);
    await tester.pump();
    expect(rings, 1);
    expect(find.text('Đơn mới từ An'), findsOneWidget);
    expect(find.textContaining('chờ chuyển khoản'), findsNothing);
  });

  testWidgets('a stream update making an order finished drops it from the '
      'badge', (tester) async {
    await pump(tester, [
      make('order-0001', OrderStatus.preparing),
      make('order-0002', OrderStatus.preparing),
    ]);
    expect(bellCount(2), findsOneWidget);
    OrderRepository.instance.setOrdersForTest([
      make('order-0001', OrderStatus.finished),
      make('order-0002', OrderStatus.preparing),
    ]);
    await tester.pump();
    expect(bellCount(1), findsOneWidget);
  });

  group('fits at 360 px, text x2.0', () {
    testWidgets('a preparing transfer card: main button, picker and cancel, '
        'and each dialog', (tester) async {
      await pump(
        tester,
        [
          make(
            'order-0001',
            OrderStatus.preparing,
            method: PaymentMethod.bank_transfer,
          ),
        ],
        width: 360,
        height: 1400,
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(pickerButton());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Đã phục vụ'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Bạn có chắc'), findsOneWidget);
      await tester.tap(no());
      await tester.pumpAndSettle();
      await tester.tap(cancelButton());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(paidNote), findsOneWidget);
    });
  });
}
