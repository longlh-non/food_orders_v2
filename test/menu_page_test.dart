import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/l10n_app.dart';

import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/pages/payment_qr_page.dart';
import 'package:food_orders/customer/pages/static_qr_payment_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/customer/widgets/order_panel.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

List<Map<String, Object>> menuJson({double burgerPrice = 25000}) => [
  {
    'id': 'burger',
    'name': 'Classic Burger',
    'description': 'Beef patty, lettuce, tomato, house sauce',
    'price': burgerPrice,
  },
  {
    'id': 'pizza',
    'name': 'Margherita Pizza',
    'description': 'Tomato, mozzarella, fresh basil',
    'price': 30000.0,
  },
  {
    'id': 'salad',
    'name': 'Caesar Salad',
    'description': 'Romaine, parmesan, croutons, caesar dressing',
    'price': 10000.0,
  },
  {
    'id': 'fries',
    'name': 'Fries',
    'description': 'Hand-cut, sea salt',
    'price': 15000.0,
  },
  {'id': 'soda', 'name': 'Soda', 'description': '330ml can', 'price': 4000.0},
];

/// A MenuState whose backend answers with whatever [respond] returns.
/// [respond] answers `/api/menu`; `/api/toppings` answers [toppings].
MenuState stateWith(
  FutureOr<http.Response> Function() respond, {
  List<Object> toppings = const [],
}) {
  return MenuState(
    OrderApiClient(
      client: MockClient(
        (request) async =>
            request.url.path.endsWith('/toppings') ? ok(toppings) : respond(),
      ),
    ),
  );
}

