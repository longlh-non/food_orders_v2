import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/checkout_confirm_page.dart';
import 'package:food_orders/customer/pages/payment_method_picker.dart';
import 'package:food_orders/customer/pages/payment_qr_page.dart';
import 'package:food_orders/customer/pages/static_qr_payment_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/customer/widgets/unpaid_order_notice.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/models/menu_item.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/l10n_app.dart';

const dish = MenuItem(
  id: 'xoi-thit',
  name: 'Xôi thịt',
  description: '',
  price: 25000,
);

const cash = PaymentMethod.cash;
const transfer = PaymentMethod.bank_transfer_static;
const oldTransfer = PaymentMethod.bank_transfer;

Order earlier(
  String id, {
  PaymentMethod method = transfer,
  OrderStatus status = OrderStatus.awaiting_payment,
}) => Order(
  id: id,
  customerName: 'An',
  items: [
    OrderItem(
      menuItemId: 'xoi-thit',
      name: 'Xôi thịt',
      quantity: 2,
      price: 25000,
    ),
  ],
  status: status,
  paymentMethod: method,
  paymentDueAt: method == oldTransfer
      ? DateTime.now().add(const Duration(minutes: 5))
      : null,
  placedAt: DateTime.now().subtract(const Duration(hours: 1)),
);

http.Response json(Object? body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// The server: what it says about the earlier orders, and what was posted.
class Server {
  /// What `GET /my-orders` answers; null: it fails.
  List<Order>? orders = [];

  /// When set, `GET /my-orders` waits for this.
  Completer<void>? hold;
  int checks = 0;

  /// When set, the live stream is refused with this status.
  int? refuseStream;
  StreamController<List<int>>? _events;

  /// Sends [order] on the live stream, like the server after a staff action.
  void push(Order order) =>
      _events!.add(utf8.encode('data: ${jsonEncode(_orderJson(order))}\n\n'));

  static Map<String, Object?> _orderJson(Order o) => {
    ...o.toJson(),
    'paymentDueAt': o.paymentDueAt?.toUtc().toIso8601String(),
  };

  final posted = <Map<String, dynamic>>[];

  /// The live stream stays open and silent; everything else is [_answer]ed.
  late final client = MockClient.streaming((request, body) async {
    if (request.url.path.endsWith('/my-orders/stream')) {
      if (refuseStream case final status?) {
        return http.StreamedResponse(const Stream.empty(), status);
      }
      final events = _events = StreamController<List<int>>();
      if (request case http.Abortable(:final abortTrigger?)) {
        unawaited(
          abortTrigger.whenComplete(() {
            events
              ..addError(http.RequestAbortedException(request.url))
              ..close();
          }),
        );
      }
      return http.StreamedResponse(events.stream, 200);
    }
    final reply = await _answer(
      http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = await body.toBytes(),
    );
    return http.StreamedResponse(
      Stream.value(reply.bodyBytes),
      reply.statusCode,
      headers: reply.headers,
    );
  });

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    if (path.endsWith('/my-orders')) {
      checks++;
      await hold?.future;
      final list = orders;
      if (list == null) return http.Response('boom', 500);
      return json([for (final o in list) _orderJson(o)]);
    }
    if (path.endsWith('/orders') && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      posted.add(body);
      return json({...body, 'customerKey': 'k'.padRight(43, 'A')});
    }
    if (path.endsWith('/payment-info')) {
      return json({'transferEnabled': false, 'staticQrImage': 'qr.png'});
    }
    if (path.endsWith('/menu')) {
      return json([
        {
          'id': dish.id,
          'name': dish.name,
          'description': '',
          'price': dish.price,
          'category': 'food',
          'allowToppings': false,
          'image': null,
          'available': true,
        },
      ]);
    }
    if (path.endsWith('/toppings')) return json(<Object>[]);
    return http.Response('no such route', 404);
  }
}

