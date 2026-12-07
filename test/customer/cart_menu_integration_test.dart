import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/checkout_confirm_page.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/models/menu_item.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/l10n_app.dart';

// The real app: the menu page stays mounted under the cart and its menu
// listener refreshes the cart after the reload that follows a 409. The unit
// tests of the cart page alone can't see what that does to the failure text.

const xoiThit = MenuItem(
  id: 'xoi-thit',
  name: 'Xôi thịt',
  description: '',
  price: 25000,
);
const che = MenuItem(id: 'che', name: 'Chè', description: '', price: 15000);

Map<String, Object?> menuJson(String id, String name, num price) => {
  'id': id,
  'name': name,
  'description': '',
  'price': price,
  'category': 'food',
  'allowToppings': false,
  'image': null,
  'available': true,
};

MenuState menuServing(List<Map<String, Object?>> items) => MenuState(
  OrderApiClient(
    client: MockClient((request) async {
      final body = request.url.path == '/api/menu' ? items : <Object>[];
      return http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  ),
);

void main() {
  void reset() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
    MyOrders.instance.setApiForTest(OrderApiClient());
  }

  setUp(reset);
  tearDown(reset);

  /// Mounts the menu page (already loaded with [before]) and opens the cart
  /// on top of it, both on the same [menu]; the server refuses every order
  /// with 409 and the menu then serves [after].
  Future<void> openBoth(
    WidgetTester tester,
    List<MenuItem> inCart,
    List<Map<String, Object?>> after,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final served = [
      menuJson('xoi-thit', 'Xôi thịt', 25000),
      menuJson('che', 'Chè', 15000),
    ];
    // The menu changes at the moment the server refuses the order (after the
    // confirmation screen's own check saw the unchanged menu).
    MyOrders.instance.setApiForTest(
      OrderApiClient(
        client: MockClient((_) async {
          served
            ..clear()
            ..addAll(after);
          return http.Response('x', 409);
        }),
      ),
    );
    final menu = menuServing(served);
    await menu.load();
    inCart.forEach(Cart.instance.add);
    await tester.pumpWidget(l10nApp(home: MenuPage(state: menu)));
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => CartPage(menuState: menu, paymentClient: null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'An');
    await tester.ensureVisible(find.text('Tiền mặt'));
    await tester.pump();
    await tester.tap(find.text('Tiền mặt'));
    await tester.pump();
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump();
    await tester.tap(find.text('Thanh toán'));
    await tester.pumpAndSettle();
    final pay = find.descendant(
      of: find.byType(CheckoutConfirmPage),
      matching: find.text('Thanh toán'),
    );
    await tester.ensureVisible(pay);
    await tester.pump();
    await tester.tap(pay);
    await tester.pumpAndSettle();
  }

  testWidgets('one dish, gone from the menu: the cart empties but the list '
      'of what changed stays', (tester) async {
    await openBoth(tester, [xoiThit], [menuJson('che', 'Chè', 15000)]);
    expect(Cart.instance.isEmpty, isTrue);
    expect(find.byType(CartPage), findsOneWidget);
    expect(
      find.text(
        'Thực đơn vừa thay đổi. Vui lòng kiểm tra lại giỏ hàng rồi đặt lại:',
      ),
      findsOneWidget,
    );
    expect(find.text('• Xôi thịt đã hết'), findsOneWidget);
    expect(find.text('Giỏ hàng trống.'), findsOneWidget);
    expect(MyOrders.instance.ids, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('two dishes, one gone: the list names it and the other line '
      'stays', (tester) async {
    await openBoth(tester, [xoiThit, che], [menuJson('che', 'Chè', 15000)]);
    expect(Cart.instance.lines.keys.map((l) => l.item.id), ['che']);
    expect(find.text('• Xôi thịt đã hết'), findsOneWidget);
    expect(find.text('Chè'), findsWidgets);
    expect(find.widgetWithText(TextField, 'An'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
