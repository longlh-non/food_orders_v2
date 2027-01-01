import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/l10n_app.dart';

import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/checkout_confirm_page.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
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

/// The thank-you after a cash order.
const cashThanks =
    'Cảm ơn An! Quán đã nhận đơn và sẽ xác nhận thanh toán của bạn.';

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

  /// The menu as the cart sees it now: every dish in the cart, available,
  /// with the same price; toppings only the ones in the cart.
  List<Object?> cartMenu({required bool toppings}) {
    final lines = Cart.instance.lines.keys;
    if (toppings) {
      final seen = <String>{};
      return [
        for (final line in lines)
          for (final t in line.toppings)
            if (seen.add(t.id)) {'id': t.id, 'name': t.name, 'price': t.price},
      ];
    }
    final seen = <String>{};
    return [
      for (final line in lines)
        if (seen.add(line.item.id))
          menuJson(
            line.item.id,
            line.item.name,
            line.item.price,
            allowToppings: line.item.allowToppings || line.toppings.isNotEmpty,
          ),
    ];
  }

  /// A [MenuState] on a mock server. The first load (the confirmation
  /// screen's check) always agrees with the cart, so the order is sent; the
  /// later loads (the reload after a 409) serve [items] and [toppings]
  /// (null: the cart's menu again). [loads] counts those later `GET /menu`
  /// calls; [gate] holds them back; [fails] makes them answer 500.
  MenuState menuServing(
    List<Map<String, Object?>>? items, {
    List<Map<String, Object?>> toppings = const [],
    List<int>? loads,
    bool fails = false,
    Completer<void>? gate,
  }) {
    var menuCalls = 0;
    var toppingCalls = 0;
    return MenuState(
      OrderApiClient(
        client: MockClient((request) async {
          final isMenu = request.url.path == '/api/menu';
          final first = (isMenu ? menuCalls++ : toppingCalls++) == 0;
          final Object? served;
          if (first || items == null) {
            served = cartMenu(toppings: !isMenu);
          } else {
            if (fails) return http.Response('boom', 500);
            await gate?.future;
            if (isMenu) loads?.add(1);
            served = isMenu ? items : toppings;
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode(served)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );
  }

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
                      // The confirmation screen compares the cart with the
                      // menu: by default one that agrees with the cart.
                      menuState: menuState ?? menuServing(null),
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

  /// The confirmation screen's "Thanh toán" (the cart's has the same text).
  Finder confirmPay() => find.descendant(
    of: find.byType(CheckoutConfirmPage),
    matching: find.text('Thanh toán'),
  );

  /// Taps the cart's "Thanh toán" and waits for the confirmation screen.
  Future<void> openConfirm(WidgetTester tester) async {
    await tester.tap(find.text('Thanh toán'));
    await tester.pumpAndSettle();
  }

  /// Taps the open confirmation screen's "Thanh toán".
  Future<void> confirmNow(WidgetTester tester, {bool settle = true}) async {
    // The list builds lazily: scroll until the button exists.
    await tester.scrollUntilVisible(
      confirmPay(),
      100,
      scrollable: find
          .descendant(
            of: find.byType(CheckoutConfirmPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(confirmPay());
    await tester.pump();
    await tester.tap(confirmPay());
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  /// The whole checkout: the cart's "Thanh toán", then the confirmation's.
  /// [settle] false only pumps once (a request or a spinner is pending).
  Future<void> checkout(WidgetTester tester, {bool settle = true}) async {
    await openConfirm(tester);
    await confirmNow(tester, settle: settle);
  }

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
    await tester.tap(find.text('Thanh toán'));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên của bạn'), findsOneWidget);
    expect(Cart.instance.isEmpty, isFalse);
  });

  testWidgets('success: tracks the order, empties the cart, closes', (
    tester,
  ) async {
    final sent = await openCart(tester, (r) async => echo(r));

    await checkout(tester);
    await tester.pumpAndSettle();

    expect(sent, hasLength(1));
    final id = (jsonDecode(sent.single.body) as Map)['id'] as String;
    expect(MyOrders.instance.ids, contains(id));
    // The key came back with the order and is stored, never shown.
    expect(MyOrders.instance.keyFor(id), isNotNull);
    expect(Cart.instance.isEmpty, isTrue);
    expect(find.byType(CartPage), findsNothing);
    expect(find.text(cashThanks), findsOneWidget);
    expect(find.textContaining(MyOrders.instance.keyFor(id)!), findsNothing);
    expect(MyOrders.instance.orders.map((o) => o.id), [id]);
  });

  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  Future<void> chooseTransfer(WidgetTester tester) =>
      chooseMethod(tester, 'Chuyển khoản VietQR');

  testWidgets(
    'Tiền mặt chosen: posts cash + awaiting_payment, no paymentDueAt',
    (tester) async {
      final sent = await openCart(tester, (r) async => echo(r));
      expect(find.text('Tiền mặt'), findsOneWidget);

      await checkout(tester);
      await tester.pumpAndSettle();

      final posted = body(sent.single);
      expect(posted['paymentMethod'], 'cash');
      expect(posted['status'], 'awaiting_payment');
      expect(posted.containsKey('paymentDueAt'), isFalse);
      expect(find.text(cashThanks), findsOneWidget);
    },
  );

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

    await checkout(tester, settle: false);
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
    await checkout(tester, settle: false);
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
      await checkout(tester);
      await tester.pumpAndSettle();

      expect(body(sent.single)['paymentMethod'], 'cash');
      expect(body(sent.single)['status'], 'awaiting_payment');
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

  Future<void> placeAndSettle(WidgetTester tester) async {
    // The list builds lazily: scroll until the button exists first.
    await tester.scrollUntilVisible(
      placeButton(),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(placeButton());
    await tester.pump();
    await checkout(tester);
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
      final menu = menuServing([
        menuJson('xoi-thit', 'Xôi thịt', 27000),
      ], gate: gate);
      await openCart(tester, (_) async {
        // The menu page's own load, still running when the 409 arrives.
        unawaited(menu.load());
        return http.Response('x', 409);
      }, menuState: menu);
      await checkout(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 500));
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
      final menu = menuServing(const [], gate: gate);
      await openCart(
        tester,
        (_) async => http.Response('x', 409),
        menuState: menu,
      );
      await checkout(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 500));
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
        await confirmNow(tester);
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

      await checkout(tester);
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(find.byType(CartPage), findsOneWidget);
      // Above the button, so it is on screen without scrolling.
      expect(
        find.text('Không thể đặt hàng. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.text(cashThanks), findsNothing);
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

    await checkout(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 500));

    // The confirmation has closed; the spinner is on the cart's button.
    expect(find.byType(CheckoutConfirmPage), findsNothing);
    expect(tester.widget<FilledButton>(placeButton()).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Thanh toán'), findsNothing);
    await tester.tap(placeButton(), warnIfMissed: false);
    await tester.pump();
    expect(sent, hasLength(1));
    expect(Cart.instance.isEmpty, isFalse, reason: 'nothing cleared yet');

    answer.complete(http.Response('Internal Server Error', 500));
    await tester.pumpAndSettle();
    expect(find.text('Thanh toán'), findsOneWidget);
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

    await checkout(tester);
    await tester.pumpAndSettle();
    expect(find.byType(CartPage), findsOneWidget);

    await checkout(tester);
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

    await checkout(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 500));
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
          home: CartPage(
            paymentClient: paymentClient(),
            menuState: menuServing(null),
          ),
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
      await confirmNow(tester);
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
            menuState: menuServing(null),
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
      await confirmNow(tester);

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
    await tester.tap(find.text('Thanh toán'));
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
    await tester.tap(find.text('Thanh toán'));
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
    await tester.tap(find.text('Thanh toán'));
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
      await tester.tap(find.text('Thanh toán'));
      await tester.pump();
      expect(find.text(promptText), findsOneWidget);
      expect(sent, isEmpty);

      await chooseMethod(tester, 'Tiền mặt');
      await checkout(tester);
      await tester.pumpAndSettle();
      expect(body(sent.single)['paymentMethod'], 'cash');
      expect(body(sent.single)['status'], 'awaiting_payment');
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
        if (label == texts[1]) transferRect = card;
      }
      // The reason is in the transfer card, whole.
      final reason = find.text(texts[2]);
      await tester.ensureVisible(reason);
      await tester.pumpAndSettle();
      final reasonRect = tester.getRect(reason);
      expect(transferRect!.contains(reasonRect.topLeft), isTrue);
      expect(transferRect.contains(reasonRect.bottomRight), isTrue);
      // At x2.0 the cards are stacked, cash first. Both rects are read at
      // the same scroll position (the ones above were read at different
      // positions, which only agreed while the list's length did).
      await tester.ensureVisible(find.text(texts[0]));
      await tester.pumpAndSettle();
      final cashNow = tester.getRect(cardOf(texts[0]));
      final transferNow = tester.getRect(cardOf(texts[1]));
      expect(cashNow.left, transferNow.left);
      expect(cashNow.bottom, lessThanOrEqualTo(transferNow.top));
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

  // ---- the confirmation screen ----

  const trung = Topping(
    id: 'them-trung',
    name: 'Thêm trứng tráng',
    price: 4000,
  );
  const traDa = MenuItem(
    id: 'tra-da',
    name: 'Trà đá',
    description: '',
    price: 4000,
    allowToppings: false,
  );

  /// The cart of the confirmation tests: 2 x Xôi thịt with two toppings
  /// (34.000 each) and 1 x Trà đá. Total 72.000.
  void fillCart() {
    Cart.instance
      ..clear()
      ..add(xoiThit, toppings: [cha, trung])
      ..add(xoiThit, toppings: [cha, trung])
      ..add(traDa);
  }

  /// A menu that always serves [items] and [toppings] as they are.
  MenuState menuFixed(
    List<Map<String, Object?>> items, {
    List<Map<String, Object?>> toppings = const [],
  }) => MenuState(
    OrderApiClient(
      client: MockClient(
        (request) async => http.Response.bytes(
          utf8.encode(
            jsonEncode(request.url.path == '/api/menu' ? items : toppings),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    ),
  );

  /// What the cart of [fillCart] agrees with.
  List<Map<String, Object?>> sameMenu({
    num xoiPrice = 25000,
    bool xoiAvailable = true,
  }) => [
    menuJson('xoi-thit', 'Xôi thịt', xoiPrice, available: xoiAvailable),
    menuJson('tra-da', 'Trà đá', 4000, allowToppings: false),
  ];

  const sameToppings = [
    {'id': 'them-cha', 'name': 'Thêm chả', 'price': 5000},
    {'id': 'them-trung', 'name': 'Thêm trứng tráng', 'price': 4000},
  ];

  Finder inConfirm(String text) => find.descendant(
    of: find.byType(CheckoutConfirmPage),
    matching: find.text(text),
  );

  /// Mounts a home page and pushes the confirmation screen on it; the
  /// popped result lands in the returned list.
  Future<List<bool?>> pumpConfirm(
    WidgetTester tester, {
    required MenuState menu,
    Locale locale = const Locale('vi'),
    double scale = 1.0,
    PaymentMethod method = PaymentMethod.cash,
    String name = 'An',
  }) async {
    final results = <bool?>[];
    await tester.pumpWidget(
      l10nApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: Text('home')),
      ),
    );
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => CheckoutConfirmPage(
                customerName: name,
                method: method,
                menuState: menu,
              ),
            ),
          )
          .then(results.add),
    );
    await tester.pumpAndSettle();
    return results;
  }

  group('the confirmation screen', () {
    testWidgets('an amount of a topping shows as x2, "each" for several '
        'dishes', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openCart(tester, (r) async => echo(r));
      const dish = MenuItem(
        id: 'xoi-thit',
        name: 'Xôi thịt',
        description: '',
        price: 25000,
      );
      const two = Topping(id: 'them-cha', name: 'Thêm chả', price: 5000);
      const other = Topping(id: 'them-trung', name: 'Thêm trứng', price: 4000);
      Cart.instance
        ..add(dish, toppings: [two, two])
        ..add(dish, toppings: [two, two])
        ..add(dish, toppings: [two, two, other]);
      await tester.pump();
      await openConfirm(tester);
      expect(inConfirm('+ Thêm chả x2 (mỗi phần)'), findsOneWidget);
      expect(inConfirm('+ Thêm chả x2   + Thêm trứng'), findsOneWidget);
    });

    testWidgets('opens with the order and the method, and sends nothing', (
      tester,
    ) async {
      final sent = await openCart(tester, (r) async => echo(r));
      fillCart();
      await tester.pump();
      final cartTotal = 'Tổng cộng: 72.000 VNĐ';
      expect(find.text(cartTotal), findsOneWidget);

      await openConfirm(tester);

      expect(find.byType(CheckoutConfirmPage), findsOneWidget);
      expect(inConfirm('Xác nhận đơn hàng'), findsOneWidget);
      expect(inConfirm('Tên: An'), findsOneWidget);
      expect(inConfirm('2 × Xôi thịt'), findsOneWidget);
      expect(inConfirm('1 × Trà đá'), findsOneWidget);
      expect(inConfirm('+ Thêm chả   + Thêm trứng tráng'), findsOneWidget);
      expect(inConfirm('34.000 VNĐ / món'), findsOneWidget);
      expect(inConfirm('4.000 VNĐ / món'), findsOneWidget);
      expect(inConfirm(cartTotal), findsOneWidget);
      expect(inConfirm('Phương thức thanh toán'), findsOneWidget);
      expect(inConfirm('Tiền mặt'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CheckoutConfirmPage),
          matching: find.byIcon(paymentMethodIcon(PaymentMethod.cash)),
        ),
        findsOneWidget,
      );
      expect(inConfirm('Quay lại để chỉnh sửa đơn'), findsOneWidget);
      // No permanent "estimated price" note (PAYUI14).
      expect(find.textContaining('ước tính'), findsNothing);
      expect(sent, isEmpty);
      expect(MyOrders.instance.ids, isEmpty);
    });

    testWidgets('shows the transfer label and icon', (tester) async {
      final sent = await openCart(
        tester,
        (r) async => echo(r),
        method: PaymentMethod.bank_transfer_static,
      );
      await openConfirm(tester);
      expect(inConfirm('Chuyển khoản VietQR'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CheckoutConfirmPage),
          matching: find.byIcon(
            paymentMethodIcon(PaymentMethod.bank_transfer_static),
          ),
        ),
        findsOneWidget,
      );
      expect(sent, isEmpty);
    });

    for (final viaAppBar in [false, true]) {
      testWidgets(
        'back (${viaAppBar ? 'app bar arrow' : 'the button'}) keeps lines, '
        'name and method, and sends nothing',
        (tester) async {
          final handle = tester.ensureSemantics();
          final sent = await openCart(
            tester,
            (r) async => echo(r),
            method: PaymentMethod.bank_transfer_static,
          );
          fillCart();
          await tester.pump();
          await openConfirm(tester);

          if (viaAppBar) {
            await goBack(tester);
          } else {
            await tester.tap(inConfirm('Quay lại để chỉnh sửa đơn'));
          }
          await tester.pumpAndSettle();

          expect(find.byType(CheckoutConfirmPage), findsNothing);
          expect(find.byType(CartPage), findsOneWidget);
          expect(Cart.instance.lines.values, [2, 1]);
          expect(find.widgetWithText(TextField, 'An'), findsOneWidget);
          await tester.ensureVisible(find.text('Chuyển khoản VietQR'));
          expect(
            tester.getSemantics(find.text('Chuyển khoản VietQR')),
            isSemantics(isSelected: true, isButton: true),
          );
          expect(sent, isEmpty);
          expect(MyOrders.instance.ids, isEmpty);
          handle.dispose();
        },
      );
    }

    testWidgets(
      'confirming a cash order posts the whole cart, awaiting payment',
      (tester) async {
        final sent = await openCart(tester, (r) async => echo(r));
        fillCart();
        await tester.pump();
        await checkout(tester);

        final posted = body(sent.single);
        expect(posted['customerName'], 'An');
        expect(posted['status'], 'awaiting_payment');
        expect(posted['paymentMethod'], 'cash');
        expect(posted.containsKey('paymentDueAt'), isFalse);
        final items = posted['items'] as List;
        expect(items, hasLength(2));
        expect((items[0] as Map)['id'], 'xoi-thit');
        expect((items[0] as Map)['quantity'], 2);
        expect(
          ((items[0] as Map)['toppings'] as List).map((t) => (t as Map)['id']),
          ['them-cha', 'them-trung'],
        );
        expect((items[1] as Map)['id'], 'tra-da');
        expect(find.text(cashThanks), findsOneWidget);
        // The server agrees with the confirmed total: no explanation.
        expect(find.textContaining('khác'), findsNothing);
        expect(Cart.instance.isEmpty, isTrue);
        expect(find.byType(CartPage), findsNothing);
      },
    );

    testWidgets('a double tap on "Thanh toán" sends one order and pops once', (
      tester,
    ) async {
      final sent = await openCart(tester, (r) async => echo(r));
      await openConfirm(tester);
      await tester.tap(confirmPay());
      await tester.tap(confirmPay(), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(MyOrders.instance.ids, hasLength(1));
      // Only the confirmation and the cart left: the home page is still here.
      expect(find.text('open cart'), findsOneWidget);
      expect(find.byType(CartPage), findsNothing);
      expect(find.byType(CheckoutConfirmPage), findsNothing);
    });

    testWidgets('a double tap on the cart button opens one confirmation', (
      tester,
    ) async {
      await openCart(tester, (r) async => echo(r));
      final button = tester.widget<FilledButton>(placeButton());
      // Two calls before any frame, like a fast double tap.
      button.onPressed!();
      button.onPressed!();
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutConfirmPage), findsOneWidget);
      await tester.tap(inConfirm('Quay lại để chỉnh sửa đơn'));
      await tester.pumpAndSettle();
      // One page was pushed, so one back lands on the cart.
      expect(find.byType(CartPage), findsOneWidget);
    });

    testWidgets('taps on the page while it slides out change nothing', (
      tester,
    ) async {
      // The server answers late, so the cart still holds its lines while
      // the page slides out and its buttons are still drawn.
      final answer = Completer<void>();
      final sent = await openCart(tester, (r) async {
        await answer.future;
        return echo(r);
      });
      await openConfirm(tester);
      await tester.tap(confirmPay());
      // The menu check finishes and the pop animation starts; the page is
      // still drawn for a few more frames.
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CheckoutConfirmPage), findsOneWidget);
      // The navigator ignores pointers on a leaving page, so taps never
      // arrive; call the buttons' handlers directly, as a stray event would.
      final onPage = find.descendant(
        of: find.byType(CheckoutConfirmPage),
        matching: find.byType(FilledButton),
      );
      final back = find.descendant(
        of: find.byType(CheckoutConfirmPage),
        matching: find.byType(OutlinedButton),
      );
      await tester.tap(onPage, warnIfMissed: false);
      await tester.tap(back, warnIfMissed: false);
      tester.widget<FilledButton>(onPage).onPressed!();
      tester.widget<OutlinedButton>(back).onPressed!();
      await tester.pump();
      answer.complete();
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(find.text('open cart'), findsOneWidget);
      expect(find.byType(CartPage), findsNothing);
    });

    testWidgets('a failure lands on the cart; confirming again sends a new '
        'order', (tester) async {
      var calls = 0;
      final sent = await openCart(tester, (r) async {
        calls++;
        return calls == 1
            ? http.Response('Internal Server Error', 500)
            : echo(r);
      });
      await checkout(tester);
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.byType(CheckoutConfirmPage), findsNothing);
      expect(
        find.text('Không thể đặt hàng. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'An'), findsOneWidget);
      expect(MyOrders.instance.ids, isEmpty);

      // The next tap goes through the confirmation again (PAYUI13).
      await openConfirm(tester);
      expect(find.byType(CheckoutConfirmPage), findsOneWidget);
      expect(sent, hasLength(1));
      await confirmNow(tester);
      expect(sent, hasLength(2));
      expect(body(sent[0])['id'], isNot(body(sent[1])['id']));
      expect(find.byType(CartPage), findsNothing);
    });

    testWidgets('an empty cart: the empty text, no "Thanh toán", back works', (
      tester,
    ) async {
      await openCart(tester, (r) async => echo(r));
      await openConfirm(tester);
      Cart.instance.clear();
      await tester.pump();
      expect(inConfirm('Giỏ hàng trống.'), findsOneWidget);
      expect(confirmPay(), findsNothing);
      await tester.tap(inConfirm('Quay lại để chỉnh sửa đơn'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutConfirmPage), findsNothing);
    });

    for (final locale in [
      const Locale('vi'),
      const Locale('lo'),
      const Locale('ja'),
    ]) {
      testWidgets('fits at 360 px, text x2.0, ${locale.languageCode}, also '
          'with the list of changes', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        fillCart();
        // A price change and a sold-out item: the longest explanation.
        final menu = menuFixed([
          menuJson('xoi-thit', 'Xôi thịt', 27000),
          menuJson('tra-da', 'Trà đá', 4000, available: false),
        ], toppings: sameToppings);
        await pumpConfirm(
          tester,
          menu: menu,
          locale: locale,
          scale: 2.0,
          method: PaymentMethod.bank_transfer_static,
          name: 'Nguyễn Thị Minh Anh Thư Nguyễn Thị Minh Anh Thư',
        );
        final page = find.byType(CheckoutConfirmPage);
        final list = find
            .descendant(of: page, matching: find.byType(Scrollable))
            .first;

        void expectButtonsWhole(WidgetTester tester) {
          for (final type in [FilledButton, OutlinedButton]) {
            final button = tester.getRect(find.byType(type));
            expect(button.left, greaterThanOrEqualTo(0));
            expect(button.right, lessThanOrEqualTo(360));
            expect(button.top, greaterThanOrEqualTo(0));
            expect(button.bottom, lessThanOrEqualTo(800));
            final label = tester.getRect(
              find.descendant(
                of: find.byType(type),
                matching: find.byType(Text),
              ),
            );
            expect(label.left, greaterThanOrEqualTo(button.left));
            expect(label.right, lessThanOrEqualTo(button.right));
            expect(label.top, greaterThanOrEqualTo(button.top));
            expect(label.bottom, lessThanOrEqualTo(button.bottom));
          }
        }

        await tester.drag(list, const Offset(0, -5000));
        await tester.pumpAndSettle();
        expectButtonsWhole(tester);

        // Tap "pay": the list of changes appears above the buttons.
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        await tester.drag(list, const Offset(0, -5000));
        await tester.pumpAndSettle();
        expect(find.byType(CheckoutConfirmPage), findsOneWidget);
        expectButtonsWhole(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ---- PAYUI14: say why the final price is different ----

  group('a difference between the cart and the menu', () {
    final changedPriceLine = '• giá Xôi thịt đổi từ 25.000 VNĐ → 27.000 VNĐ';

    testWidgets('a changed price: shown, with the new total; nothing leaves '
        'until the second tap', (tester) async {
      fillCart();
      final menu = menuFixed(sameMenu(xoiPrice: 27000), toppings: sameToppings);
      final results = await pumpConfirm(tester, menu: menu);
      expect(inConfirm('Tổng cộng: 72.000 VNĐ'), findsOneWidget);

      await tester.tap(confirmPay());
      await tester.pumpAndSettle();

      expect(results, isEmpty, reason: 'nothing is sent yet');
      expect(
        inConfirm('Giá hoặc món trong đơn vừa thay đổi so với lúc bạn chọn:'),
        findsOneWidget,
      );
      expect(inConfirm(changedPriceLine), findsOneWidget);
      // 2 x (27.000 + 9.000) + 4.000 = 76.000.
      expect(
        inConfirm('Tổng mới: 76.000 VNĐ. Vui lòng xem lại rồi xác nhận lại.'),
        findsOneWidget,
      );
      expect(inConfirm('Tổng cộng: 76.000 VNĐ'), findsOneWidget);

      await tester.tap(confirmPay());
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('a sold-out item: named, removed from the order, the other '
        'line stays', (tester) async {
      fillCart();
      final menu = menuFixed(
        sameMenu(xoiAvailable: false),
        toppings: sameToppings,
      );
      final results = await pumpConfirm(tester, menu: menu);
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(inConfirm('• Xôi thịt đã hết'), findsOneWidget);
      expect(inConfirm('1 × Trà đá'), findsOneWidget);
      expect(inConfirm('2 × Xôi thịt'), findsNothing);
      expect(
        inConfirm('Tổng mới: 4.000 VNĐ. Vui lòng xem lại rồi xác nhận lại.'),
        findsOneWidget,
      );
    });

    testWidgets('every dish gone: the explanation stays above the empty '
        'text', (tester) async {
      fillCart();
      final menu = menuFixed([menuJson('che', 'Chè', 15000)]);
      final results = await pumpConfirm(tester, menu: menu);
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();
      expect(results, isEmpty);
      expect(inConfirm('• Xôi thịt đã hết'), findsOneWidget);
      expect(inConfirm('• Trà đá đã hết'), findsOneWidget);
      expect(inConfirm('Giỏ hàng trống.'), findsOneWidget);
      expect(confirmPay(), findsNothing);
    });

    testWidgets('a removed topping: named; its line leaves the order, the '
        'total follows', (tester) async {
      fillCart();
      final menu = menuFixed(sameMenu(), toppings: [sameToppings.first]);
      final results = await pumpConfirm(tester, menu: menu);
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(inConfirm('• Thêm trứng tráng không còn'), findsOneWidget);
      // The line with the gone topping is dropped (the server would refuse
      // it); only the Trà đá is left.
      expect(inConfirm('2 × Xôi thịt'), findsNothing);
      expect(inConfirm('1 × Trà đá'), findsOneWidget);
      expect(
        inConfirm('Tổng mới: 4.000 VNĐ. Vui lòng xem lại rồi xác nhận lại.'),
        findsOneWidget,
      );
      expect(Cart.instance.total, 4000);
    });

    testWidgets('a dish that no longer takes toppings: named, the toppings '
        'leave, the dish stays, the total follows', (tester) async {
      fillCart();
      final menu = menuFixed([
        menuJson('xoi-thit', 'Xôi thịt', 25000, allowToppings: false),
        menuJson('tra-da', 'Trà đá', 4000, allowToppings: false),
      ], toppings: sameToppings);
      final results = await pumpConfirm(tester, menu: menu);
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(inConfirm('• Thêm chả không còn'), findsOneWidget);
      expect(inConfirm('2 × Xôi thịt'), findsOneWidget);
      expect(inConfirm('+ Thêm chả'), findsNothing);
      // 2 x 25.000 + 4.000 = 54.000, and the page shows the same.
      expect(
        inConfirm('Tổng mới: 54.000 VNĐ. Vui lòng xem lại rồi xác nhận lại.'),
        findsOneWidget,
      );
      expect(inConfirm('Tổng cộng: 54.000 VNĐ'), findsOneWidget);
      expect(Cart.instance.total, 54000);

      // Nothing is left to differ: the second tap goes through.
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('through the cart: a dish that no longer takes toppings is '
        'sent without them', (tester) async {
      final menu = menuFixed([
        menuJson('xoi-thit', 'Xôi thịt', 25000, allowToppings: false),
        menuJson('tra-da', 'Trà đá', 4000, allowToppings: false),
      ], toppings: sameToppings);
      final sent = await openCart(
        tester,
        (r) async => echo(r),
        menuState: menu,
      );
      fillCart();
      await tester.pump();
      await openConfirm(tester);
      await confirmNow(tester);
      expect(sent, isEmpty);
      await confirmNow(tester);

      expect(sent, hasLength(1));
      final items = body(sent.single)['items'] as List;
      expect(items, hasLength(2));
      final xoi = items.first as Map;
      expect(xoi['id'], 'xoi-thit');
      expect(xoi['quantity'], 2);
      expect(xoi['toppings'] ?? const [], isEmpty);
      expect(find.text(cashThanks), findsOneWidget);
    });

    testWidgets('the menu page refreshing the cart first does not hide the '
        'change (the cart is read before the load)', (tester) async {
      var menuCalls = 0;
      final menu = MenuState(
        OrderApiClient(
          client: MockClient((request) async {
            final isMenu = request.url.path == '/api/menu';
            if (isMenu) menuCalls++;
            // The first load agrees with the cart; later ones cost more.
            final served = isMenu
                ? sameMenu(xoiPrice: menuCalls > 1 ? 27000 : 25000)
                : sameToppings;
            return http.Response.bytes(
              utf8.encode(jsonEncode(served)),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      await menu.load();
      await tester.pumpWidget(l10nApp(home: MenuPage(state: menu)));
      await tester.pump();
      fillCart();
      final results = <bool?>[];
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => CheckoutConfirmPage(
                  customerName: 'An',
                  method: PaymentMethod.cash,
                  menuState: menu,
                ),
              ),
            )
            .then(results.add),
      );
      await tester.pumpAndSettle();

      await tester.tap(confirmPay());
      await tester.pumpAndSettle();

      expect(menuCalls, 2);
      expect(results, isEmpty, reason: 'the change must be shown, not sent');
      expect(inConfirm(changedPriceLine), findsOneWidget);
      expect(inConfirm('Tổng cộng: 76.000 VNĐ'), findsOneWidget);
      // The menu page's own note would repeat it: it is hidden.
      expect(find.textContaining('đã thay đổi.'), findsNothing);
    });

    testWidgets('no difference: no message, the screen closes with true', (
      tester,
    ) async {
      fillCart();
      final menu = menuFixed(sameMenu(), toppings: sameToppings);
      final results = await pumpConfirm(tester, menu: menu);
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();
      expect(results, [true]);
      expect(find.textContaining('vừa thay đổi'), findsNothing);
      expect(Cart.instance.total, 72000);
    });

    testWidgets('a menu that cannot be loaded does not block paying', (
      tester,
    ) async {
      fillCart();
      final menu = menuServing(const [], fails: true);
      await menu.load(); // the first load always works in this helper
      await menu.load();
      final results = await pumpConfirm(tester, menu: menu);
      await tester.tap(confirmPay());
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('through the cart: a changed price asks again, then sends '
        'the new price', (tester) async {
      final menu = menuFixed(sameMenu(xoiPrice: 27000), toppings: sameToppings);
      final sent = await openCart(
        tester,
        (r) async => echo(r),
        menuState: menu,
      );
      fillCart();
      await tester.pump();
      await openConfirm(tester);
      await confirmNow(tester);
      expect(sent, isEmpty, reason: 'the difference is shown first');
      expect(find.byType(CheckoutConfirmPage), findsOneWidget);
      expect(find.text(changedPriceLine), findsOneWidget);

      await confirmNow(tester);
      expect(sent, hasLength(1));
      final first = (body(sent.single)['items'] as List).first as Map;
      expect(first['price'], 27000);
      expect(find.text(cashThanks), findsOneWidget);
      // What was confirmed is what the server charged: no extra message.
      expect(find.textContaining('khác'), findsNothing);
    });

    testWidgets('after the order: a server total that differs is explained '
        '(cash)', (tester) async {
      final sent = await openCart(tester, (r) async {
        final stored = body(r);
        // The menu changed in the last seconds: the server's price wins.
        ((stored['items'] as List).first as Map)['price'] = 30000;
        stored['customerKey'] = 'k0123456789abcdefghijklmnopqrstuvwxyzABCD_-';
        return http.Response.bytes(
          utf8.encode(jsonEncode(stored)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await checkout(tester);
      expect(sent, hasLength(1));
      expect(find.text(cashThanks), findsOneWidget);
      // The thank-you goes first (4 s), then the explanation.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(
          'Thực đơn vừa đổi nên tổng tiền cuối cùng là 30.000 VNĐ, khác '
          '25.000 VNĐ bạn đã xác nhận.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('after the order: the same explanation over the transfer '
        'page', (tester) async {
      await openCart(tester, (r) async {
        final stored = body(r);
        ((stored['items'] as List).first as Map)['price'] = 30000;
        stored['customerKey'] = 'k0123456789abcdefghijklmnopqrstuvwxyzABCD_-';
        return http.Response.bytes(
          utf8.encode(jsonEncode(stored)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }, method: PaymentMethod.bank_transfer_static);
      await checkout(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(StaticQrPaymentPage), findsOneWidget);
      expect(find.textContaining('khác 25.000 VNĐ'), findsOneWidget);
    });
  });
}
