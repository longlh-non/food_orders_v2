import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/l10n_app.dart';

import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/payment_method_picker.dart';
import 'package:food_orders/customer/pages/payment_qr_page.dart';
import 'package:food_orders/customer/pages/static_qr_payment_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/models/menu_item.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:food_orders/shared/models/topping.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const xoiThit = MenuItem(
  id: 'xoi-thit',
  name: 'Xôi thịt',
  description: '',
  price: 25000,
);

/// Echoes the posted order back with a customer key, like the real
/// backend's 200.
http.Response echo(http.Request request) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      ...jsonDecode(request.body) as Map<String, dynamic>,
      'customerKey': 'k0123456789abcdefghijklmnopqrstuvwxyzABCD_-',
    }),
  ),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// A payment client whose `/payment-info` says the old transfer is
/// [enabled] and names the static QR picture [staticQr] (absent when null),
/// or fails with a 500 when [enabled] is null.
PaymentClient paymentClient({
  bool? enabled = false,
  String? staticQr = 'qr-shop.png',
}) => PaymentClient(
  client: MockClient((_) async {
    if (enabled == null) return http.Response('boom', 500);
    return http.Response(
      jsonEncode({
        ...enabled
            ? {
                'transferEnabled': true,
                'bankName': 'ACB',
                'accountNumber': '123456',
                'accountName': 'QUAN XOI',
              }
            : {'transferEnabled': false},
        'staticQrImage': ?staticQr,
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

/// A mock server for [MyOrders]: the live stream (`/my-orders/stream`) stays
/// open until it is aborted and is not counted; every other request is added
/// to [sent] and answered by [respond].
MockClient serverFor(
  List<http.Request> sent,
  Future<http.Response> Function(http.Request) respond,
) => MockClient.streaming((request, bodyStream) async {
  if (request.url.path == '/api/my-orders/stream') {
    final body = StreamController<List<int>>();
    if (request case http.Abortable(:final abortTrigger?)) {
      abortTrigger.whenComplete(() {
        body.addError(http.RequestAbortedException(request.url));
        body.close();
      });
    }
    return http.StreamedResponse(body.stream, 200);
  }
  final plain = http.Request(request.method, request.url)
    ..headers.addAll(request.headers)
    ..bodyBytes = await bodyStream.toBytes();
  sent.add(plain);
  final answer = await respond(plain);
  return http.StreamedResponse(
    Stream.value(answer.bodyBytes),
    answer.statusCode,
    headers: answer.headers,
  );
});

void main() {
  void reset() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
    MyOrders.instance.setApiForTest(OrderApiClient());
  }

  setUp(reset);
  tearDown(reset);

  /// Scrolls to the option with [label] and taps it.
  Future<void> chooseMethod(WidgetTester tester, String label) async {
    final option = find.text(label);
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pump();
  }

  /// The card text for [method] in Vietnamese.
  String optionLabel(PaymentMethod method) => switch (method) {
    PaymentMethod.cash => 'Tiền mặt',
    PaymentMethod.bank_transfer_static => 'Chuyển khoản VietQR',
    PaymentMethod.bank_transfer => 'Chuyển khoản',
  };

  /// Opens the cart from a home page (so it can pop), with the repository
  /// talking to [respond]. Returns how many requests were sent.
  Future<List<http.Request>> openCart(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) respond, {
    bool? transferEnabled = false,
    String? staticQr = 'qr-shop.png',
    bool offerAmountQr = false,
    MenuState? menuState,
    // Nothing is preselected in the cart, so by default the helper taps cash
    // first (like a customer); pass null to leave the choice open.
    PaymentMethod? method = PaymentMethod.cash,
  }) async {
    final sent = <http.Request>[];
    MyOrders.instance.setApiForTest(
      OrderApiClient(client: serverFor(sent, respond)),
    );
    Cart.instance.add(xoiThit);
    await tester.pumpWidget(
      l10nApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CartPage(
                      paymentClient: paymentClient(
                        enabled: transferEnabled,
                        staticQr: staticQr,
                      ),
                      offerAmountQr: offerAmountQr,
                      menuState: menuState,
                    ),
                  ),
                ),
                child: const Text('open cart'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open cart'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'An');
    if (method != null) await chooseMethod(tester, optionLabel(method));
    return sent;
  }

  Finder placeButton() => find.byType(FilledButton);

  /// Brings the order button fully on screen. The button is the last thing
  /// in the list, so scroll to the end (`ensureVisible` can fall short while
  /// the list's length estimate is still settling).
  Future<void> showButton(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
    await tester.pumpAndSettle();
  }

  testWidgets('empty cart shows the Vietnamese title and empty text', (
    tester,
  ) async {
    Cart.instance.clear();
    await tester.pumpWidget(
      l10nApp(home: CartPage(paymentClient: paymentClient())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Giỏ hàng của bạn'), findsOneWidget);
    expect(find.text('Giỏ hàng trống.'), findsOneWidget);
  });

  testWidgets('empty name: the Vietnamese "enter your name" SnackBar', (
    tester,
  ) async {
    Cart.instance.add(xoiThit);
    await tester.pumpWidget(
      l10nApp(home: CartPage(paymentClient: paymentClient())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tên của bạn'), findsOneWidget);
    expect(find.text('Tổng cộng: 25.000 VNĐ'), findsOneWidget);
    await tester.tap(find.text('Đặt hàng'));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên của bạn'), findsOneWidget);
    expect(Cart.instance.isEmpty, isFalse);
  });

  testWidgets('success: tracks the order, empties the cart, closes', (
    tester,
  ) async {
    final sent = await openCart(tester, (r) async => echo(r));

    await tester.tap(find.text('Đặt hàng'));
    await tester.pumpAndSettle();

    expect(sent, hasLength(1));
    final id = (jsonDecode(sent.single.body) as Map)['id'] as String;
    expect(MyOrders.instance.ids, contains(id));
    // The key came back with the order and is stored, never shown.
    expect(MyOrders.instance.keyFor(id), isNotNull);
    expect(Cart.instance.isEmpty, isTrue);
    expect(find.byType(CartPage), findsNothing);
    expect(find.text('Đặt hàng thành công, An!'), findsOneWidget);
    expect(find.textContaining(MyOrders.instance.keyFor(id)!), findsNothing);
    expect(MyOrders.instance.orders.map((o) => o.id), [id]);
  });

  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  Future<void> chooseTransfer(WidgetTester tester) =>
      chooseMethod(tester, 'Chuyển khoản VietQR');

  testWidgets('Tiền mặt chosen: posts cash + preparing, no paymentDueAt', (
    tester,
  ) async {
    final sent = await openCart(tester, (r) async => echo(r));
    expect(find.text('Tiền mặt'), findsOneWidget);

    await tester.tap(find.text('Đặt hàng'));
    await tester.pumpAndSettle();

    final posted = body(sent.single);
    expect(posted['paymentMethod'], 'cash');
    expect(posted['status'], 'preparing');
    expect(posted.containsKey('paymentDueAt'), isFalse);
    expect(find.text('Đặt hàng thành công, An!'), findsOneWidget);
  });

  testWidgets('two choices: cash and "Chuyển khoản"; the old transfer is '
      'not offered', (tester) async {
    await openCart(tester, (r) async => echo(r), transferEnabled: true);
    final picker = tester.widget<PaymentMethodPicker>(
      find.byType(PaymentMethodPicker),
    );
    expect(picker.methods, [
      PaymentMethod.cash,
      PaymentMethod.bank_transfer_static,
    ]);
    expect(picker.enabled, contains(PaymentMethod.bank_transfer_static));
    expect(find.text('Tiền mặt'), findsOneWidget);
    expect(find.text('Chuyển khoản VietQR'), findsOneWidget);
    expect(offerAmountQrTransfer, isFalse);
  });

  testWidgets('Chuyển khoản (static QR set up, old transfer off): posts '
      'bank_transfer_static + awaiting_payment, opens the static page', (
    tester,
  ) async {
    final sent = await openCart(tester, (r) async => echo(r));
    await chooseTransfer(tester);

    await tester.tap(find.text('Đặt hàng'));
    // Not pumpAndSettle: the payment page shows a spinner while it loads.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final posted = body(sent.single);
    expect(posted['paymentMethod'], 'bank_transfer_static');
    expect(posted['status'], 'awaiting_payment');
    expect(posted.containsKey('paymentDueAt'), isFalse);
    final id = posted['id'] as String;
    expect(MyOrders.instance.ids, contains(id));
    expect(Cart.instance.isEmpty, isTrue);
    expect(find.byType(CartPage), findsNothing);
    expect(find.byType(PaymentQrPage), findsNothing);
    expect(
      tester
          .widget<StaticQrPaymentPage>(find.byType(StaticQrPaymentPage))
          .orderId,
      id,
    );
    expect(
      MyOrders.instance.orders.single.paymentMethod,
      PaymentMethod.bank_transfer_static,
    );
  });

  testWidgets('with the suspension switch on, the old choice is back and '
      'follows transferEnabled', (tester) async {
    // The old flow: the stored copy carries the payment deadline.
    final sent = await openCart(
      tester,
      (r) async {
        final stored = body(r)
          ..['paymentDueAt'] = DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 5))
              .toIso8601String()
          ..['customerKey'] = 'k0123456789abcdefghijklmnopqrstuvwxyzABCD_-';
        return http.Response.bytes(
          utf8.encode(jsonEncode(stored)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      },
      transferEnabled: true,
      staticQr: null,
      offerAmountQr: true,
    );
    final picker = tester.widget<PaymentMethodPicker>(
      find.byType(PaymentMethodPicker),
    );
    expect(picker.methods, [
      PaymentMethod.cash,
      PaymentMethod.bank_transfer_static,
      PaymentMethod.bank_transfer,
    ]);
    // The old one is on; the static one is off (no picture).
    expect(picker.enabled, contains(PaymentMethod.bank_transfer));
    expect(picker.enabled, isNot(contains(PaymentMethod.bank_transfer_static)));

    await chooseMethod(tester, 'Chuyển khoản');
    await tester.tap(find.text('Đặt hàng'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(body(sent.single)['paymentMethod'], 'bank_transfer');
    expect(body(sent.single)['status'], 'awaiting_payment');
    expect(find.byType(PaymentQrPage), findsOneWidget);
  });

  testWidgets('with the switch on but transferEnabled false, the old choice '
      'is shown disabled', (tester) async {
    await openCart(
      tester,
      (r) async => echo(r),
      transferEnabled: false,
      offerAmountQr: true,
    );
    final picker = tester.widget<PaymentMethodPicker>(
      find.byType(PaymentMethodPicker),
    );
    expect(picker.methods, hasLength(3));
    expect(picker.enabled, isNot(contains(PaymentMethod.bank_transfer)));
    expect(picker.enabled, contains(PaymentMethod.bank_transfer_static));
  });

  for (final (label, enabled, staticQr) in <(String, bool?, String?)>[
    ('no static QR', false, null),
    ('no static QR, old transfer set up', true, null),
    ('info call failed', null, 'qr-shop.png'),
  ]) {
    testWidgets('$label: transfer disabled with the reason, cash works', (
      tester,
    ) async {
      final sent = await openCart(
        tester,
        (r) async => echo(r),
        transferEnabled: enabled,
        staticQr: staticQr,
      );

      expect(find.text('Chuyển khoản chưa được bật'), findsOneWidget);
      await tester.tap(find.text('Chuyển khoản VietQR'), warnIfMissed: false);
      await tester.pump();
      await chooseMethod(tester, 'Tiền mặt');
      await tester.tap(find.text('Đặt hàng'));
      await tester.pumpAndSettle();

      expect(body(sent.single)['paymentMethod'], 'cash');
      expect(body(sent.single)['status'], 'preparing');
      expect(find.byType(PaymentQrPage), findsNothing);
      expect(find.byType(StaticQrPaymentPage), findsNothing);
    });
  }

  testWidgets('a typed name survives scrolling the field off-screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 40; i++) {
      Cart.instance.add(
        MenuItem(id: 'i$i', name: 'Món $i', description: '', price: 1000),
      );
    }
    await tester.pumpWidget(
      l10nApp(home: CartPage(paymentClient: paymentClient())),
    );
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: list,
    );
    await tester.enterText(find.byType(TextField), 'Bình');
    // A focused field is kept alive by the list; drop focus so it is truly
    // disposed when it scrolls away.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.drag(list, const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing, reason: 'scrolled away');

    await tester.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: list,
    );
    expect(find.widgetWithText(TextField, 'Bình'), findsOneWidget);
  });

  // ---- why an order was refused (409, 429, 503) ----

  const cha = Topping(id: 'them-cha', name: 'Thêm chả', price: 5000);

  Map<String, Object?> menuJson(
    String id,
    String name,
    num price, {
    bool available = true,
    bool allowToppings = true,
  }) => {
    'id': id,
    'name': name,
    'description': '',
    'price': price,
    'category': 'food',
    'allowToppings': allowToppings,
    'image': null,
    'available': available,
  };

  /// A [MenuState] on a mock server. [loads] counts the `GET /menu` calls.
  MenuState menuServing(
    List<Map<String, Object?>> items, {
    List<Map<String, Object?>> toppings = const [],
    List<int>? loads,
    bool fails = false,
  }) => MenuState(
    OrderApiClient(
      client: MockClient((request) async {
        if (fails) return http.Response('boom', 500);
        if (request.url.path == '/api/menu') loads?.add(1);
        final body = request.url.path == '/api/menu' ? items : toppings;
        return http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    ),
  );

  Future<void> placeAndSettle(WidgetTester tester) async {
    // The list builds lazily: scroll until the button exists first.
    await tester.scrollUntilVisible(
      placeButton(),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(placeButton());
    await tester.pump();
    await tester.tap(find.text('Đặt hàng'));
    await tester.pumpAndSettle();
  }

  // Here the menu page is not mounted, so nothing refreshes the cart after
  // the reload and the lines stay. In the real app its listener removes lines
  // whose dish left the menu: that case is covered with the real listener in
  // test/customer/cart_menu_integration_test.dart.
  void expectKept(WidgetTester tester) {
    expect(find.byType(CartPage), findsOneWidget);
    expect(Cart.instance.isEmpty, isFalse);
    expect(find.widgetWithText(TextField, 'An'), findsOneWidget);
    expect(MyOrders.instance.ids, isEmpty);
    expect(tester.widget<FilledButton>(placeButton()).onPressed, isNotNull);
  }

  const detailHead =
      'Thực đơn vừa thay đổi. Vui lòng kiểm tra lại giỏ hàng rồi đặt lại:';
  const genericMenuChanged =
      'Thực đơn vừa thay đổi (có món hết hoặc đổi giá). Vui lòng kiểm tra '
      'lại giỏ hàng rồi đặt lại.';

  group('409: the menu changed', () {
    testWidgets('an item sold out: says which, reloads the menu once', (
      tester,
    ) async {
      final loads = <int>[];
      final menu = menuServing([
        menuJson('xoi-thit', 'Xôi thịt', 25000, available: false),
      ], loads: loads);
      final sent = await openCart(
        tester,
        (_) async => http.Response('Menu item is sold out', 409),
        menuState: menu,
      );
      await placeAndSettle(tester);

      expect(sent, hasLength(1));
      expect(loads, hasLength(1));
      expect(find.text(detailHead), findsOneWidget);
      expect(find.text('• Xôi thịt đã hết'), findsOneWidget);
      expect(find.text(genericMenuChanged), findsNothing);
      expectKept(tester);
      // The server's words are never shown.
      expect(find.textContaining('sold out'), findsNothing);
    });

    testWidgets('an item gone from the menu: the same "đã hết" line', (
      tester,
    ) async {
      final menu = menuServing([menuJson('other', 'Chè', 15000)]);
      await openCart(
        tester,
        (_) async => http.Response('Unknown menu item', 409),
        menuState: menu,
      );
      await placeAndSettle(tester);
      expect(find.text('• Xôi thịt đã hết'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('a price change: from and to, with formatVnd', (tester) async {
      final menu = menuServing([menuJson('xoi-thit', 'Xôi thịt', 27000)]);
      await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      await placeAndSettle(tester);
      expect(
        find.text('• giá Xôi thịt đổi từ 25.000 VNĐ → 27.000 VNĐ'),
        findsOneWidget,
      );
      expectKept(tester);
    });

    testWidgets('a topping gone, a topping price change and a dish that no '
        'longer takes toppings', (tester) async {
      final menu = menuServing(
        [
          menuJson('xoi-thit', 'Xôi thịt', 25000),
          menuJson('xoi-xeo', 'Xôi xéo', 20000, allowToppings: false),
          menuJson('xoi-ngo', 'Xôi ngô', 18000),
        ],
        toppings: [
          {'id': 'them-cha', 'name': 'Thêm chả', 'price': 7000},
        ],
      );
      final sent = await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      const gone = Topping(id: 'them-trung', name: 'Thêm trứng', price: 3000);
      Cart.instance
        ..add(xoiThit, toppings: [cha, gone])
        ..add(
          const MenuItem(
            id: 'xoi-xeo',
            name: 'Xôi xéo',
            description: '',
            price: 20000,
          ),
          toppings: [cha],
        );
      await tester.pump();
      await placeAndSettle(tester);

      expect(sent, hasLength(1));
      expect(find.text('• Thêm trứng không còn'), findsOneWidget);
      // "Thêm chả" is listed once for its price, and once as not allowed on
      // Xôi xéo: two different lines.
      expect(
        find.text('• giá Thêm chả đổi từ 5.000 VNĐ → 7.000 VNĐ'),
        findsOneWidget,
      );
      expect(find.text('• Thêm chả không còn'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('nothing differs: the generic menu-changed text', (
      tester,
    ) async {
      final loads = <int>[];
      final menu = menuServing([
        menuJson('xoi-thit', 'Xôi thịt', 25000),
      ], loads: loads);
      await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      await placeAndSettle(tester);
      expect(loads, hasLength(1));
      expect(find.text(genericMenuChanged), findsOneWidget);
      expect(find.text(detailHead), findsNothing);
      expectKept(tester);
    });

    testWidgets('the reload fails: the generic text stays', (tester) async {
      final menu = menuServing(const [], fails: true);
      await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      await placeAndSettle(tester);
      expect(find.text(genericMenuChanged), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('a load already running is waited for, then compared', (
      tester,
    ) async {
      final gate = Completer<void>();
      final menu = MenuState(
        OrderApiClient(
          client: MockClient((request) async {
            await gate.future;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(
                  request.url.path == '/api/menu'
                      ? [menuJson('xoi-thit', 'Xôi thịt', 27000)]
                      : <Object>[],
                ),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      // The menu page's own load, still running when the 409 arrives.
      unawaited(menu.load());
      await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      await tester.tap(find.text('Đặt hàng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(genericMenuChanged), findsOneWidget);
      expect(tester.widget<FilledButton>(placeButton()).onPressed, isNotNull);
      gate.complete();
      await tester.pumpAndSettle();
      expect(
        find.text('• giá Xôi thịt đổi từ 25.000 VNĐ → 27.000 VNĐ'),
        findsOneWidget,
      );
      expectKept(tester);
    });

    testWidgets('the generic text shows while the reload is pending', (
      tester,
    ) async {
      final gate = Completer<void>();
      final menu = MenuState(
        OrderApiClient(
          client: MockClient((request) async {
            await gate.future;
            return http.Response('[]', 200);
          }),
        ),
      );
      await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      await tester.tap(find.text('Đặt hàng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(genericMenuChanged), findsOneWidget);
      expect(tester.widget<FilledButton>(placeButton()).onPressed, isNotNull);
      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  testWidgets('429: the too-many text, cart and name kept, no menu reload', (
    tester,
  ) async {
    final loads = <int>[];
    final menu = menuServing(const [], loads: loads);
    await openCart(
      tester,
      (_) async => http.Response('Too many orders, try again later', 429),
      menuState: menu,
    );
    await placeAndSettle(tester);
    expect(
      find.text('Bạn đặt đơn hơi nhanh. Vui lòng thử lại sau ít phút.'),
      findsOneWidget,
    );
    expect(loads, isEmpty);
    expectKept(tester);
    expect(find.textContaining('Too many'), findsNothing);
  });

  testWidgets('503 on a transfer order: the busy text, cash preselected, '
      'cart and name kept', (tester) async {
    final sent = await openCart(
      tester,
      (_) async => http.Response('Too many unpaid transfer orders', 503),
      method: null,
    );
    await chooseTransfer(tester);
    PaymentMethod? chosen() => tester
        .widget<PaymentMethodPicker>(find.byType(PaymentMethodPicker))
        .selected;
    expect(chosen(), PaymentMethod.bank_transfer_static);

    await placeAndSettle(tester);

    expect(sent, hasLength(1));
    expect(body(sent.single)['paymentMethod'], 'bank_transfer_static');
    expect(
      find.text(
        'Hiện có nhiều đơn chuyển khoản chưa thanh toán. Vui lòng chọn tiền '
        'mặt hoặc thử lại sau.',
      ),
      findsOneWidget,
    );
    expect(chosen(), PaymentMethod.cash);
    expectKept(tester);
    expect(find.byType(StaticQrPaymentPage), findsNothing);
  });

  testWidgets('after the busy text, a retry posts cash', (tester) async {
    var calls = 0;
    final sent = await openCart(tester, (r) async {
      calls++;
      return calls == 1
          ? http.Response('Too many unpaid transfer orders', 503)
          : echo(r);
    }, method: null);
    await chooseTransfer(tester);
    await placeAndSettle(tester);
    await placeAndSettle(tester);
    expect(sent, hasLength(2));
    expect(body(sent.last)['paymentMethod'], 'cash');
    expect(Cart.instance.isEmpty, isTrue);
  });

  // Every refusal text, at every text size: the top of the text is on screen
  // right after the tap and nothing overflows.
  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    for (final (label, status, available, transfer, first, last)
        in <(String, int, bool, bool, String, String?)>[
          ('409 generic', 409, true, false, genericMenuChanged, null),
          (
            '409 with details',
            409,
            false,
            false,
            detailHead,
            '• Xôi thịt đã hết',
          ),
          ('429', 429, true, false, 'Bạn đặt đơn hơi nhanh.', null),
          ('503 busy', 503, true, true, 'Hiện có nhiều đơn chuyển khoản', null),
        ]) {
      testWidgets('$label text fits at 360 px (text x$scale)', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        Cart.instance.add(xoiThit);
        MyOrders.instance.setApiForTest(
          OrderApiClient(
            client: MockClient((_) async => http.Response('x', status)),
          ),
        );
        await tester.pumpWidget(
          l10nApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: CartPage(
              paymentClient: paymentClient(),
              menuState: menuServing([
                menuJson('xoi-thit', 'Xôi thịt', 25000, available: available),
              ]),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final list = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byType(TextField),
          100,
          scrollable: list,
        );
        await tester.enterText(find.byType(TextField), 'An');
        final label = transfer ? 'Chuyển khoản VietQR' : 'Tiền mặt';
        await tester.scrollUntilVisible(
          find.text(label),
          100,
          scrollable: list,
        );
        await chooseMethod(tester, label);
        await tester.scrollUntilVisible(placeButton(), 100, scrollable: list);
        await showButton(tester);
        await tester.tap(placeButton());
        await tester.pumpAndSettle();
        final failure = tester.getRect(find.textContaining(first));
        expect(failure.top, greaterThanOrEqualTo(0));
        expect(failure.top, lessThanOrEqualTo(800));
        if (last != null) {
          // The last detail line is reachable and fully inside the screen
          // (a long list must not be cut off at the bottom).
          await tester.ensureVisible(find.text(last));
          await tester.pumpAndSettle();
          final tail = tester.getRect(find.text(last));
          expect(tail.top, greaterThanOrEqualTo(0));
          expect(tail.bottom, lessThanOrEqualTo(800));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (label, respond) in <(String, Future<http.Response> Function())>[
    ('400', () async => http.Response('items[0] has unknown fields', 400)),
    ('500', () async => http.Response('Internal Server Error', 500)),
    // A 503 on a cash order is not the transfer-busy case.
    ('503 on cash', () async => http.Response('Order storage is full', 503)),
    ('no answer', () async => throw http.ClientException('refused')),
  ]) {
    testWidgets('failure ($label): keeps cart and name, says so', (
      tester,
    ) async {
      final sent = await openCart(tester, (_) => respond());

      await tester.tap(find.text('Đặt hàng'));
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(find.byType(CartPage), findsOneWidget);
      // Above the button, so it is on screen without scrolling.
      expect(
        find.text('Không thể đặt hàng. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.text('Đặt hàng thành công, An!'), findsNothing);
      expect(Cart.instance.lines.values.single, 1);
      expect(find.widgetWithText(TextField, 'An'), findsOneWidget);
      expect(MyOrders.instance.ids, isEmpty);
      expect(MyOrders.instance.orders, isEmpty);
      expect(tester.widget<FilledButton>(placeButton()).onPressed, isNotNull);
      // The server's text is never shown.
      expect(find.textContaining('unknown fields'), findsNothing);
      expect(find.textContaining('Internal Server Error'), findsNothing);
    });
  }

  testWidgets('while sending: button disabled with a spinner, no 2nd send', (
    tester,
  ) async {
    final answer = Completer<http.Response>();
    final sent = await openCart(tester, (_) => answer.future);

    await tester.tap(find.text('Đặt hàng'));
    await tester.pump();

    expect(tester.widget<FilledButton>(placeButton()).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Đặt hàng'), findsNothing);
    await tester.tap(placeButton(), warnIfMissed: false);
    await tester.pump();
    expect(sent, hasLength(1));
    expect(Cart.instance.isEmpty, isFalse, reason: 'nothing cleared yet');

    answer.complete(http.Response('Internal Server Error', 500));
    await tester.pumpAndSettle();
    expect(find.text('Đặt hàng'), findsOneWidget);
    expect(tester.widget<FilledButton>(placeButton()).onPressed, isNotNull);
  });

  testWidgets('a retry after a failure sends a new order and succeeds', (
    tester,
  ) async {
    var calls = 0;
    final sent = await openCart(tester, (r) async {
      calls++;
      return calls == 1 ? http.Response('bad', 400) : echo(r);
    });

    await tester.tap(find.text('Đặt hàng'));
    await tester.pumpAndSettle();
    expect(find.byType(CartPage), findsOneWidget);

    await tester.tap(find.text('Đặt hàng'));
    await tester.pumpAndSettle();

    expect(sent, hasLength(2));
    String idOf(http.Request r) => (jsonDecode(r.body) as Map)['id'] as String;
    expect(idOf(sent[0]), isNot(idOf(sent[1])), reason: 'a new order per try');
    expect(find.byType(CartPage), findsNothing);
    expect(Cart.instance.isEmpty, isTrue);
    expect(MyOrders.instance.ids, hasLength(1));
  });

  testWidgets('shows unit prices and the total in VND', (tester) async {
    const xoi = MenuItem(
      id: 'xoi-thit',
      name: 'Xôi thịt',
      description: '',
      price: 25000,
    );
    const traDa = MenuItem(
      id: 'tra-da',
      name: 'Trà đá',
      description: '',
      price: 4000,
    );
    Cart.instance
      ..add(xoi)
      ..add(xoi)
      ..add(traDa);

    await tester.pumpWidget(
      l10nApp(home: CartPage(paymentClient: paymentClient())),
    );

    expect(find.text('25.000 VNĐ / món'), findsOneWidget);
    expect(find.text('4.000 VNĐ / món'), findsOneWidget);
    expect(find.text('Tổng cộng: 54.000 VNĐ'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
  });

  testWidgets('leaving mid-request: the accepted order is still tracked', (
    tester,
  ) async {
    final answer = Completer<http.Response>();
    late http.Request request;
    await openCart(tester, (r) {
      request = r;
      return answer.future;
    });

    await tester.tap(find.text('Đặt hàng'));
    await tester.pump();
    await goBack(tester);
    await tester.pumpAndSettle();
    expect(find.byType(CartPage), findsNothing);

    answer.complete(echo(request));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(MyOrders.instance.ids, hasLength(1));
    expect(Cart.instance.isEmpty, isTrue);
  });

  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    testWidgets('failure text fits at 360 px (text x$scale)', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      Cart.instance
        ..add(xoiThit)
        ..add(
          const MenuItem(id: 'a', name: 'Trà đá', description: '', price: 4000),
        )
        ..add(
          const MenuItem(
            id: 'b',
            name: 'Cà phê',
            description: '',
            price: 20000,
          ),
        );
      MyOrders.instance.setApiForTest(
        OrderApiClient(
          client: MockClient((_) async => http.Response('bad', 400)),
        ),
      );
      await tester.pumpWidget(
        l10nApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: CartPage(paymentClient: paymentClient()),
        ),
      );
      // At large text the form is below the fold and not built yet: scroll
      // to each widget before using it.
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byType(TextField),
        100,
        scrollable: list,
      );
      await tester.enterText(find.byType(TextField), 'An');
      await tester.scrollUntilVisible(
        find.text('Tiền mặt'),
        100,
        scrollable: list,
      );
      await chooseMethod(tester, 'Tiền mặt');
      await tester.scrollUntilVisible(placeButton(), 100, scrollable: list);
      await showButton(tester);
      await tester.tap(placeButton());
      await tester.pumpAndSettle();
      // No scrolling: the failure line is on screen right after the tap.
      final failure = tester.getRect(
        find.text('Không thể đặt hàng. Vui lòng thử lại.'),
      );
      expect(failure.top, greaterThanOrEqualTo(0));
      expect(failure.bottom, lessThanOrEqualTo(800));

      expect(tester.takeException(), isNull);
      expect(
        find.text('Không thể đặt hàng. Vui lòng thử lại.'),
        findsOneWidget,
      );
    });
  }

  for (final (label, enabled, pickTransfer) in <(String, bool, bool)>[
    ('transfer disabled, reason shown', false, false),
    ('Chuyển khoản selected', true, true),
  ]) {
    testWidgets('$label fits at 360 px (text x2.0)', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      Cart.instance.add(xoiThit);
      MyOrders.instance.setApiForTest(
        OrderApiClient(
          client: MockClient((_) async => http.Response('bad', 400)),
        ),
      );
      await tester.pumpWidget(
        l10nApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: CartPage(
            paymentClient: paymentClient(staticQr: enabled ? 'qr.png' : null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byType(Scrollable).first;
      if (!enabled) {
        await tester.scrollUntilVisible(
          find.text('Chuyển khoản chưa được bật'),
          100,
          scrollable: list,
        );
      }
      final label = pickTransfer ? 'Chuyển khoản VietQR' : 'Tiền mặt';
      await tester.scrollUntilVisible(find.text(label), 100, scrollable: list);
      await chooseMethod(tester, label);
      // The name field is above the payment choice. At the bigger theme text
      // the list has scrolled far enough to drop it from the built range, so
      // look for it upwards (a no-op when it is still on screen).
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -100,
        scrollable: list,
      );
      await tester.enterText(find.byType(TextField), 'An');
      await tester.scrollUntilVisible(placeButton(), 100, scrollable: list);
      await tester.pumpAndSettle();
      // The longer Vietnamese text can leave the button half below the fold.
      await showButton(tester);
      await tester.tap(placeButton());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final failure = tester.getRect(
        find.text('Không thể đặt hàng. Vui lòng thử lại.'),
      );
      expect(failure.top, greaterThanOrEqualTo(0));
      expect(failure.bottom, lessThanOrEqualTo(800));
    });
  }

  // ---- the payment method cards ----

  /// The tappable card that holds [label].
  Finder cardOf(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;

  const promptText = 'Vui lòng chọn phương thức thanh toán';

  testWidgets('nothing preselected: ordering sends nothing and says why', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final sent = await openCart(tester, (r) async => echo(r), method: null);
    expect(find.text(promptText), findsNothing);
    for (final label in ['Tiền mặt', 'Chuyển khoản VietQR']) {
      await tester.ensureVisible(find.text(label));
      expect(
        tester.getSemantics(find.text(label)),
        isSemantics(isSelected: false, isButton: true),
        reason: label,
      );
    }
    expect(find.byIcon(Icons.check_circle), findsNothing);

    await tester.ensureVisible(placeButton());
    await tester.pump();
    await tester.tap(find.text('Đặt hàng'));
    await tester.pumpAndSettle();

    expect(sent, isEmpty);
    expect(find.text(promptText), findsOneWidget);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    final rect = tester.getRect(find.text(promptText));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(view.height));
    // Under the picker, not above it.
    expect(
      rect.top,
      greaterThanOrEqualTo(tester.getRect(cardOf('Tiền mặt')).bottom),
    );
    expect(find.text('Vui lòng nhập tên của bạn'), findsNothing);
    expect(Cart.instance.isEmpty, isFalse);
    handle.dispose();
  });

  testWidgets('no method and no name: both are shown, nothing is sent', (
    tester,
  ) async {
    final sent = await openCart(tester, (r) async => echo(r), method: null);
    await tester.enterText(find.byType(TextField), '');
    await tester.ensureVisible(placeButton());
    await tester.pump();
    await tester.tap(find.text('Đặt hàng'));
    await tester.pump();
    expect(find.text(promptText), findsOneWidget);
    expect(find.text('Vui lòng nhập tên của bạn'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('selecting highlights the card, shows the check, hides the '
      'prompt, and moves with the next tap', (tester) async {
    final handle = tester.ensureSemantics();
    await openCart(tester, (r) async => echo(r), method: null);
    await tester.ensureVisible(placeButton());
    await tester.pump();
    await tester.tap(find.text('Đặt hàng'));
    await tester.pump();
    expect(find.text(promptText), findsOneWidget);

    await chooseMethod(tester, 'Tiền mặt');
    expect(find.text(promptText), findsNothing);
    expect(
      tester.getSemantics(find.text('Tiền mặt')),
      isSemantics(
        isSelected: true,
        isButton: true,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Chuyển khoản VietQR')),
      isSemantics(isSelected: false, isInMutuallyExclusiveGroup: true),
    );
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    final check = tester.getCenter(find.byIcon(Icons.check_circle));
    expect(tester.getRect(cardOf('Tiền mặt')).contains(check), isTrue);

    await chooseMethod(tester, 'Chuyển khoản VietQR');
    expect(
      tester.getSemantics(find.text('Tiền mặt')),
      isSemantics(isSelected: false),
    );
    expect(
      tester.getSemantics(find.text('Chuyển khoản VietQR')),
      isSemantics(isSelected: true),
    );
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    final check2 = tester.getCenter(find.byIcon(Icons.check_circle));
    expect(
      tester.getRect(cardOf('Chuyển khoản VietQR')).contains(check2),
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('each card shows its icon', (tester) async {
    await openCart(tester, (r) async => echo(r), method: null);
    expect(find.byIcon(Icons.payments), findsOneWidget);
    expect(find.byIcon(Icons.qr_code_2), findsOneWidget);
    expect(paymentMethodIcon(PaymentMethod.cash), Icons.payments);
    expect(
      paymentMethodIcon(PaymentMethod.bank_transfer_static),
      Icons.qr_code_2,
    );
  });

  testWidgets('wide screen: the cards sit side by side, equal size, cash '
      'on the left', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await openCart(tester, (r) async => echo(r), method: null);
    final cash = tester.getRect(cardOf('Tiền mặt'));
    final transfer = tester.getRect(cardOf('Chuyển khoản VietQR'));
    expect(cash.top, transfer.top);
    expect(cash.height, transfer.height);
    expect(cash.width, transfer.width);
    expect(cash.right, lessThan(transfer.left));
  });

  for (final (label, enabled, staticQr) in <(String, bool?, String?)>[
    ('no static QR', false, null),
    ('info call failed', null, 'qr-shop.png'),
  ]) {
    testWidgets('$label: the transfer card can not be selected', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final sent = await openCart(
        tester,
        (r) async => echo(r),
        transferEnabled: enabled,
        staticQr: staticQr,
        method: null,
      );
      await tester.ensureVisible(find.text('Chuyển khoản VietQR'));
      await tester.pump();
      expect(
        tester.getSemantics(find.text('Chuyển khoản VietQR')),
        isSemantics(isEnabled: false, isSelected: false, isButton: true),
      );
      expect(
        find.descendant(
          of: cardOf('Chuyển khoản VietQR'),
          matching: find.text('Chuyển khoản chưa được bật'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Chuyển khoản VietQR'), warnIfMissed: false);
      await tester.pump();
      expect(find.byIcon(Icons.check_circle), findsNothing);

      await tester.ensureVisible(placeButton());
      await tester.pump();
      await tester.tap(find.text('Đặt hàng'));
      await tester.pump();
      expect(find.text(promptText), findsOneWidget);
      expect(sent, isEmpty);

      await chooseMethod(tester, 'Tiền mặt');
      await tester.tap(find.text('Đặt hàng'));
      await tester.pumpAndSettle();
      expect(body(sent.single)['paymentMethod'], 'cash');
      expect(body(sent.single)['status'], 'preparing');
      handle.dispose();
    });
  }

  testWidgets('while the info call is pending the transfer card is off, '
      'with no reason text', (tester) async {
    final gate = Completer<http.Response>();
    Cart.instance.add(xoiThit);
    await tester.pumpWidget(
      l10nApp(
        home: CartPage(
          paymentClient: PaymentClient(client: MockClient((_) => gate.future)),
        ),
      ),
    );
    await tester.pump();
    final picker = tester.widget<PaymentMethodPicker>(
      find.byType(PaymentMethodPicker),
    );
    expect(picker.enabled, {PaymentMethod.cash});
    expect(picker.showOffReason, isEmpty);
    expect(find.text('Chuyển khoản chưa được bật'), findsNothing);
    gate.complete(http.Response('x', 500));
    await tester.pumpAndSettle();
  });

  // The cards at 360 px: side by side at normal text, stacked and whole at
  // x2.0, in a Latin, a Lao and a Japanese label set, transfer disabled so
  // the reason text is part of the check.
  Future<void> pumpAt360(
    WidgetTester tester,
    Locale locale,
    double scale, {
    String? staticQr,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Cart.instance.add(xoiThit);
    await tester.pumpWidget(
      l10nApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: CartPage(paymentClient: paymentClient(staticQr: staticQr)),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in [
    const Locale('vi'),
    const Locale('lo'),
    const Locale('ja'),
  ]) {
    testWidgets('cards fit at 360 px, text x2.0, ${locale.languageCode}', (
      tester,
    ) async {
      await pumpAt360(tester, locale, 2.0);
      final l10n = AppLocalizations.of(tester.element(find.byType(CartPage)))!;
      final list = find.byType(Scrollable).first;
      final texts = [
        paymentMethodLabel(l10n, PaymentMethod.cash),
        paymentMethodLabel(l10n, PaymentMethod.bank_transfer_static),
        l10n.customerTransferOff,
      ];
      Rect? cashRect;
      Rect? transferRect;
      for (final label in texts.take(2)) {
        await tester.scrollUntilVisible(
          find.text(label),
          100,
          scrollable: list,
        );
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        final card = tester.getRect(cardOf(label));
        // Fully on screen, label whole inside its card.
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(360));
        final text = tester.getRect(find.text(label));
        expect(card.contains(text.topLeft), isTrue, reason: label);
        expect(card.contains(text.bottomRight), isTrue, reason: label);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.size.width, lessThanOrEqualTo(card.width));
        if (label == texts[0]) cashRect = card;
        if (label == texts[1]) transferRect = card;
      }
      // The reason is in the transfer card, whole.
      final reason = find.text(texts[2]);
      await tester.ensureVisible(reason);
      await tester.pumpAndSettle();
      final reasonRect = tester.getRect(reason);
      expect(transferRect!.contains(reasonRect.topLeft), isTrue);
      expect(transferRect.contains(reasonRect.bottomRight), isTrue);
      // At x2.0 the cards are stacked, cash first.
      expect(cashRect!.left, transferRect.left);
      expect(cashRect.bottom, lessThanOrEqualTo(transferRect.top));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cards are side by side at 360 px, text x1.0', (tester) async {
    await pumpAt360(tester, const Locale('vi'), 1.0);
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Tiền mặt'),
      100,
      scrollable: list,
    );
    await tester.ensureVisible(find.text('Chuyển khoản VietQR'));
    await tester.pumpAndSettle();
    final cash = tester.getRect(cardOf('Tiền mặt'));
    final transfer = tester.getRect(cardOf('Chuyển khoản VietQR'));
    expect(cash.top, transfer.top);
    expect(cash.height, transfer.height);
    expect(cash.right, lessThan(transfer.left));
    expect(tester.takeException(), isNull);
  });
}
