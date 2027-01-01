import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/theme.dart';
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

// restaurant-confirm-payment-popup: the three buttons of an unpaid order card
// and the popup each one opens.

const cancelQuestion =
    'Bạn có thực sự muốn hủy đơn hàng này? Vui lòng kiểm tra lại với khách '
    'hàng.';
const conflict = 'Đơn này đã được xử lý';
const failed = 'Không thể cập nhật đơn hàng. Thử lại.';

final now = DateTime.utc(2026, 11, 19, 10);

final items = [
  OrderItem(
    name: 'Xôi thịt',
    quantity: 2,
    price: 25000,
    toppings: const [
      OrderTopping(id: 'cha', name: 'Thêm chả', price: 10000),
      OrderTopping(id: 'thit', name: 'Thêm thịt', price: 5000),
    ],
  ),
  OrderItem(name: 'Trà đá', quantity: 1, price: 4000),
];

Order make(
  PaymentMethod method, {
  OrderStatus status = OrderStatus.awaiting_payment,
  String customer = 'An',
}) => Order(
  id: 'order-0001',
  customerName: customer,
  items: items,
  status: status,
  placedAt: DateTime(2026, 11, 19),
  paymentMethod: method,
  paymentDueAt:
      method == PaymentMethod.bank_transfer &&
          status == OrderStatus.awaiting_payment
      ? now.add(const Duration(minutes: 3))
      : null,
);

http.Response json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Finder received() => find.widgetWithText(FilledButton, 'Đã nhận thanh toán');
Finder cancelThis() => find.widgetWithText(OutlinedButton, 'Hủy đơn này');
Finder switchMethod() =>
    find.widgetWithText(TextButton, 'Đổi phương thức thanh toán');
Finder toPreparing() =>
    find.widgetWithText(FilledButton, 'Chuyển sang Đang chuẩn bị');
Finder toPaid() =>
    find.widgetWithText(FilledButton, 'Chuyển sang Đã thanh toán');
Finder yes() => find.widgetWithText(FilledButton, 'Có');
Finder no() => find.widgetWithText(TextButton, 'Không');
Finder dismiss() => find.widgetWithText(TextButton, 'Hủy');

