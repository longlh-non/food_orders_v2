import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/customer/widgets/cart_lines.dart';
import 'package:food_orders/customer/widgets/order_panel.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/models/menu_item.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/l10n_app.dart';

// The current order at the bottom of the menu, and the panel it slides up.

Map<String, Object?> dish(
  String id,
  String name,
  num price, {
  String category = 'food',
}) => {
  'id': id,
  'name': name,
  'description': '',
  'price': price,
  'category': category,
  'allowToppings': category == 'food',
  'image': null,
  'available': true,
};

/// What the menu server answers; tests change it and reload.
var items = <Map<String, Object?>>[];
const toppings = [
  {'id': 'cha', 'name': 'Thêm chả', 'price': 10000},
  {'id': 'thit', 'name': 'Thêm thịt', 'price': 15000},
];

void main() {
  late MenuState menu;

  final bar = find.byType(OrderSummaryBar);
  final panel = find.byType(BottomSheet);
  Finder inPanel(Finder f) => find.descendant(of: panel, matching: f);
  final pay = inPanel(find.byType(FilledButton));

  setUp(() async {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
    items = [
      dish('xoi', 'Xôi thịt', 25000),
      dish('tra', 'Trà đá', 5000, category: 'drink'),
      for (var i = 0; i < 10; i++) dish('m$i', 'Món dài số $i', 30000),
    ];
    menu = MenuState(
      OrderApiClient(
        client: MockClient(
          (request) async => http.Response.bytes(
            utf8.encode(
              jsonEncode(
                request.url.path.endsWith('/toppings') ? toppings : items,
              ),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      ),
    );
    await menu.load();
  });
  tearDown(() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
  });

  MenuItem item(String id) => menu.items.firstWhere((i) => i.id == id);

  void addXoi({int times = 1, bool cha = true}) {
    for (var i = 0; i < times; i++) {
      Cart.instance.add(item('xoi'), toppings: [if (cha) menu.toppings.first]);
    }
  }

  void addTen() {
    for (var i = 0; i < 10; i++) {
      Cart.instance.add(item('m$i'), toppings: menu.toppings);
    }
  }

  Future<void> openMenu(
    WidgetTester tester, {
    double scale = 1,
    Locale locale = const Locale('vi'),
    Size size = const Size(360, 640),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      l10nApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: MenuPage(state: menu),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester) async {
    await tester.tap(bar);
    await tester.pumpAndSettle();
    expect(panel, findsOneWidget);
  }

  group('summary bar', () {
    testWidgets('hidden when empty; shows dishes, toppings and total, live', (
      tester,
    ) async {
      await openMenu(tester);
      expect(bar, findsNothing);

      addXoi(times: 2);
      Cart.instance.add(item('tra'));
      await tester.pump();
      expect(find.text('2× Xôi thịt (Thêm chả), 1× Trà đá'), findsOneWidget);
      expect(find.text('Tổng cộng: 75.000 VNĐ'), findsOneWidget);

      Cart.instance.changeToppings(Cart.instance.lines.keys.first, const []);
      await tester.pump();
      expect(find.text('2× Xôi thịt, 1× Trà đá'), findsOneWidget);
      expect(find.text('Tổng cộng: 55.000 VNĐ'), findsOneWidget);

      items.first['price'] = 26000;
      await menu.load();
      await tester.pump();
      expect(find.text('Tổng cộng: 57.000 VNĐ'), findsOneWidget);

      Cart.instance.clear();
      for (var i = 0; i < 2; i++) {
        Cart.instance.add(
          item('xoi'),
          toppings: [menu.toppings.first, menu.toppings.first],
        );
      }
      await tester.pump();
      expect(find.text('2× Xôi thịt (Thêm chả x2 (mỗi phần))'), findsOneWidget);

      Cart.instance.clear(); // what a placed order does
      await tester.pump();
      expect(bar, findsNothing);
    });

    testWidgets('appearing and going keeps the menu scrolled where it was', (
      tester,
    ) async {
      await openMenu(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      double offset() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .pixels;
      final before = offset();
      expect(before, greaterThan(0));
      addXoi();
      await tester.pump();
      expect(offset(), before);
      Cart.instance.clear();
      await tester.pump();
      expect(offset(), before);
    });

    testWidgets('screen readers: one button with the full list and the total', (
      tester,
    ) async {
      addTen();
      await openMenu(tester);
      final node = tester.getSemantics(bar);
      expect(node, isSemantics(isButton: true, hasTapAction: true));
      expect(node.label, contains('1× Món dài số 9 (Thêm chả, Thêm thịt)'));
      expect(node.label, contains('Tổng cộng: 550.000 VNĐ'));
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a long order: two lines at most, total visible, at most a '
          'third of the screen, in all languages (text x$scale)', (
        tester,
      ) async {
        addTen();
        for (final locale in AppLocalizations.supportedLocales) {
          await openMenu(tester, scale: scale, locale: locale);
          expect(tester.takeException(), isNull, reason: '$locale');
          final box = tester.getRect(bar);
          expect(box.height, lessThanOrEqualTo(640 / 3), reason: '$locale');
          final dishes = tester.widget<Text>(
            find.descendant(of: bar, matching: find.textContaining('1× Món')),
          );
          expect(dishes.maxLines, 2);
          final total = tester.getRect(
            find.descendant(of: bar, matching: find.textContaining('550.000')),
          );
          expect(box.expandToInclude(total), box, reason: '$locale');
        }
      });
    }

    testWidgets('a double tap opens one panel', (tester) async {
      addXoi();
      await openMenu(tester);
      // Called directly: Flutter itself ignores a second touch while a page
      // opens, but not a second Enter key or screen reader activation.
      final open = tester
          .widget<InkWell>(
            find.descendant(of: bar, matching: find.byType(InkWell)),
          )
          .onTap!;
      open();
      open();
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);
    });
  });

  group('panel', () {
    testWidgets('"Chỉnh sửa món ăn" instead of a pencil, only on a dish that '
        'takes toppings; it opens the dialog', (tester) async {
      addXoi();
      Cart.instance.add(item('tra'));
      await openMenu(tester);
      await openPanel(tester);
      expect(inPanel(find.byIcon(Icons.edit)), findsNothing);
      final change = inPanel(find.text('Chỉnh sửa món ăn'));
      expect(change, findsOneWidget);
      expect(
        find.ancestor(of: change, matching: find.byType(Card)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.ancestor(of: change, matching: find.byType(Card)),
          matching: find.text('Xôi thịt'),
        ),
        findsOneWidget,
      );
      await tester.tap(change);
      await tester.pumpAndSettle();
      expect(find.text('Sửa Xôi thịt'), findsOneWidget);
    });

    testWidgets('plus, minus and toppings change the order; every way of '
        'closing keeps it and the chosen tab', (tester) async {
      addXoi();
      await openMenu(tester);
      await tester.tap(find.widgetWithText(Tab, 'Đồ uống'));
      await tester.pumpAndSettle();

      await openPanel(tester);
      expect(inPanel(find.byType(CartLines)), findsOneWidget);
      await tester.tap(inPanel(find.byIcon(Icons.add)));
      await tester.pumpAndSettle();
      expect(inPanel(find.text('Tổng cộng: 70.000 VNĐ')), findsOneWidget);

      await tester.tap(inPanel(find.byType(ListTile)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tăng số lượng: Thêm thịt'));
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(inPanel(find.text('+ Thêm chả   + Thêm thịt')), findsOneWidget);
      expect(inPanel(find.text('Tổng cộng: 100.000 VNĐ')), findsOneWidget);

      // Outside tap.
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.text('2× Xôi thịt (Thêm chả, Thêm thịt)'), findsOneWidget);

      // Drag down.
      await openPanel(tester);
      await tester.tap(inPanel(find.byIcon(Icons.remove)));
      await tester.pumpAndSettle();
      await tester.fling(
        inPanel(find.text('Giỏ hàng của bạn')),
        const Offset(0, 400),
        2000,
      );
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.text('Tổng cộng: 50.000 VNĐ'), findsOneWidget);

      // Back.
      await openPanel(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.byTooltip('Thêm Trà đá'), findsOneWidget);
    });

    testWidgets('"Thanh toán" closes it and opens the cart page once, sends '
        'nothing; back shows the menu', (tester) async {
      final asked = <http.Request>[];
      MyOrders.instance.setApiForTest(
        OrderApiClient(
          client: MockClient((request) async {
            asked.add(request);
            return http.Response('', 500);
          }),
        ),
      );
      addXoi(times: 2);
      await openMenu(tester);
      await openPanel(tester);
      final press = tester.widget<FilledButton>(pay).onPressed!;
      press();
      press(); // twice, as above: must not close the menu page too
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.byType(CartPage, skipOffstage: false), findsOneWidget);
      expect(find.byType(CartLines), findsOneWidget);
      expect(find.text('Tổng cộng: 70.000 VNĐ'), findsOneWidget);
      expect(asked, isEmpty);

      await goBack(tester);
      await tester.pumpAndSettle();
      expect(find.byType(CartPage), findsNothing);
      expect(panel, findsNothing);
      expect(bar, findsOneWidget);
    });

    void expectEmptied(WidgetTester tester) {
      expect(tester.takeException(), isNull);
      expect(inPanel(find.text('Giỏ hàng trống.')), findsOneWidget);
      expect(tester.widget<FilledButton>(pay).onPressed, isNull);
    }

    testWidgets('the last dish removed: says so, stays open, button off', (
      tester,
    ) async {
      addXoi();
      await openMenu(tester);
      await openPanel(tester);
      await tester.tap(inPanel(find.byIcon(Icons.remove)));
      await tester.pumpAndSettle();
      expectEmptied(tester);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(bar, findsNothing);
    });

    testWidgets('a menu reload removes the dish while its topping dialog is '
        'open', (tester) async {
      addXoi();
      await openMenu(tester);
      await openPanel(tester);
      await tester.tap(inPanel(find.byType(ListTile)));
      await tester.pumpAndSettle();
      items.removeAt(0);
      await menu.load();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();
      expectEmptied(tester);
      expect(Cart.instance.isEmpty, isTrue);
    });

    testWidgets('one dish: only as tall as its content', (tester) async {
      addXoi();
      await openMenu(tester);
      await openPanel(tester);
      final one = tester.getSize(panel).height;
      expect(
        tester.getRect(panel).bottom - tester.getRect(pay).bottom,
        lessThan(24),
      );
      // It grows with the order, up to about 90% of the screen.
      addTen();
      await tester.pumpAndSettle();
      final eleven = tester.getSize(panel).height;
      expect(eleven, closeTo(640 * 0.9, 2));
      expect(one, lessThan(eleven - 100));
    });

    testWidgets('a phone on its side: everything can be reached', (
      tester,
    ) async {
      addTen();
      await openMenu(tester, size: const Size(640, 360));
      await openPanel(tester);
      await tester.ensureVisible(pay);
      await tester.pumpAndSettle();
      await tester.tap(pay);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(CartPage), findsOneWidget);
    });

    testWidgets('long order: only the dishes scroll', (tester) async {
      addTen();
      await openMenu(tester);
      await openPanel(tester);
      expect(tester.getRect(panel).top, greaterThanOrEqualTo(60));
      final before = tester.getRect(pay);
      expect(before.bottom, lessThanOrEqualTo(640));
      await tester.drag(
        inPanel(find.byType(SingleChildScrollView)),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(pay), before);
      expect(
        inPanel(find.textContaining('Món dài số 9')).hitTestable(),
        findsOneWidget,
      );
    });

    for (final scale in [1.0, 2.0]) {
      for (final ten in [false, true]) {
        testWidgets('fits in all languages (text x$scale, '
            '${ten ? 10 : 1} dishes)', (tester) async {
          for (final locale in AppLocalizations.supportedLocales) {
            Cart.instance.clear();
            ten ? addTen() : addXoi();
            await openMenu(tester, scale: scale, locale: locale);
            await openPanel(tester);
            expect(tester.takeException(), isNull, reason: '$locale');
            await tester.ensureVisible(inPanel(find.byIcon(Icons.remove)).last);
            await tester.pumpAndSettle();
            expect(
              inPanel(find.byIcon(Icons.remove)).last.hitTestable(),
              findsOneWidget,
            );
            await tester.ensureVisible(pay);
            await tester.pumpAndSettle();
            await tester.tap(pay);
            await tester.pumpAndSettle();
            expect(find.byType(CartPage), findsOneWidget, reason: '$locale');
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    }
  });
}