// UTF-8 with an explicit charset, like the real backend: a plain
// `http.Response(String)` would encode the body as Latin-1, which can't hold
// Vietnamese letters.
http.Response ok(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> pumpPage(
  WidgetTester tester,
  MenuState state, {
  double width = 800,
  double textScale = 1.0,
  Locale locale = const Locale('vi'),
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    l10nApp(
      locale: locale,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: MenuPage(state: state),
    ),
  );
}

/// Top edge of each tile's Add button, in grid order.
List<double> addButtonRows(WidgetTester tester) => tester
    .widgetList(find.byType(AddItemButton))
    .map((w) => tester.getTopLeft(find.byWidget(w)).dy)
    .toList();

void main() {
  void resetShared() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
  }

  setUp(resetShared);
  tearDown(resetShared);

  testWidgets('shows a spinner before the menu has loaded', (tester) async {
    final gate = Completer<http.Response>();
    final state = stateWith(() => gate.future);

    await pumpPage(tester, state);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    unawaited(state.load());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete(ok(menuJson()));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows names and prices once loaded', (tester) async {
    final state = stateWith(() => ok(menuJson()));
    await state.load();

    await pumpPage(tester, state, width: 1000);

    expect(find.text('Classic Burger'), findsOneWidget);
    expect(find.text('25.000 VNĐ'), findsOneWidget);
    expect(find.text('Soda'), findsOneWidget);
    expect(find.text('4.000 VNĐ'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
  });

  testWidgets('shows a generic error with Retry, which reloads', (
    tester,
  ) async {
    var fail = true;
    final state = stateWith(
      () => fail ? http.Response('boom: secret detail', 502) : ok(menuJson()),
    );
    await state.load();

    await pumpPage(tester, state);
    expect(find.text('Không tải được thực đơn'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);
    expect(find.textContaining('502'), findsNothing);

    fail = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Thử lại'));
    await tester.pumpAndSettle();

    expect(find.text('Không tải được thực đơn'), findsNothing);
    expect(find.text('Classic Burger'), findsOneWidget);
  });

  // An entirely empty menu shows the per-tab message (the old global
  // "Menu is empty" message was folded into it by the tabs card).
  testWidgets('shows the empty-tab message for an empty menu', (tester) async {
    final state = stateWith(() => ok(<Object>[]));
    await state.load();

    await pumpPage(tester, state);

    expect(find.text('Chưa có món nào trong mục này'), findsOneWidget);
  });

  testWidgets('Add puts the item in the cart', (tester) async {
    final state = stateWith(() => ok(menuJson()));
    await state.load();
    await pumpPage(tester, state, width: 1000);

    await tester.tap(find.byType(AddItemButton).first);
    await tester.pump();

    expect(Cart.instance.lines.keys.single.item.id, 'burger');
    expect(find.text('Đã thêm Classic Burger'), findsOneWidget);
  });

  group('category tabs', () {
    /// One item per category except Ăn vặt, which starts empty (TAB1).
    List<Map<String, Object>> mixedMenu({bool withNibble = false}) => [
      {
        'id': 'xoi-thit',
        'name': 'Xôi thịt',
        'description': '',
        'price': 25000.0,
        'category': 'food',
        'allowToppings': true,
      },
      {
        'id': 'mi-tom-bo',
        'name': 'Mì tôm bò',
        'description': '',
        'price': 30000.0,
        'category': 'food',
        'allowToppings': true,
      },
      {
        'id': 'tra-da',
        'name': 'Trà đá',
        'description': '',
        'price': 4000.0,
        'category': 'drink',
        'allowToppings': false,
      },
      {
        'id': 'trung-ngai-cuu',
        'name': 'Trứng ngải cứu',
        'description': '',
        'price': 10000.0,
        'category': 'snack',
        'allowToppings': false,
      },
      if (withNibble)
        {
          'id': 'khoai-lang-nuong',
          'name': 'Khoai lang nướng',
          'description': '',
          'price': 15000.0,
          'category': 'nibble',
          'allowToppings': false,
        },
    ];

    Future<void> openTab(WidgetTester tester, String label) async {
      await tester.tap(find.widgetWithText(Tab, label));
      await tester.pumpAndSettle();
    }

    testWidgets('shows four tabs with the owner\'s labels, in order', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();

      await pumpPage(tester, state);

      final labels = [
        for (final tab in find.byType(Tab).evaluate())
          tester
              .widget<Text>(
                find.descendant(
                  of: find.byWidget(tab.widget),
                  matching: find.byType(Text),
                ),
              )
              .data,
      ];
      expect(labels, ['Đồ ăn', 'Đồ uống', 'Ăn nhẹ', 'Ăn vặt']);
    });

    testWidgets('starts on Đồ ăn and each tab shows only its own items', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);

      expect(find.text('Xôi thịt'), findsOneWidget);
      expect(find.text('Mì tôm bò'), findsOneWidget);
      expect(find.text('Trà đá'), findsNothing);

      await openTab(tester, 'Đồ uống');
      expect(find.text('Trà đá'), findsOneWidget);
      expect(find.text('Xôi thịt'), findsNothing);

      await openTab(tester, 'Ăn nhẹ');
      expect(find.text('Trứng ngải cứu'), findsOneWidget);
      expect(find.text('Trà đá'), findsNothing);
    });

    testWidgets('keeps menu order inside a tab', (tester) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state, width: 1000);

      final xoi = tester.getTopLeft(find.text('Xôi thịt'));
      final mi = tester.getTopLeft(find.text('Mì tôm bò'));
      expect(xoi.dx, lessThan(mi.dx), reason: 'first item comes first');
    });

    testWidgets('Ăn vặt shows the empty message when it has no items', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);

      await openTab(tester, 'Ăn vặt');

      expect(find.text('Chưa có món nào trong mục này'), findsOneWidget);
    });

    testWidgets('Ăn vặt shows an item once one exists', (tester) async {
      final state = stateWith(() => ok(mixedMenu(withNibble: true)));
      await state.load();
      await pumpPage(tester, state);

      await openTab(tester, 'Ăn vặt');

      expect(find.text('Khoai lang nướng'), findsOneWidget);
      expect(find.text('Chưa có món nào trong mục này'), findsNothing);
    });

    testWidgets('Add on a drink tab adds the drink to the cart', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);

      await openTab(tester, 'Đồ uống');
      await tester.tap(find.byType(AddItemButton));
      await tester.pump();

      expect(Cart.instance.lines.keys.single.item.id, 'tra-da');
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('the tab bar fits at 360 px (text x$scale)', (tester) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();

        await pumpPage(tester, state, width: 360, textScale: scale);

        expect(tester.takeException(), isNull);
        expect(find.byType(Tab), findsNWidgets(4));
        // No label may be cut off: a too-narrow tab fades its text out
        // without raising any overflow error.
        for (final label in ['Đồ ăn', 'Đồ uống', 'Ăn nhẹ', 'Ăn vặt']) {
          final text = tester.renderObject<RenderParagraph>(find.text(label));
          expect(
            text.size.width,
            greaterThanOrEqualTo(
              text.getMaxIntrinsicWidth(double.infinity) - 0.5,
            ),
            reason: '"$label" is cut off at text x$scale',
          );
        }
        final rows = addButtonRows(tester);
        expect(rows[0], rows[1], reason: '2 columns at 360 px');
      });
    }

    // Note: the test font draws every glyph as a square with a line height of
    // about 1.0, so lo and ja change the label text and its width only. They do
    // not model the taller Lao or CJK line heights; whether real glyphs fit the
    // bar is checked by the owner on a phone (unverified).
    for (final code in ['vi', 'lo', 'ja']) {
      testWidgets('the tab bar fits at 360 px (text x2.0) in $code', (
        tester,
      ) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();

        await pumpPage(
          tester,
          state,
          width: 360,
          textScale: 2.0,
          locale: Locale(code),
        );

        expect(tester.takeException(), isNull);
        final tabs = find.byType(Tab);
        expect(tabs, findsNWidgets(4));
        for (var i = 0; i < 4; i++) {
          final tab = tabs.at(i);
          final label = find.descendant(of: tab, matching: find.byType(Text));
          final text = tester.renderObject<RenderParagraph>(label);
          expect(
            text.size.width,
            greaterThanOrEqualTo(
              text.getMaxIntrinsicWidth(double.infinity) - 0.5,
            ),
            reason: 'label $i is cut off in $code',
          );
          // The label and the whole tile (icon, gap, padding) stay inside
          // the tab's own height.
          final tabRect = tester.getRect(tab);
          final tile = find.descendant(
            of: tab,
            matching: find.byType(Container),
          );
          final tileRect = tester.getRect(tile.first);
          expect(
            tileRect.top,
            greaterThanOrEqualTo(tabRect.top - 0.5),
            reason: 'tile $i top leaves its tab in $code',
          );
          expect(
            tileRect.bottom,
            lessThanOrEqualTo(tabRect.bottom + 0.5),
            reason: 'tile $i bottom leaves its tab in $code',
          );
          expect(
            tester.getRect(label).bottom,
            lessThanOrEqualTo(tabRect.bottom + 0.5),
            reason: 'label $i leaves its tab in $code',
          );
        }
      });
    }

    testWidgets('each tile has its icon, in tab order', (tester) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);

      for (final (label, icon) in [
        ('Đồ ăn', Icons.rice_bowl),
        ('Đồ uống', Icons.local_drink),
        ('Ăn nhẹ', Icons.bakery_dining),
        ('Ăn vặt', Icons.cookie),
      ]) {
        expect(
          find.descendant(
            of: find.widgetWithText(Tab, label),
            matching: find.byIcon(icon),
          ),
          findsOneWidget,
          reason: label,
        );
      }
    });

    Color? labelColour(WidgetTester tester, String label) =>
        tester.widget<Text>(find.text(label)).style?.color;

    testWidgets('the selected tile is highlighted, and it follows taps', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);
      final primary = Theme.of(tester.element(find.byType(TabBar)))
          .colorScheme
          .primary;

      expect(labelColour(tester, 'Đồ ăn'), primary);
      expect(labelColour(tester, 'Đồ uống'), isNot(primary));
      FontWeight? weight(String label) =>
          tester.widget<Text>(find.text(label)).style?.fontWeight;
      expect(weight('Đồ ăn'), FontWeight.w900);
      expect(weight('Đồ uống'), isNot(FontWeight.w900));
      // An unselected label follows the theme's labelMedium weight.
      final themeWeight = Theme.of(tester.element(find.byType(TabBar)))
          .textTheme
          .labelMedium!
          .fontWeight;
      expect(weight('Đồ uống'), themeWeight);
      expect(weight('Đồ uống'), isNot(weight('Đồ ăn')));

      await openTab(tester, 'Đồ uống');
      expect(weight('Đồ uống'), FontWeight.w900);

      expect(labelColour(tester, 'Đồ uống'), primary);
      expect(labelColour(tester, 'Đồ ăn'), isNot(primary));
    });

    testWidgets('tapping a far tile never highlights the ones in between', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu(withNibble: true)));
      await state.load();
      await pumpPage(tester, state);
      final primary = Theme.of(tester.element(find.byType(TabBar)))
          .colorScheme
          .primary;

      await tester.tap(find.widgetWithText(Tab, 'Ăn vặt'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(labelColour(tester, 'Đồ uống'), isNot(primary));
        expect(labelColour(tester, 'Ăn nhẹ'), isNot(primary));
      }
      await tester.pumpAndSettle();
      expect(labelColour(tester, 'Ăn vặt'), primary);
    });

    testWidgets('swiping the menu moves the selection', (tester) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);
      final primary = Theme.of(tester.element(find.byType(TabBar)))
          .colorScheme
          .primary;

      await tester.fling(find.byType(TabBarView), const Offset(-600, 0), 2000);
      await tester.pumpAndSettle();

      expect(find.text('Trà đá'), findsOneWidget);
      expect(labelColour(tester, 'Đồ uống'), primary);
      expect(labelColour(tester, 'Đồ ăn'), isNot(primary));
    });

    testWidgets('at 360 px and text x2.0 the last tile can be scrolled to '
        'and selected', (tester) async {
      final state = stateWith(() => ok(mixedMenu(withNibble: true)));
      await state.load();
      await pumpPage(tester, state, width: 360, textScale: 2.0);
      expect(tester.takeException(), isNull);

      await tester.dragUntilVisible(
        find.widgetWithText(Tab, 'Ăn vặt'),
        find.byType(TabBar),
        const Offset(-100, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Ăn vặt'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Khoai lang nướng'), findsOneWidget);
    });

    testWidgets('the chosen tab is kept after visiting the cart', (
      tester,
    ) async {
      final state = stateWith(() => ok(mixedMenu()));
      await state.load();
      await pumpPage(tester, state);

      await openTab(tester, 'Đồ uống');
      await tester.tap(find.byTooltip('Giỏ hàng'));
      await tester.pumpAndSettle();
      expect(find.text('Giỏ hàng của bạn'), findsOneWidget);
      await goBack(tester);
      await tester.pumpAndSettle();

      expect(find.text('Trà đá'), findsOneWidget);
      expect(find.text('Xôi thịt'), findsNothing);
    });

    group('Your orders banner', () {
      Order order(String id, OrderStatus status) => Order(
        id: id,
        customerName: 'An',
        items: [OrderItem(name: 'Xôi thịt', quantity: 1, price: 25000)],
        status: status,
        placedAt: DateTime(2026, 11, 12, 8, 30),
      );

      testWidgets('shows on Đồ ăn and Đồ uống with an active order', (
        tester,
      ) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([order('mine', OrderStatus.preparing)]);
        await pumpPage(tester, state);

        expect(find.text('Đơn của bạn'), findsOneWidget);
        await openTab(tester, 'Đồ uống');
        expect(find.text('Đơn của bạn'), findsOneWidget);
        expect(find.text('Trà đá'), findsOneWidget);
      });

      testWidgets('is absent without an active order of this browser', (
        tester,
      ) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([
          // Someone else's order never reaches this browser's store, so it
          // is not here to be hidden: the banner reads only MyOrders.
          order('mine-done', OrderStatus.finished),
        ]);
        await pumpPage(tester, state);

        expect(find.text('Đơn của bạn'), findsNothing);
        await openTab(tester, 'Đồ uống');
        expect(find.text('Đơn của bạn'), findsNothing);
      });

      testWidgets('finished and cancelled leave the banner; preparing stays', (
        tester,
      ) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([
          order('cook-0001', OrderStatus.preparing),
          order('done-0002', OrderStatus.finished),
          order('gone-0003', OrderStatus.cancelled),
        ]);
        await pumpPage(tester, state);
        expect(find.text('#0001'), findsOneWidget);
        expect(find.text('#0002'), findsNothing);
        expect(find.text('#0003'), findsNothing);

        // The live one is served: it leaves too, and the banner goes.
        MyOrders.instance.seedForTest([
          order('cook-0001', OrderStatus.finished),
          order('done-0002', OrderStatus.finished),
          order('gone-0003', OrderStatus.cancelled),
        ]);
        await tester.pump();
        expect(find.text('Đơn của bạn'), findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('no snackbar on the first pass; one snackbar per change of '
          'a MyOrders order', (tester) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([
          order('cook-0001', OrderStatus.preparing),
        ]);
        await pumpPage(tester, state);
        expect(find.byType(SnackBar), findsNothing);

        MyOrders.instance.seedForTest([
          order('cook-0001', OrderStatus.finished),
        ]);
        await tester.pump();
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text('Đơn #0001: Đã phục vụ'), findsOneWidget);

        // The same status again says nothing more.
        MyOrders.instance.seedForTest([
          order('cook-0001', OrderStatus.finished),
        ]);
        await tester.pump();
        expect(find.byType(SnackBar), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('a cash order waiting for confirmation is listed '
          'with the plain label and opens nothing', (tester) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([
          order(
            'cash-0006',
            OrderStatus.awaiting_payment,
          ).copyWith(paymentMethod: PaymentMethod.cash),
        ]);
        await pumpPage(tester, state);
        expect(find.text('#0006'), findsOneWidget);
        expect(find.text('Chờ thanh toán'), findsOneWidget);

        await tester.tap(find.text('#0006'));
        await tester.pumpAndSettle();
        expect(find.byType(PaymentQrPage), findsNothing);
        expect(find.text('Chuyển sang tiền mặt'), findsNothing);
      });

      testWidgets('staff confirming the cash shows the new status once', (
        tester,
      ) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([
          order('cash-0006', OrderStatus.awaiting_payment),
        ]);
        await pumpPage(tester, state);

        MyOrders.instance.seedForTest([
          order('cash-0006', OrderStatus.preparing),
        ]);
        await tester.pump();
        expect(find.text('Đơn #0006: Đang chuẩn bị'), findsOneWidget);
        expect(find.text('#0006'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
      });

      group('the shop changes the payment method', () {
        const toTransfer =
            'Đơn #0007: quán đã đổi sang chuyển khoản, vui lòng thanh toán';
        const toCash = 'Đơn #0007: quán đã đổi sang tiền mặt';

        Order paidBy(
          PaymentMethod method, [
          OrderStatus status = OrderStatus.awaiting_payment,
        ]) => order('swap-0007', status).copyWith(paymentMethod: method);

        Future<void> show(WidgetTester tester, Order first) async {
          final state = stateWith(() => ok(mixedMenu()));
          await state.load();
          MyOrders.instance.seedForTest([first]);
          await pumpPage(tester, state, width: 360);
        }

        Future<void> arrives(WidgetTester tester, Order next) async {
          MyOrders.instance.seedForTest([next]);
          await tester.pumpAndSettle();
        }

        Future<void> snackbarGoes(WidgetTester tester) async {
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          expect(find.byType(SnackBar), findsNothing);
        }

        testWidgets('cash to transfer: the row becomes tappable and opens the '
            'static page; one snackbar', (tester) async {
          await show(tester, paidBy(PaymentMethod.cash));
          expect(find.byType(SnackBar), findsNothing);
          await tester.tap(find.text('#0007'));
          await tester.pumpAndSettle();
          expect(find.byType(StaticQrPaymentPage), findsNothing);

          await arrives(tester, paidBy(PaymentMethod.bank_transfer_static));
          expect(find.text(toTransfer), findsOneWidget);
          expect(find.text('Chờ thanh toán'), findsOneWidget);
          await snackbarGoes(tester);

          // The same event again says nothing more.
          await arrives(tester, paidBy(PaymentMethod.bank_transfer_static));
          expect(find.byType(SnackBar), findsNothing);

          await tester.tap(find.text('#0007'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(StaticQrPaymentPage), findsOneWidget);
          await goBack(tester);
          await tester.pumpAndSettle();
        });

        for (final from in [
          PaymentMethod.bank_transfer_static,
          PaymentMethod.bank_transfer,
        ]) {
          testWidgets('${from.name} to cash: one snackbar, and the row is '
              'plain again', (tester) async {
            await show(tester, paidBy(from));
            await arrives(tester, paidBy(PaymentMethod.cash));
            expect(find.text(toCash), findsOneWidget);
            await snackbarGoes(tester);

            await arrives(tester, paidBy(PaymentMethod.cash));
            expect(find.byType(SnackBar), findsNothing);
            await tester.tap(find.text('#0007'));
            await tester.pumpAndSettle();
            expect(find.byType(StaticQrPaymentPage), findsNothing);
            expect(find.byType(PaymentQrPage), findsNothing);
          });
        }

        testWidgets('a method and status change together shows only the '
            'status', (tester) async {
          await show(tester, paidBy(PaymentMethod.bank_transfer_static));
          await arrives(
            tester,
            paidBy(PaymentMethod.cash, OrderStatus.preparing),
          );
          expect(find.text('Đơn #0007: Đang chuẩn bị'), findsOneWidget);
          expect(find.text(toCash), findsNothing);
          await snackbarGoes(tester);
        });

        testWidgets('a missed switch on an order already past payment does '
            'not ask to pay', (tester) async {
          await show(tester, paidBy(PaymentMethod.cash, OrderStatus.preparing));
          await arrives(
            tester,
            paidBy(PaymentMethod.bank_transfer_static, OrderStatus.preparing),
          );
          expect(find.byType(SnackBar), findsNothing);
        });

        testWidgets('the customer\'s own switch to cash is not blamed on the '
            'shop', (tester) async {
          await show(tester, paidBy(PaymentMethod.bank_transfer_static));
          addTearDown(() => MyOrders.instance.setApiForTest(OrderApiClient()));
          MyOrders.instance.setApiForTest(
            OrderApiClient(
              client: MockClient(
                (_) async => ok(paidBy(PaymentMethod.cash).toJson()),
              ),
            ),
          );
          await tester.runAsync(
            () => MyOrders.instance.switchToCash('swap-0007'),
          );
          await tester.pumpAndSettle();
          expect(
            MyOrders.instance.orders.single.paymentMethod,
            PaymentMethod.cash,
          );
          expect(find.byType(SnackBar), findsNothing);
        });
      });

      testWidgets('a cash order staff marked paid: the paid label, one '
          'snackbar, opens nothing, leaves when finished', (tester) async {
        final state = stateWith(() => ok(mixedMenu()));
        await state.load();
        MyOrders.instance.seedForTest([
          order('cash-0008', OrderStatus.preparing),
        ]);
        await pumpPage(tester, state);

        MyOrders.instance.seedForTest([order('cash-0008', OrderStatus.paid)]);
        await tester.pumpAndSettle();
        expect(find.text('Đơn #0008: Đã thanh toán'), findsOneWidget);
        expect(find.text('Đã thanh toán'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        MyOrders.instance.seedForTest([order('cash-0008', OrderStatus.paid)]);
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);

        await tester.tap(find.text('#0008'));
        await tester.pumpAndSettle();
        expect(find.byType(StaticQrPaymentPage), findsNothing);
        expect(find.byType(PaymentQrPage), findsNothing);

        MyOrders.instance.seedForTest([
          order('cash-0008', OrderStatus.finished),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('#0008'), findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });

      group('transfer orders', () {
        Order transfer(
          String id,
          OrderStatus status, {
          required Duration dueIn,
          bool withDue = true,
        }) => Order(
          id: id,
          customerName: 'An',
          items: [OrderItem(name: 'Xôi thịt', quantity: 1, price: 25000)],
          status: status,
          placedAt: DateTime(2026, 11, 12, 8, 30),
          paymentMethod: PaymentMethod.bank_transfer,
          paymentDueAt: withDue ? DateTime.now().toUtc().add(dueIn) : null,
        );

        Future<void> show(WidgetTester tester, List<Order> orders) async {
          final state = stateWith(() => ok(mixedMenu()));
          await state.load();
          MyOrders.instance.seedForTest(orders);
          await pumpPage(tester, state, width: 360);
        }

        testWidgets('an awaiting order opens the payment page on tap', (
          tester,
        ) async {
          await show(tester, [
            transfer(
              'wait-0001',
              OrderStatus.awaiting_payment,
              dueIn: const Duration(minutes: 5),
            ),
          ]);
          expect(find.text('Đơn của bạn'), findsOneWidget);
          expect(find.text('Chờ thanh toán'), findsOneWidget);

          await tester.tap(find.text('#0001'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(PaymentQrPage), findsOneWidget);
          expect(find.text('Chuyển sang tiền mặt'), findsOneWidget);
          // Leave before the page's one-second timer matters.
          await goBack(tester);
          await tester.pumpAndSettle();
        });

        testWidgets('a no-amount (static) order waiting for payment opens the '
            'static page; a finished one is not listed', (tester) async {
          Order static(String id, OrderStatus status) => Order(
            id: id,
            customerName: 'An',
            items: [OrderItem(name: 'Xôi thịt', quantity: 1, price: 25000)],
            status: status,
            placedAt: DateTime(2026, 11, 12, 8, 30),
            paymentMethod: PaymentMethod.bank_transfer_static,
          );
          await show(tester, [
            static('stat-0011', OrderStatus.awaiting_payment),
            static('done-0012', OrderStatus.finished),
          ]);
          expect(find.text('#0011'), findsOneWidget);
          expect(find.text('#0012'), findsNothing);

          await tester.tap(find.text('#0011'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(StaticQrPaymentPage), findsOneWidget);
          expect(find.byType(PaymentQrPage), findsNothing);
          await goBack(tester);
          await tester.pumpAndSettle();
        });

        testWidgets('an order expired within 15 minutes is listed and asks', (
          tester,
        ) async {
          // Cancelled 6 minutes ago: its deadline was 6 minutes ago.
          await show(tester, [
            transfer(
              'late-0002',
              OrderStatus.cancelled,
              dueIn: const Duration(minutes: -6),
            ),
          ]);
          expect(find.text('Đơn của bạn'), findsOneWidget);
          expect(find.text('Hết hạn thanh toán'), findsOneWidget);

          await tester.tap(find.text('#0002'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.text('Tạo mã QR mới'), findsOneWidget);
          await goBack(tester);
          await tester.pumpAndSettle();
        });

        testWidgets('past 15 minutes, staff-cancelled and finished stay off', (
          tester,
        ) async {
          await show(tester, [
            transfer(
              'old-0003',
              OrderStatus.cancelled,
              dueIn: const Duration(minutes: -16),
            ),
            transfer(
              'staff-0004',
              OrderStatus.cancelled,
              dueIn: Duration.zero,
              withDue: false,
            ),
            transfer(
              'done-0005',
              OrderStatus.finished,
              dueIn: const Duration(minutes: -30),
            ),
          ]);
          expect(find.text('Đơn của bạn'), findsNothing);
        });
      });
    });

    testWidgets('each tab keeps its scroll position', (tester) async {
      final menu = [
        for (var i = 0; i < 30; i++)
          {
            'id': 'food-$i',
            'name': 'Món $i',
            'description': '',
            'price': 25000.0,
            'category': 'food',
            'allowToppings': true,
          },
        ...mixedMenu(),
      ];
      final state = stateWith(() => ok(menu));
      await state.load();
      await pumpPage(tester, state, width: 360);

      ScrollPosition tabScroll() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;

      tabScroll().jumpTo(600);
      await tester.pumpAndSettle();
      expect(tabScroll().pixels, 600);

      await openTab(tester, 'Đồ uống');
      expect(tabScroll().pixels, 0, reason: 'other tabs start at the top');
      await openTab(tester, 'Đồ ăn');

      expect(tabScroll().pixels, 600);
    });
  });

  group('grid layout', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('2 columns at 360 px, no overflow (text x$scale)', (
        tester,
      ) async {
        final state = stateWith(() => ok(menuJson()));
        await state.load();

        await pumpPage(tester, state, width: 360, textScale: scale);

        final rows = addButtonRows(tester);
        expect(rows.length, greaterThanOrEqualTo(2));
        expect(rows[0], rows[1], reason: 'first two tiles share a row');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a 60-character name at text x2.0 still fits at 360 px', (
      tester,
    ) async {
      final long = menuJson()
        ..[0] = {
          ...menuJson()[0],
          'name': 'Extra Large Double Cheese Bacon Burger With Everything On',
        };
      final state = stateWith(() => ok(long));
      await state.load();

      await pumpPage(tester, state, width: 360, textScale: 2.0);

      expect(tester.takeException(), isNull);
      expect(find.byType(AddItemButton), findsWidgets);
    });

    testWidgets('a long VND price at text x2.0 still fits at 360 px', (
      tester,
    ) async {
      final pricey = menuJson()..[0] = {...menuJson()[0], 'price': 1250000.0};
      final state = stateWith(() => ok(pricey));
      await state.load();

      await pumpPage(tester, state, width: 360, textScale: 2.0);

      expect(tester.takeException(), isNull);
      expect(find.text('1.250.000 VNĐ'), findsOneWidget);
    });

    testWidgets('more columns at 1000 px than at 360 px', (tester) async {
      final state = stateWith(() => ok(menuJson()));
      await state.load();

      await pumpPage(tester, state, width: 360);
      final narrow = addButtonRows(tester)
          .where((dy) => dy == addButtonRows(tester).first)
          .length;

      await pumpPage(tester, state, width: 1000);
      final wide = addButtonRows(tester)
          .where((dy) => dy == addButtonRows(tester).first)
          .length;

      expect(narrow, 2);
      expect(wide, greaterThan(narrow));
    });
  });

  group('tile height', () {
    const short = 'Xôi';
    const twoLines = 'Mì tôm trứng chần với hai miếng xúc xích';
    const cut =
        'Xôi thịt với trứng ốp, trứng rán, xúc xích, lạp xưởng, ruốc '
        'và thật nhiều hành phi giòn cho người rất đói';
    List<Map<String, Object?>> dishes() => [
      for (final (name, sold) in [
        (short, false),
        (twoLines, false),
        (cut, false),
        ('Chả', true),
      ])
        {
          'id': 'id-$name',
          'name': name,
          'description': '',
          'price': name == cut ? 1000000 : 25000,
          'category': 'food',
          'available': !sold,
          'image': name == short ? 'xoi.webp' : null,
        },
    ];

    Finder cardOf(String name) =>
        find.ancestor(of: find.text(name), matching: find.byType(Card));
    Rect plusOf(WidgetTester tester, String name) => tester.getRect(
      find.descendant(of: cardOf(name), matching: find.byType(AddItemButton)),
    );

    /// The picture, or the block drawn instead: from the card's top edge to
    /// its own bottom.
    Rect pictureOf(WidgetTester tester, String name) => tester.getRect(
      find
          .ancestor(
            of: find.descendant(
              of: cardOf(name),
              matching: find.byIcon(Icons.restaurant),
            ),
            matching: find.byType(ColoredBox),
          )
          .first,
    );

    for (final (width, scale) in [
      (360.0, 1.0),
      (360.0, 1.3),
      (360.0, 2.0),
      (360.0, 3.0),
      (1000.0, 1.0),
      (1000.0, 1.3),
      (1000.0, 2.0),
    ]) {
      testWidgets('one photo size, at most one free line, no overflow '
          '(${width.toInt()} px, text x$scale)', (tester) async {
        final state = stateWith(() => ok(dishes()));
        await state.load();
        await pumpPage(tester, state, width: width, textScale: scale);
        tester.view.physicalSize = Size(width, 1600); // every tile on screen
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final names = [short, twoLines, cut, 'Chả'];
        final heights = {
          for (final n in names) tester.getSize(cardOf(n)).height,
        };
        expect(heights, hasLength(1));
        if (scale == 1.0) expect(heights.single, lessThan(225));

        // Every photo is equally high (owner, 2027-01-01), so a one-line name
        // leaves exactly its second line free, above the price.
        final style = tester.widget<Text>(find.text(short)).style!;
        final line = style.fontSize! * style.height! * scale;
        // At very large text the tile keeps a whole line for the price, which
        // shrinks to fit its width and may need less than that.
        final priceSlack = line > 48 ? line - 48 : 0;
        for (final n in names) {
          final text = tester.getRect(find.text(n));
          final free = 2 * line - text.height;
          final gap = plusOf(tester, n).top - text.bottom;
          expect(gap - free, inInclusiveRange(0, 8 + priceSlack), reason: n);
          expect(pictureOf(tester, n).height, 96, reason: n);
        }
        // Prices line up across the row.
        expect(plusOf(tester, short).top, plusOf(tester, twoLines).top);
        final label = tester.getRect(find.text('Hết hàng'));
        final picture = pictureOf(tester, 'Chả');
        expect(label.top, greaterThanOrEqualTo(picture.top));
        expect(label.bottom, lessThanOrEqualTo(picture.bottom));
      });
    }

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('the whole sold-out label shows, in every language '
          '(360 px, text x$scale)', (tester) async {
        for (final locale in AppLocalizations.supportedLocales) {
          final state = stateWith(() => ok([dishes().last]));
          await state.load();
          await pumpPage(
            tester,
            state,
            width: 360,
            textScale: scale,
            locale: locale,
          );
          await tester.pumpAndSettle();
          final label = find.text(
            lookupAppLocalizations(locale).customerSoldOut,
          );
          final text = tester.renderObject<RenderParagraph>(
            find.descendant(of: label, matching: find.byType(RichText)),
          );
          expect(text.didExceedMaxLines, isFalse, reason: '$locale');
          final drawn = tester.getRect(label);
          final tile = tester.getRect(cardOf('Chả'));
          expect(drawn.left, greaterThan(tile.left), reason: '$locale');
          expect(drawn.right, lessThan(tile.right), reason: '$locale');
        }
      });
    }

    testWidgets('a new text size changes the height of a shown page', (
      tester,
    ) async {
      final state = stateWith(() => ok(dishes()));
      await state.load();
      await pumpPage(tester, state, width: 360);
      await tester.pumpAndSettle();
      final before = tester.getSize(cardOf(short)).height;
      await pumpPage(tester, state, width: 360, textScale: 2);
      await tester.pumpAndSettle();
      expect(tester.getSize(cardOf(short)).height, greaterThan(before + 30));
      expect(tester.takeException(), isNull);
    });
  });

  group('cart refresh after a menu reload', () {
    testWidgets('cart lines take the new price; removed items leave', (
      tester,
    ) async {
      var body = menuJson();
      final state = stateWith(() => ok(body));
      await state.load();
      await pumpPage(tester, state, width: 1000);

      // Put a burger (9.50) and fries in the cart.
      await tester.tap(find.byType(AddItemButton).at(0));
      await tester.tap(find.byType(AddItemButton).at(3));
      await tester.pumpAndSettle();

      // The owner raises the burger price and removes fries; the menu reloads.
      body = menuJson(burgerPrice: 27000)
        ..removeWhere((item) => item['id'] == 'fries');
      // Not runAsync: the snackbar's timer must live on the test's fake
      // clock, or it fires after the test has torn the page down.
      unawaited(state.load());
      await tester.pumpAndSettle();

      final cart = Cart.instance.lines;
      expect(cart.keys.map((l) => l.item.id), ['burger']);
      expect(cart.keys.single.item.price, 27000);
      expect(cart.values.single, 1);
      expect(
        find.text(
          'Giá của 1 món trong giỏ hàng đã thay đổi. '
          '1 món không còn trong thực đơn và đã bị xóa khỏi giỏ hàng.',
        ),
        findsOneWidget,
      );
    });
  });

  group('tile pictures', () {
    /// Gives the test environment's network error (it answers every request
    /// with an error, at once) about 100 ms of real time to reach the
    /// pictures. A fixed wait: with `frameBuilder` the placeholder also shows
    /// while loading, so there is no visible signal to poll for. The
    /// failed-load test is still not vacuous: without `errorBuilder` the
    /// error arrives within this wait and replaces the placeholder.
    Future<void> settleImages(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Map<String, Object?> food(String id, String name, String? image) => {
      'id': id,
      'name': name,
      'description': '',
      'price': 25000.0,
      'category': 'food',
      'allowToppings': true,
      'image': image,
    };

    Finder cardOf(String name) =>
        find.ancestor(of: find.text(name), matching: find.byType(Card));

    testWidgets('no picture: the placeholder, and no Image widget', (
      tester,
    ) async {
      final state = stateWith(() => ok([food('xoi-thit', 'Xôi thịt', null)]));
      await state.load();
      await pumpPage(tester, state);

      expect(find.byType(Image), findsNothing);
      expect(
        find.descendant(
          of: cardOf('Xôi thịt'),
          matching: find.byIcon(Icons.restaurant),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a picture loads from /api/images/<name>; a failed load '
        'shows the placeholder at the same size', (tester) async {
      final state = stateWith(
        () => ok([
          food('xoi-thit', 'Xôi thịt', 'xoi-thit.webp'),
          food('xoi-ruoc', 'Xôi ruốc', null),
        ]),
      );
      await state.load();
      await pumpPage(tester, state);

      final image = tester.widget<Image>(find.byType(Image));
      final provider = image.image as ResizeImage;
      expect(
        (provider.imageProvider as NetworkImage).url,
        '/api/images/xoi-thit.webp',
      );
      expect(provider.width, isNotNull, reason: 'decoded at a capped width');
      expect(image.semanticLabel, 'Xôi thịt');
      expect(image.fit, BoxFit.cover);

      // The test environment answers every network request with an error,
      // so this is the errorBuilder path (a missing file, or offline).
      await settleImages(tester);

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: cardOf('Xôi thịt'),
          matching: find.byIcon(Icons.restaurant),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(cardOf('Xôi thịt')),
        tester.getSize(cardOf('Xôi ruốc')),
      );
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('a mixed grid fits at 360 px, 2 per row (text x$scale)', (
        tester,
      ) async {
        final state = stateWith(
          () => ok([
            food('a', 'Xôi thịt', 'xoi-thit.webp'),
            food('b', 'Xôi ruốc', null),
            food('c', 'Mì tôm bò', 'mi-tom-bo.jpg'),
            food('d', 'Mì tôm trứng', null),
          ]),
        );
        await state.load();
        await pumpPage(tester, state, width: 360, textScale: scale);
        await settleImages(tester);

        expect(tester.takeException(), isNull);
        final rows = addButtonRows(tester);
        expect(rows[0], rows[1], reason: '2 columns at 360 px');
        expect(rows[2], greaterThan(rows[0]));
      });
    }
  });

  group('tile redesign', () {
    Map<String, Object?> food(String id, String name, String description) => {
      'id': id,
      'name': name,
      'description': description,
      'price': 25000.0,
      'category': 'food',
      'allowToppings': false,
    };

    testWidgets('a tile shows name, price and a "+" - no description', (
      tester,
    ) async {
      final state = stateWith(
        () => ok([food('xoi-thit', 'Xôi thịt', 'Thịt kho, hành phi')]),
      );
      await state.load();
      await pumpPage(tester, state);

      expect(find.text('Xôi thịt'), findsOneWidget);
      expect(find.text('25.000 VNĐ'), findsOneWidget);
      expect(find.byTooltip('Thêm Xôi thịt'), findsOneWidget);
      expect(find.text('Thịt kho, hành phi'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Thêm'), findsNothing);
    });

    testWidgets('the "+" tap target is at least 48 x 48', (tester) async {
      final state = stateWith(() => ok([food('a', 'Xôi thịt', '')]));
      await state.load();
      await pumpPage(tester, state);

      final size = tester.getSize(find.byType(AddItemButton));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('the "+" on a direct-add item adds it and shows the SnackBar', (
      tester,
    ) async {
      final state = stateWith(() => ok([food('a', 'Xôi thịt', '')]));
      await state.load();
      await pumpPage(tester, state);

      await tester.tap(find.byTooltip('Thêm Xôi thịt'));
      await tester.pump();

      expect(Cart.instance.lines.keys.single.item.id, 'a');
      expect(find.text('Đã thêm Xôi thịt'), findsOneWidget);
    });

    testWidgets('AddItemButton with onPressed null is disabled', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        l10nApp(
          home: Scaffold(
            body: Row(
              children: [
                const AddItemButton(tooltip: 'Thêm hết hàng', onPressed: null),
                AddItemButton(tooltip: 'Thêm được', onPressed: () => taps++),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('Thêm hết hàng'), warnIfMissed: false);
      await tester.tap(find.byTooltip('Thêm được'));
      await tester.pump();

      expect(taps, 1);
      final disabled = tester.widget<IconButton>(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Thêm hết hàng',
        ),
      );
      expect(disabled.onPressed, isNull);
      expect(find.byTooltip('Thêm hết hàng'), findsOneWidget);
    });
  });

  group('cart button', () {
    List<Map<String, Object?>> foods(int n) => [
      for (var i = 0; i < n; i++)
        {
          'id': 'f$i',
          'name': 'Món $i',
          'description': '',
          'price': 25000.0,
          'category': 'food',
          'allowToppings': false,
        },
    ];

    final cartButton = find.byTooltip('Giỏ hàng');
    final globe = find.byIcon(Icons.language);

    Finder badgeText() =>
        find.descendant(of: cartButton, matching: find.byType(Text));

    /// The white pill of the count, not just its digits.
    Rect badgeRect(WidgetTester tester) => tester.getRect(
      find.ancestor(of: badgeText(), matching: find.byType(DecoratedBox)).first,
    );

    testWidgets('one round cart button in the top bar, right of the globe', (
      tester,
    ) async {
      final state = stateWith(() => ok(foods(2)));
      await state.load();
      await pumpPage(tester, state, width: 360);

      expect(cartButton, findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: cartButton),
        findsOneWidget,
      );
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(
        tester.getRect(cartButton).left,
        greaterThanOrEqualTo(tester.getRect(globe).right),
      );
      final button = find.ancestor(
        of: find.byIcon(Icons.shopping_cart),
        matching: find.byType(IconButton),
      );
      final size = tester.getSize(button);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      // Just inside the 48 px area, outside the 40 px circle.
      await tester.tapAt(tester.getCenter(button) + const Offset(0, 23));
      await tester.pumpAndSettle();
      expect(find.text('Giỏ hàng của bạn'), findsOneWidget);
    });

    testWidgets('white cart on red, white count with red digits', (
      tester,
    ) async {
      final state = stateWith(() => ok(foods(1)));
      await state.load();
      await pumpPage(tester, state);
      await tester.tap(find.byTooltip('Thêm Món 0'));
      await tester.pump();

      const red = Color(0xFF7E1109);
      final icon = tester.element(find.byIcon(Icons.shopping_cart));
      expect(IconTheme.of(icon).color, Colors.white);
      final circle = tester.widget<Material>(
        find
            .ancestor(
              of: find.byIcon(Icons.shopping_cart),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(circle.color, red);
      final badge = tester.widget<Badge>(find.byType(Badge));
      expect((badge.backgroundColor, badge.textColor), (Colors.white, red));
    });

    for (final scale in [1.0, 2.0]) {
      for (final count in [1, 28, 100]) {
        testWidgets('the count $count is fully visible (text x$scale)', (
          tester,
        ) async {
          // The real font: the test font's digits are nearly twice as wide.
          await tester.runAsync(
            () => (FontLoader(
              'Roboto',
            )..addFont(rootBundle.load('fonts/Roboto-Bold.ttf'))).load(),
          );
          final state = stateWith(() => ok(foods(1)));
          await state.load();
          await pumpPage(tester, state, width: 360, textScale: scale);
          for (var i = 0; i < count; i++) {
            Cart.instance.add(state.items.single);
          }
          await tester.pump();

          final badge = badgeRect(tester);
          final bar = tester.getRect(find.byType(AppBar));
          expect(tester.widget<Text>(badgeText()).data, '$count');
          expect(bar.expandToInclude(badge), bar, reason: '$badge in $bar');
          expect(badge.overlaps(tester.getRect(globe)), isFalse);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('the longest titles leave room for both buttons', (
      tester,
    ) async {
      for (final locale in AppLocalizations.supportedLocales) {
        final state = stateWith(() => ok(foods(1)));
        await state.load();
        await pumpPage(tester, state, width: 360, textScale: 2, locale: locale);
        while (Cart.instance.itemCount < 100) {
          Cart.instance.add(state.items.single);
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$locale');
        expect(find.byIcon(Icons.shopping_cart), findsOneWidget);
      }
    });

    testWidgets('scrolling the menu does not move the button', (tester) async {
      final state = stateWith(() => ok(foods(12)));
      await state.load();
      await pumpPage(tester, state, width: 360);
      final before = tester.getRect(cartButton);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(tester.getRect(cartButton), before);
    });

    testWidgets('screen readers: one button with name and count, after the '
        'globe', (tester) async {
      final state = stateWith(() => ok(foods(1)));
      await state.load();
      await pumpPage(tester, state, width: 360);
      await tester.tap(find.byTooltip('Thêm Món 0'));
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.byIcon(Icons.shopping_cart));
      expect(
        node,
        isSemantics(isButton: true, label: '1', tooltip: 'Giỏ hàng'),
      );
      final order = tester.semantics
          .simulatedAccessibilityTraversal()
          .map((n) => n.id)
          .toList();
      expect(
        order.indexOf(node.id),
        greaterThan(order.indexOf(tester.getSemantics(globe).id)),
      );
    });

    testWidgets('the badge is hidden when empty and counts items live', (
      tester,
    ) async {
      final state = stateWith(() => ok(foods(2)));
      await state.load();
      await pumpPage(tester, state);
      expect(badgeText(), findsNothing);

      await tester.tap(find.byTooltip('Thêm Món 0'));
      await tester.pump();
      expect(tester.widget<Text>(badgeText()).data, '1');

      await tester.tap(find.byTooltip('Thêm Món 0'));
      await tester.tap(find.byTooltip('Thêm Món 1'));
      await tester.pump();
      expect(tester.widget<Text>(badgeText()).data, '3');
    });

    testWidgets('the button opens the cart; back keeps the chosen tab', (
      tester,
    ) async {
      final state = stateWith(
        () => ok([
          ...foods(1),
          {
            'id': 'tra-da',
            'name': 'Trà đá',
            'description': '',
            'price': 4000.0,
            'category': 'drink',
            'allowToppings': false,
          },
        ]),
      );
      await state.load();
      await pumpPage(tester, state);
      await tester.tap(find.widgetWithText(Tab, 'Đồ uống'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Giỏ hàng'));
      await tester.pumpAndSettle();
      expect(find.text('Giỏ hàng của bạn'), findsOneWidget);

      await goBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Trà đá'), findsOneWidget);
    });

    Future<void> toEnd(WidgetTester tester) async {
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -3000),
        5000,
      );
      await tester.pumpAndSettle();
    }

    Finder tileOf(String name) => find.ancestor(
      of: find.byTooltip('Thêm $name'),
      matching: find.byType(Card),
    );

    for (final scale in [1.0, 1.3, 2.0]) {
      for (final filled in [false, true]) {
        final cart = filled ? 'filled' : 'empty';
        testWidgets('at 360 px (text x$scale, cart $cart) the last tile '
            'scrolls into view and its "+" works', (tester) async {
          final state = stateWith(() => ok(foods(9)));
          await state.load();
          await pumpPage(tester, state, width: 360, textScale: scale);
          if (filled) Cart.instance.add(state.items.first);
          await tester.pumpAndSettle();
          await toEnd(tester);
          expect(tester.takeException(), isNull);

          final last = find.byTooltip('Thêm Món 8');
          final bottom = filled
              ? tester.getRect(find.byType(OrderSummaryBar)).top
              : 900;
          expect(
            tester.getRect(tileOf('Món 8')).bottom,
            lessThanOrEqualTo(bottom),
          );
          await tester.tap(last);
          await tester.pump();
          expect(Cart.instance.lines.keys.last.item.id, 'f8');
          expect(tester.takeException(), isNull);
          // Still 2 columns: some row holds exactly two "+" buttons.
          final rows = addButtonRows(tester);
          expect(
            rows.any((y) => rows.where((r) => r == y).length == 2),
            isTrue,
          );
        });
      }
    }

    for (final filled in [false, true]) {
      testWidgets('a second tap on the last "+" works while the "Added" '
          'message shows (cart ${filled ? 'filled' : 'empty'})', (
        tester,
      ) async {
        final state = stateWith(() => ok(foods(9)));
        await state.load();
        await pumpPage(tester, state, width: 360);
        if (filled) Cart.instance.add(state.items.first);
        await tester.pumpAndSettle();
        await toEnd(tester);
        final last = find.byTooltip('Thêm Món 8');
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(find.text('Đã thêm Món 8'), findsOneWidget);
        await tester.tap(last);
        await tester.pump();
        expect(Cart.instance.lines.values.last, 2);
      });
    }

    testWidgets('two activations of the button open one cart page', (
      tester,
    ) async {
      final state = stateWith(() => ok(foods(1)));
      await state.load();
      await pumpPage(tester, state, width: 360);
      final press = tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.shopping_cart),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!;
      press();
      press();
      await tester.pumpAndSettle();
      await goBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Giỏ hàng của bạn'), findsNothing);
    });

    testWidgets('the last tile and the summary stay above the iPhone home '
        'bar', (tester) async {
      tester.view.padding = const FakeViewPadding(bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      final state = stateWith(() => ok(foods(9)));
      await state.load();
      await pumpPage(tester, state, width: 360);
      await toEnd(tester);
      expect(tester.getRect(tileOf('Món 8')).bottom, lessThanOrEqualTo(866));

      Cart.instance.add(state.items.first);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Tổng cộng: 25.000 VNĐ')).bottom,
        lessThanOrEqualTo(866),
      );
      expect(tester.getRect(find.byType(OrderSummaryBar)).bottom, 900);
      // The home bar's space isn't added a second time above the summary.
      await toEnd(tester);
      expect(
        tester.getRect(find.byType(OrderSummaryBar)).top -
            tester.getRect(tileOf('Món 8')).bottom,
        lessThan(16 + 56 + 10),
      );
    });

    testWidgets('the "Added" SnackBar does not cover the cart button', (
      tester,
    ) async {
      final state = stateWith(() => ok(foods(1)));
      await state.load();
      await pumpPage(tester, state, width: 360);

      final before = tester.getRect(cartButton);
      await tester.tap(find.byTooltip('Thêm Món 0'));
      await tester.pumpAndSettle();

      final snack = tester.getRect(find.byType(SnackBar));
      expect(find.text('Đã thêm Món 0'), findsOneWidget);
      expect(tester.getRect(cartButton), before);
      expect(snack.overlaps(before), isFalse);
    });
  });
}