void main() {
  late List<http.Request> sent;
  late Future<http.Response> Function(http.Request) onSend;
  late List<Order> onServer;

  /// Answers like the backend: a status change or a payment method switch.
  Future<http.Response> server(http.Request r) async {
    final order = OrderRepository.instance.orders.single;
    if (r.method == 'PATCH') {
      final status = (jsonDecode(r.body) as Map)['status'] as String;
      return json(
        make(
          order.paymentMethod,
          status: OrderStatus.values.byName(status),
        ).toJson(),
      );
    }
    return json(
      make(switch (r.url.pathSegments.last) {
        'staff-switch-to-cash' => PaymentMethod.cash,
        'staff-switch-to-static-transfer' => PaymentMethod.bank_transfer_static,
        final other => throw StateError('unexpected call: $other'),
      }).toJson(),
    );
  }

  setUp(() {
    useFakeStaffSession();
    sent = [];
    onSend = server;
    onServer = [];
    OrderRepository.instance.setApiForTest(
      OrderApiClient(
        client: MockClient((r) async {
          if (r.method == 'GET') {
            return json([for (final o in onServer) o.toJson()]);
          }
          sent.add(r);
          return onSend(r);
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
    Order order, {
    double width = 1000,
    double textScale = 1.0,
    DateTime Function()? clock,
  }) async {
    OrderRepository.instance.setOrdersForTest([order]);
    tester.view.physicalSize = Size(width, 1600);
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
        home: OrdersPage(now: clock ?? () => now, chime: () {}),
      ),
    );
    if (width < kTwoColumnMinWidth) await openWaitingTab(tester);
  }

  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  String status(http.Request r) =>
      (jsonDecode(r.body) as Map)['status'] as String;

  const kinds = [
    PaymentMethod.cash,
    PaymentMethod.bank_transfer_static,
    PaymentMethod.bank_transfer,
  ];

  group('orderItemsSummary', () {
    final vi = lookupAppLocalizations(const Locale('vi'));

    test('an amount of a topping, also in orders stored earlier', () {
      Order order(int quantity) => Order.fromJson({
        ...make(PaymentMethod.cash).toJson(),
        'items': [
          {
            'id': 'xoi',
            'name': 'Xôi thịt',
            'quantity': quantity,
            'price': 25000,
            'toppings': [
              {'id': 'cha', 'name': 'Thêm chả', 'price': 10000},
              {'id': 'cha', 'name': 'Thêm chả', 'price': 10000},
              {'id': 'thit', 'name': 'Thêm thịt', 'price': 10000},
            ],
          },
        ],
      });
      expect(
        orderItemsSummary(vi, order(1)),
        '1× Xôi thịt (+ Thêm chả x2, + Thêm thịt)',
      );
      expect(
        orderItemsSummary(vi, order(3)),
        '3× Xôi thịt (+ Thêm chả x2 (mỗi phần), + Thêm thịt)',
      );
    });

    test('quantity, toppings, several lines; accents stay', () {
      expect(
        orderItemsSummary(vi, make(PaymentMethod.cash)),
        '2× Xôi thịt (+ Thêm chả, + Thêm thịt), 1× Trà đá',
      );
    });
  });

  group('the card', () {
    for (final method in kinds) {
      testWidgets('${method.name}: exactly the three buttons, in order; '
          'tapping the card itself does nothing', (tester) async {
        await pump(tester, make(method));
        expect(bellCount(1), findsOneWidget);
        expect(find.text('Chưa thanh toán'), findsOneWidget);
        final inCard = find.byType(Card);
        expect(
          find.descendant(
            of: inCard,
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
          findsNWidgets(3),
        );
        for (final gone in [
          'Đã nhận chuyển khoản',
          'Đã nhận tiền mặt',
          'Đổi trạng thái',
          'Hủy đơn',
          'Chuyển sang tiền mặt',
        ]) {
          expect(find.text(gone), findsNothing, reason: gone);
        }
        final a = tester.getRect(received());
        final b = tester.getRect(cancelThis());
        final c = tester.getRect(switchMethod());
        expect(b.top - a.bottom, greaterThanOrEqualTo(12));
        expect(c.top, greaterThan(b.bottom));

        await tap(tester, find.text('1× Trà đá'));
        expect(find.byType(AlertDialog), findsNothing);
        expect(sent, isEmpty);
      });
    }

    for (final method in kinds) {
      for (final (width, scale) in [
        (1000.0, 1.0),
        (360.0, 1.0),
        (360.0, 2.0),
      ]) {
        testWidgets(
          '${method.name}: sizes at ${width.toInt()} px, text x$scale',
          (tester) async {
            await pump(tester, make(method), width: width, textScale: scale);
            expect(tester.takeException(), isNull);
            final cardWidth = tester.getSize(find.byType(Divider).last).width;
            for (final button in [received(), cancelThis()]) {
              final size = tester.getSize(button);
              expect(size.height, greaterThanOrEqualTo(56));
              expect(size.width, cardWidth);
            }
            expect(
              tester.getSize(switchMethod()).height,
              greaterThanOrEqualTo(48),
            );
          },
        );
      }
    }

    testWidgets('the buttons are as high in a browser on a computer', (
      tester,
    ) async {
      await pump(tester, make(PaymentMethod.cash));
      expect(tester.getSize(received()).height, greaterThanOrEqualTo(56));
      expect(tester.getSize(cancelThis()).height, greaterThanOrEqualTo(56));
      expect(tester.getSize(switchMethod()).height, greaterThanOrEqualTo(48));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('all three are off while a request runs', (tester) async {
      final hold = Completer<http.Response>();
      onSend = (_) => hold.future;
      await pump(tester, make(PaymentMethod.cash));
      await tap(tester, received());
      await tap(tester, toPreparing());
      for (final button in [received(), cancelThis(), switchMethod()]) {
        expect(tester.widget<ButtonStyleButton>(button).enabled, isFalse);
      }
      hold.complete(http.Response('x', 500));
      await tester.pumpAndSettle();
      expect(tester.widget<ButtonStyleButton>(received()).enabled, isTrue);
    });
  });

  group('the payment-received popup', () {
    testWidgets('names the items, the total and the customer', (tester) async {
      await pump(tester, make(PaymentMethod.cash, customer: '  Nguyễn An '));
      await tap(tester, received());
      expect(
        find.text(
          'Bạn đã nhận được thanh toán cho đơn hàng gồm 2× Xôi thịt '
          '(+ Thêm chả, + Thêm thịt), 1× Trà đá với số tiền 84.000 VNĐ của '
          'khách Nguyễn An chưa? Hãy chọn trạng thái mới cho đơn hàng.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an empty name says so', (tester) async {
      await pump(tester, make(PaymentMethod.cash, customer: '  '));
      await tap(tester, received());
      expect(
        find.textContaining('của khách không rõ tên chưa?'),
        findsOneWidget,
      );
    });

    testWidgets('a 200-character name is whole and fits at 360 px, x2.0', (
      tester,
    ) async {
      final name = 'Nguyễn ' * 28 + 'Anhh';
      expect(name.length, 200);
      await pump(
        tester,
        make(PaymentMethod.bank_transfer_static, customer: name),
        width: 360,
        textScale: 2.0,
      );
      await tap(tester, received());
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(name),
        ),
        findsOneWidget,
      );
      await tap(tester, toPaid());
      expect(status(sent.single), 'paid');
    });

    // getRect includes the invisible touch area around a button, so without
    // the gap these distances are 0.
    for (final scale in [1.0, 2.0]) {
      for (final method in [
        PaymentMethod.bank_transfer_static,
        PaymentMethod.cash,
      ]) {
        testWidgets('${method.name}, 360 px, x$scale: 12 px between the '
            'stacked buttons', (tester) async {
          await pump(tester, make(method), width: 360, textScale: scale);
          await tap(tester, received());
          expect(tester.takeException(), isNull);
          final stacked = [
            toPreparing(),
            if (method != PaymentMethod.cash) toPaid(),
            dismiss(),
          ].map(tester.getRect).toList();
          for (var i = 1; i < stacked.length; i++) {
            expect(stacked[i].top - stacked[i - 1].bottom, closeTo(12, 0.01));
          }
          if (method == PaymentMethod.cash) expect(toPaid(), findsNothing);
        });
      }
    }

    testWidgets('on a wide screen the buttons stay in one row', (tester) async {
      await pump(tester, make(PaymentMethod.bank_transfer_static), width: 1400);
      await tap(tester, received());
      final row = [
        toPreparing(),
        toPaid(),
        dismiss(),
      ].map(tester.getRect).toList();
      for (var i = 1; i < row.length; i++) {
        expect(row[i].center.dy, closeTo(row[0].center.dy, 0.01));
        expect(row[i].left, greaterThanOrEqualTo(row[i - 1].right));
      }
    });

    for (final method in kinds) {
      final transfer = method != PaymentMethod.cash;
      testWidgets(
        '${method.name}: ${transfer ? 'preparing, paid' : 'preparing '
                  'only'}, then "Hủy"',
        (tester) async {
          await pump(tester, make(method));
          await tap(tester, received());
          expect(
            [
              for (final button in tester.widgetList<ButtonStyleButton>(
                find.descendant(
                  of: find.byType(AlertDialog),
                  matching: find.bySubtype<ButtonStyleButton>(),
                ),
              ))
                (button.child! as Text).data,
            ],
            [
              'Chuyển sang Đang chuẩn bị',
              if (transfer) 'Chuyển sang Đã thanh toán',
              'Hủy',
            ],
          );
        },
      );

      for (final (button, target) in [
        (toPreparing, 'preparing'),
        if (transfer) (toPaid, 'paid'),
      ]) {
        testWidgets('${method.name} -> $target: one PATCH with the session; '
            'the card leaves the waiting list', (tester) async {
          await pump(tester, make(method));
          await tap(tester, received());
          await tester.tap(button());
          await tester.tap(button(), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(sent, hasLength(1));
          expect(sent.single.method, 'PATCH');
          expect(sent.single.url.path, '/api/orders/order-0001');
          expect(status(sent.single), target);
          expect(sent.single.headers['X-Staff-Session'], fakeStaffToken);
          expect(find.byType(AlertDialog), findsNothing);
          expect(received(), findsNothing);
          expect(find.byType(WaitingCountCircle), findsNothing);
          expect(find.text('Đánh dấu đã phục vụ'), findsOneWidget);
        });
      }
    }
  });

  group('the cancel question', () {
    testWidgets("the owner's text with Có / Không and only the final note; Có "
        'sends one PATCH cancelled', (tester) async {
      await pump(tester, make(PaymentMethod.bank_transfer_static));
      await tap(tester, cancelThis());
      expect(find.text(cancelQuestion), findsOneWidget);
      expect(find.text('Đơn đã hủy không thể đổi lại.'), findsOneWidget);
      expect(find.textContaining('hoàn tiền'), findsNothing);
      expect(no(), findsOneWidget);
      await tester.tap(yes());
      await tester.tap(yes(), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(status(sent.single), 'cancelled');
    });
  });

  group('the payment method switch', () {
    for (final (method, question, path, after) in [
      (
        PaymentMethod.cash,
        'từ Tiền mặt sang Chuyển khoản',
        'staff-switch-to-static-transfer',
        'Chuyển khoản',
      ),
      (
        PaymentMethod.bank_transfer_static,
        'từ Chuyển khoản sang Tiền mặt',
        'staff-switch-to-cash',
        'Tiền mặt',
      ),
      (
        PaymentMethod.bank_transfer,
        'từ Chuyển khoản sang Tiền mặt',
        'staff-switch-to-cash',
        'Tiền mặt',
      ),
    ]) {
      testWidgets('${method.name}: Có calls $path once; the card stays '
          'waiting', (tester) async {
        await pump(tester, make(method));
        await tap(tester, switchMethod());
        expect(
          find.text('Bạn có muốn đổi phương thức thanh toán $question không?'),
          findsOneWidget,
        );
        await tester.tap(yes());
        await tester.tap(yes(), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(sent, hasLength(1));
        expect(sent.single.method, 'POST');
        expect(sent.single.url.path, '/api/orders/order-0001/$path');
        expect(sent.single.headers['X-Staff-Session'], fakeStaffToken);
        expect(find.widgetWithText(Chip, after), findsOneWidget);
        expect(received(), findsOneWidget);
        expect(waitingCount('1'), findsOneWidget);
      });
    }

    testWidgets('503 to transfer: says the QR picture is not set up; nothing '
        'changes and the buttons work again', (tester) async {
      onSend = (_) async => http.Response('server words', 503);
      await pump(tester, make(PaymentMethod.cash));
      await tap(tester, switchMethod());
      await tap(tester, yes());
      expect(
        find.text('Chưa cài đặt mã QR chuyển khoản trên máy chủ'),
        findsOneWidget,
      );
      expect(find.textContaining('server words'), findsNothing);
      expect(find.widgetWithText(Chip, 'Tiền mặt'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(switchMethod()).enabled, isTrue);
    });

    testWidgets('503 to cash is a plain failure', (tester) async {
      onSend = (_) async => http.Response('x', 503);
      await pump(tester, make(PaymentMethod.bank_transfer_static));
      await tap(tester, switchMethod());
      await tap(tester, yes());
      expect(find.text(failed), findsOneWidget);
    });
  });

  // The rules every button shares.
  final flows =
      <(String, Finder Function(), Finder Function(), Finder Function())>[
        ('payment received', received, toPreparing, dismiss),
        ('cancel', cancelThis, yes, no),
        ('method switch', switchMethod, yes, no),
      ];
  for (final (name, open, confirm, close) in flows) {
    group('$name:', () {
      testWidgets('its close button, a tap outside and back send nothing', (
        tester,
      ) async {
        await pump(tester, make(PaymentMethod.bank_transfer_static));
        for (final leave in <Future<void> Function()>[
          () => tester.tap(close()),
          () => tester.tapAt(const Offset(5, 5)),
          () => tester.binding.handlePopRoute(),
        ]) {
          await tap(tester, open());
          expect(find.byType(AlertDialog), findsOneWidget);
          await leave();
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        }
        expect(sent, isEmpty);
        expect(tester.widget<ButtonStyleButton>(open()).enabled, isTrue);
      });

      testWidgets('a double tap opens one dialog', (tester) async {
        await pump(tester, make(PaymentMethod.cash));
        await tester.tap(open());
        await tester.tap(open(), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      });

      for (final (what, changed) in [
        ('was paid', make(PaymentMethod.cash, status: OrderStatus.preparing)),
        ('has another method', make(PaymentMethod.bank_transfer_static)),
      ]) {
        testWidgets('the order $what meanwhile: nothing sent', (tester) async {
          await pump(tester, make(PaymentMethod.cash));
          await tap(tester, open());
          OrderRepository.instance.setOrdersForTest([changed]);
          await tester.pump();
          await tap(tester, confirm());
          expect(sent, isEmpty);
          expect(find.text(conflict), findsOneWidget);
        });
      }

      testWidgets('the payment window ran out meanwhile: nothing sent', (
        tester,
      ) async {
        var clock = now;
        await pump(
          tester,
          make(PaymentMethod.bank_transfer),
          clock: () => clock,
        );
        await tap(tester, open());
        clock = now.add(const Duration(minutes: 4));
        await tap(tester, confirm());
        expect(sent, isEmpty);
        expect(find.text(conflict), findsOneWidget);
      });

      testWidgets('401 ends the session, sent once', (tester) async {
        onSend = (_) async => http.Response('x', 401);
        await pump(tester, make(PaymentMethod.cash));
        await tap(tester, open());
        await tap(tester, confirm());
        expect(sent, hasLength(1));
        expect(StaffSessionController.instance.signedIn, isFalse);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('409 re-reads the order and says why', (tester) async {
        onSend = (_) async => http.Response('x', 409);
        onServer = [make(PaymentMethod.cash, status: OrderStatus.cancelled)];
        await pump(tester, make(PaymentMethod.cash));
        await tap(tester, open());
        await tap(tester, confirm());
        expect(sent, hasLength(1));
        expect(
          find.text(
            name == 'method switch'
                ? conflict
                : 'Đơn đã bị hủy nên không thể thay đổi.',
          ),
          findsOneWidget,
        );
        expect(received(), findsNothing);
      });

      testWidgets('500 says it failed; the order stays unpaid', (tester) async {
        onSend = (_) async => http.Response('x', 500);
        await pump(tester, make(PaymentMethod.cash));
        await tap(tester, open());
        await tap(tester, confirm());
        expect(find.text(failed), findsOneWidget);
        expect(received(), findsOneWidget);
      });
    });
  }
}