void main() {
  late Server server;

  void reset() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
    MyOrders.instance.setApiForTest(OrderApiClient());
  }

  setUp(() {
    reset();
    server = Server();
    MyOrders.instance.setApiForTest(OrderApiClient(client: server.client));
    Cart.instance.add(dish);
  });
  tearDown(reset);

  /// What this browser knows about [orders]; the server says the same.
  void know(List<Order> orders) {
    MyOrders.instance.seedForTest(orders);
    server.orders = orders;
  }

  /// Opens the cart on top of a home page. The screen is tall unless [tall] is
  /// false, so the whole list is built and tests can find the button.
  Future<void> openCart(
    WidgetTester tester, {
    Locale locale = const Locale('vi'),
    double textScale = 1,
    bool tall = true,
  }) async {
    if (tall) {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      l10nApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CartPage(
                  paymentClient: PaymentClient(client: server.client),
                  menuState: MenuState(OrderApiClient(client: server.client)),
                ),
              ),
            ),
            child: const Text('home'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  final notice = find.byType(UnpaidOrderNotice, skipOffstage: false);
  final payButton = find.widgetWithText(FilledButton, 'Thanh toán');
  final openPayment = find.text('Mở trang thanh toán');

  bool canPay(WidgetTester tester) =>
      tester.widget<FilledButton>(payButton).onPressed != null;

  Future<void> show(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
  }

  /// Types the name, picks cash and opens the confirmation screen.
  Future<Finder> toConfirm(WidgetTester tester) async {
    await show(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'An');
    await show(tester, find.text('Tiền mặt'));
    await tester.tap(find.text('Tiền mặt'));
    await tester.pump();
    await show(tester, payButton);
    await tester.tap(payButton);
    await tester.pumpAndSettle();
    final confirm = find.descendant(
      of: find.byType(CheckoutConfirmPage),
      matching: find.text('Thanh toán'),
    );
    await show(tester, confirm);
    return confirm;
  }

  Future<void> order(WidgetTester tester) async {
    await tester.tap(await toConfirm(tester));
    await tester.pumpAndSettle();
  }

  void expectBlocked(WidgetTester tester) {
    expect(server.posted, isEmpty);
    expect(notice, findsOneWidget);
    expect(canPay(tester), isFalse);
    expect(Cart.instance.isEmpty, isFalse);
  }

  testWidgets('a known unpaid transfer: the notice, and the button is off', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    know([earlier('111122'), earlier('333344', method: cash)]);
    await openCart(tester);
    await show(tester, payButton);
    expectBlocked(tester);
    final text = find.textContaining('Bạn có đơn đang chờ thanh toán.');
    expect(tester.getSemantics(text), isSemantics(isLiveRegion: true));
    expect(find.text('#1122: 50.000 VNĐ'), findsOneWidget);
    // The unpaid cash order isn't listed.
    expect(find.textContaining('#3344'), findsNothing);
    expect(openPayment, findsOneWidget);
    semantics.dispose();
  });

  testWidgets('two unpaid transfers: two rows', (tester) async {
    know([earlier('111122'), earlier('333344')]);
    await openCart(tester);
    expect(
      find.descendant(of: notice, matching: find.textContaining('50.000')),
      findsNWidgets(2),
    );
    expect(openPayment, findsNWidgets(2));
    for (final id in ['1122', '3344']) {
      expect(find.bySemanticsLabel('Mở trang thanh toán #$id'), findsOneWidget);
    }
  });

  testWidgets('only an unpaid cash order: a new order is sent', (tester) async {
    know([earlier('111122', method: cash)]);
    await openCart(tester);
    expect(notice, findsNothing);
    await order(tester);
    expect(server.posted, hasLength(1));
  });

  testWidgets('the first order is sent without asking the server first', (
    tester,
  ) async {
    await openCart(tester);
    await order(tester);
    expect(server.checks, 0);
    expect(server.posted, hasLength(1));
  });

  testWidgets('an old screen: the check finds the unpaid transfer, nothing '
      'is sent, everything typed is kept', (tester) async {
    know([earlier('111122', method: cash)]);
    await openCart(tester, tall: false);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    // Staff switched it to transfer; this screen has not heard yet.
    server.orders = [earlier('111122')];
    await order(tester);
    expectBlocked(tester);
    expect(find.text('An', skipOffstage: false), findsOneWidget);
    expect(
      tester
          .widget<PaymentMethodPicker>(
            find.byType(PaymentMethodPicker, skipOffstage: false),
          )
          .selected,
      cash,
    );
    expect(tester.getRect(notice).top, lessThan(600)); // scrolled into view
  });

  testWidgets('the check fails: the order is sent', (tester) async {
    know([earlier('111122', status: OrderStatus.preparing)]);
    await openCart(tester);
    server.orders = null;
    await order(tester);
    expect(server.posted, hasLength(1));
  });

  testWidgets('the check fails, but an unpaid transfer became known while '
      'confirming: nothing is sent', (tester) async {
    know([earlier('111122', status: OrderStatus.preparing)]);
    await openCart(tester);
    final confirm = await toConfirm(tester);
    MyOrders.instance.seedForTest([earlier('111122')]);
    server.orders = null;
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expectBlocked(tester);
  });

  testWidgets('the check hangs: a spinner, a second tap does nothing, sent '
      'after 5 seconds as confirmed', (tester) async {
    know([earlier('111122', status: OrderStatus.preparing)]);
    await openCart(tester);
    final confirm = await toConfirm(tester);
    final hold = server.hold = Completer<void>();
    await tester.tap(confirm);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final spinner = find.descendant(
      of: find.byType(FilledButton),
      matching: find.byType(CircularProgressIndicator),
    );
    expect(spinner, findsOneWidget);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    // Changed during the check: not part of what was confirmed.
    Cart.instance.add(dish);
    await tester.pump(const Duration(seconds: 3));
    expect(server.posted, isEmpty);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();
    expect(server.checks, 1);
    expect(server.posted, hasLength(1));
    expect((server.posted.single['items'] as List).single['quantity'], 1);
    hold.complete();
    await tester.pumpAndSettle();
  });

  for (final (what, now, sends) in [
    ('still sent', OrderStatus.preparing, 1),
    ('not sent when blocked', OrderStatus.awaiting_payment, 0),
  ]) {
    testWidgets('leaving during the check: $what', (tester) async {
      know([earlier('111122', status: OrderStatus.preparing)]);
      await openCart(tester);
      final confirm = await toConfirm(tester);
      final hold = server.hold = Completer<void>();
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await goBack(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CartPage), findsNothing);
      server.orders = [earlier('111122', status: now)];
      hold.complete();
      await tester.pumpAndSettle();
      expect(server.posted, hasLength(sends));
      expect(Cart.instance.isEmpty, sends == 1);
      expect(tester.takeException(), isNull);
    });
  }

  /// Knows [order] with the live stream open: the server doesn't know the
  /// second key, so the store drops it and reconnects.
  Future<void> goLive(WidgetTester tester, Order order) async {
    know([order]);
    MyOrders.instance.seedForTest([order], unloadedIds: {'gone'});
    await MyOrders.instance.refresh();
    await tester.pumpAndSettle();
  }

  for (final (what, after) in [
    ('confirmed', earlier('111122', status: OrderStatus.preparing)),
    ('cancelled', earlier('111122', status: OrderStatus.cancelled)),
    ('switched to cash', earlier('111122', method: cash)),
  ]) {
    testWidgets('$what while the cart is open: a live update switches the '
        'button back on', (tester) async {
      await goLive(tester, earlier('111122'));
      await openCart(tester);
      expect(canPay(tester), isFalse);
      server.push(after);
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(canPay(tester), isTrue);
    });
  }

  testWidgets('the live stream is refused: the next poll switches the button '
      'back on', (tester) async {
    server.refuseStream = 503;
    await goLive(tester, earlier('111122'));
    await openCart(tester);
    expect(canPay(tester), isFalse);
    server.orders = [earlier('111122', status: OrderStatus.preparing)];
    await tester.pump(MyOrders.pollFirst);
    await tester.pumpAndSettle();
    expect(canPay(tester), isTrue);
    MyOrders.instance.clearForTest(); // stops the poll timer
  });

  testWidgets('switched from cash to transfer while the cart is open: '
      'blocked', (tester) async {
    await goLive(tester, earlier('111122', method: cash));
    await openCart(tester);
    expect(canPay(tester), isTrue);
    server.push(earlier('111122'));
    await tester.pumpAndSettle();
    expectBlocked(tester);
  });

  testWidgets('leaving the cart removes its listeners', (tester) async {
    know([earlier('111122')]);
    // ignore: invalid_use_of_protected_member
    bool listening() => MyOrders.instance.hasListeners;
    // ignore: invalid_use_of_protected_member
    bool cartListening() => Cart.instance.hasListeners;
    expect((listening(), cartListening()), (false, false));
    await openCart(tester);
    expect((listening(), cartListening()), (true, true));
    await goBack(tester);
    await tester.pumpAndSettle();
    expect((listening(), cartListening()), (false, false));
  });

  testWidgets('a double tap on the confirmation sends one order', (
    tester,
  ) async {
    know([earlier('111122', status: OrderStatus.preparing)]);
    await openCart(tester);
    final place = tester.getCenter(await toConfirm(tester));
    await tester.tapAt(place);
    await tester.tapAt(place);
    await tester.pumpAndSettle();
    expect(server.posted, hasLength(1));
  });

  for (final (method, page) in [
    (transfer, StaticQrPaymentPage),
    (oldTransfer, PaymentQrPage),
  ]) {
    testWidgets('${method.name}: the button opens $page; back keeps the cart', (
      tester,
    ) async {
      know([earlier('111122', method: method)]);
      await openCart(tester);
      await tester.enterText(find.byType(TextField), 'An');
      await show(tester, openPayment);
      await tester.tap(openPayment);
      // Not pumpAndSettle: the page may show a spinner.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(page), findsOneWidget);
      await goBack(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(page), findsNothing);
      expect(find.text('An', skipOffstage: false), findsOneWidget);
      expect(Cart.instance.isEmpty, isFalse);
    });
  }

  testWidgets('placing a transfer never flashes the notice', (tester) async {
    await openCart(tester);
    await tester.enterText(find.byType(TextField), 'An');
    final option = find.text('Chuyển khoản VietQR');
    await show(tester, option);
    await tester.tap(option);
    await tester.pump();
    await show(tester, payButton);
    await tester.tap(payButton);
    await tester.pumpAndSettle();
    final confirm = find.descendant(
      of: find.byType(CheckoutConfirmPage),
      matching: find.text('Thanh toán'),
    );
    await show(tester, confirm);
    await tester.tap(confirm);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(notice, findsNothing);
    }
    expect(server.posted, hasLength(1));
    expect(find.byType(StaticQrPaymentPage), findsOneWidget);
    expect(MyOrders.instance.unpaidTransferOrders, hasLength(1));
  });

  for (final locale in LocaleController.supported) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('fits at 360 px, text x$scale, ${locale.languageCode}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        know([earlier('111122'), earlier('333344', method: oldTransfer)]);
        await openCart(tester, locale: locale, textScale: scale, tall: false);
        await tester.scrollUntilVisible(
          find.byType(UnpaidOrderNotice),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final box = tester.getRect(notice);
        for (final text
            in find
                .descendant(of: notice, matching: find.byType(Text))
                .evaluate()) {
          final rect = tester.getRect(find.byWidget(text.widget));
          expect(rect.left, greaterThanOrEqualTo(box.left));
          expect(rect.right, lessThanOrEqualTo(box.right));
        }
      });
    }
  }
}
