import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/l10n_app.dart';

import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/money.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object> item(
  String id,
  String name,
  double price,
  String category, {
  bool allowToppings = false,
}) => {
  'id': id,
  'name': name,
  'description': '',
  'price': price,
  'category': category,
  'allowToppings': allowToppings,
};

final xoiThit = item(
  'xoi-thit',
  'Xôi thịt',
  25000,
  'food',
  allowToppings: true,
);
final xoiRuoc = item('xoi-ruoc', 'Xôi ruốc', 25000, 'food');
final traDa = item('tra-da', 'Trà đá', 4000, 'drink');
final boHuc = item('bo-huc', 'Bò húc', 20000, 'drink');
final trungNgaiCuu = item('trung-ngai-cuu', 'Trứng ngải cứu', 10000, 'snack');
final khoai = item('khoai', 'Khoai lang nướng', 15000, 'nibble');

const allToppings = [
  {'id': 'cha', 'name': 'Thêm chả', 'price': 10000},
  {'id': 'thit', 'name': 'Thêm thịt', 'price': 10000},
  {'id': 'trung', 'name': 'Thêm trứng tráng', 'price': 8000},
];

http.Response ok(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<MenuState> loadedState({
  List<Map<String, Object>>? menu,
  List<Object> toppings = allToppings,
}) async {
  final state = MenuState(
    OrderApiClient(
      client: MockClient(
        (request) async => request.url.path.endsWith('/toppings')
            ? ok(toppings)
            : ok(menu ?? [xoiThit, xoiRuoc, traDa, boHuc, trungNgaiCuu, khoai]),
      ),
    ),
  );
  await state.load();
  return state;
}

Future<void> pumpMenu(
  WidgetTester tester,
  MenuState state, {
  double width = 800,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    l10nApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: MenuPage(state: state),
    ),
  );
}

Finder get dialog => find.byType(AlertDialog);
Finder inDialog(String text) =>
    find.descendant(of: dialog, matching: find.text(text));

/// Taps the round "+" on the tile named [name] (on the open tab).
Future<void> tapTileAdd(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip('Thêm $name'));
  await tester.pumpAndSettle();
}

Future<void> tapInDialog(WidgetTester tester, String text) async {
  await tester.tap(inDialog(text));
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(Tab, label));
  await tester.pumpAndSettle();
}

bool isTicked(WidgetTester tester, String label) => tester
    .widget<CheckboxListTile>(
      find.ancestor(
        of: inDialog(label),
        matching: find.byType(CheckboxListTile),
      ),
    )
    .value!;

/// Each cart line as "name [topping ids] x quantity".
List<String> cartLines() => [
  for (final MapEntry(key: line, value: quantity)
      in Cart.instance.lines.entries)
    '${line.item.name} ${[for (final t in line.toppings) t.id]} x$quantity',
];

void main() {
  setUp(Cart.instance.clear);
  tearDown(Cart.instance.clear);

  testWidgets('Add on a food shows both lists, unticked, cart untouched', (
    tester,
  ) async {
    await pumpMenu(tester, await loadedState());

    await tapTileAdd(tester, 'Xôi thịt');

    expect(inDialog('Thêm Xôi thịt'), findsOneWidget);
    expect(inDialog('Topping'), findsOneWidget);
    expect(inDialog('Đồ uống'), findsOneWidget);
    for (final name in ['Thêm chả', 'Thêm thịt', 'Trà đá', 'Bò húc']) {
      expect(isTicked(tester, name), isFalse);
    }
    expect(Cart.instance.lines, isEmpty);
  });

  testWidgets('Add with nothing ticked adds one plain line', (tester) async {
    await pumpMenu(tester, await loadedState());

    await tapTileAdd(tester, 'Xôi thịt');
    await tapInDialog(tester, 'Thêm');

    expect(dialog, findsNothing);
    expect(cartLines(), ['Xôi thịt [] x1']);
    expect(find.text('Đã thêm Xôi thịt'), findsOneWidget);
  });

  testWidgets('several toppings and several drinks at once', (tester) async {
    await pumpMenu(tester, await loadedState());

    await tapTileAdd(tester, 'Xôi thịt');
    await tapInDialog(tester, 'Thêm chả');
    await tapInDialog(tester, 'Thêm trứng tráng');
    expect(inDialog('Xôi thịt: ${formatVnd(43000)}'), findsOneWidget);
    await tapInDialog(tester, 'Trà đá');
    await tester.ensureVisible(inDialog('Bò húc'));
    await tapInDialog(tester, 'Bò húc');
    await tapInDialog(tester, 'Thêm');

    expect(cartLines(), [
      'Xôi thịt [cha, trung] x1',
      'Trà đá [] x1',
      'Bò húc [] x1',
    ]);
    expect(find.text('Đã thêm Xôi thịt + Trà đá + Bò húc'), findsOneWidget);
  });

  testWidgets('unticking drops the choice', (tester) async {
    await pumpMenu(tester, await loadedState());

    await tapTileAdd(tester, 'Xôi thịt');
    await tapInDialog(tester, 'Thêm chả');
    await tapInDialog(tester, 'Thêm chả');
    await tapInDialog(tester, 'Thêm');

    expect(cartLines(), ['Xôi thịt [] x1']);
  });

  group('dismissing adds nothing', () {
    for (final (how, dismiss)
        in <(String, Future<void> Function(WidgetTester))>[
          ('Cancel', (t) => tapInDialog(t, 'Hủy')),
          ('tap outside', (t) => t.tapAt(const Offset(5, 5))),
          ('Escape', (t) => t.sendKeyEvent(LogicalKeyboardKey.escape)),
        ]) {
      testWidgets(how, (tester) async {
        await pumpMenu(tester, await loadedState());
        await tapTileAdd(tester, 'Xôi thịt');
        await tapInDialog(tester, 'Thêm chả');
        await dismiss(tester);
        await tester.pumpAndSettle();

        expect(dialog, findsNothing);
        expect(Cart.instance.lines, isEmpty);
        expect(find.byType(SnackBar), findsNothing);
      });
    }
  });

  testWidgets('same choice twice merges; other toppings make a new line', (
    tester,
  ) async {
    await pumpMenu(tester, await loadedState());

    for (final topping in ['Thêm chả', 'Thêm chả', 'Thêm thịt']) {
      await tapTileAdd(tester, 'Xôi thịt');
      await tapInDialog(tester, topping);
      await tapInDialog(tester, 'Thêm');
    }

    expect(cartLines(), ['Xôi thịt [cha] x2', 'Xôi thịt [thit] x1']);
  });
  group('added directly, with no dialog', () {
    for (final (tab, name) in [
      ('Đồ uống', 'Trà đá'),
      ('Ăn nhẹ', 'Trứng ngải cứu'),
      ('Ăn vặt', 'Khoai lang nướng'),
    ]) {
      testWidgets('$name on $tab', (tester) async {
        await pumpMenu(tester, await loadedState());
        await openTab(tester, tab);

        await tapTileAdd(tester, name);

        expect(dialog, findsNothing);
        expect(cartLines(), ['$name [] x1']);
      });
    }

    testWidgets('a food when there are no toppings and no drinks', (
      tester,
    ) async {
      await pumpMenu(
        tester,
        await loadedState(menu: [xoiThit], toppings: const []),
      );
      await tapTileAdd(tester, 'Xôi thịt');
      expect(dialog, findsNothing);
      expect(cartLines(), ['Xôi thịt [] x1']);
    });

    testWidgets('a no-toppings dish when there are no drinks', (tester) async {
      await pumpMenu(tester, await loadedState(menu: [xoiRuoc]));
      await tapTileAdd(tester, 'Xôi ruốc');
      expect(dialog, findsNothing);
      expect(cartLines(), ['Xôi ruốc [] x1']);
    });
  });

  group('lists only for what can be offered', () {
    for (final (what, state, dish, toppings, drinks) in [
      (
        'no toppings on the menu',
        () => loadedState(toppings: const []),
        'Xôi thịt',
        false,
        true,
      ),
      (
        'no drinks on the menu',
        () => loadedState(menu: [xoiThit]),
        'Xôi thịt',
        true,
        false,
      ),
      ('a dish with allowToppings false', loadedState, 'Xôi ruốc', false, true),
    ]) {
      testWidgets(what, (tester) async {
        await pumpMenu(tester, await state());
        await tapTileAdd(tester, dish);
        expect(inDialog('Topping'), toppings ? findsOneWidget : findsNothing);
        expect(inDialog('Đồ uống'), drinks ? findsOneWidget : findsNothing);
      });
    }
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('the dialog fits at 360 px (text x$scale)', (tester) async {
      await pumpMenu(tester, await loadedState(), width: 360, textScale: scale);

      await tapTileAdd(tester, 'Xôi thịt');
      expect(tester.takeException(), isNull);
      for (final name in ['Thêm trứng tráng', 'Bò húc', 'Thêm']) {
        await tester.ensureVisible(inDialog(name));
        await tapInDialog(tester, name);
        expect(tester.takeException(), isNull);
      }

      expect(cartLines(), ['Xôi thịt [trung] x1', 'Bò húc [] x1']);
    });
  }

  group('editing a line in the cart', () {
    Future<void> pumpCart(WidgetTester tester, List<String> toppingIds) async {
      final state = await loadedState();
      final dish = state.items.firstWhere((i) => i.id == 'xoi-thit');
      Cart.instance.add(
        dish,
        toppings: [
          for (final t in state.toppings)
            if (toppingIds.contains(t.id)) t,
        ],
      );
      await tester.pumpWidget(
        l10nApp(
          home: CartPage(
            menuState: state,
            paymentClient: PaymentClient(
              client: MockClient((_) async => ok({'transferEnabled': false})),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('its toppings start ticked; Save changes the line', (
      tester,
    ) async {
      await pumpCart(tester, ['cha']);

      await tester.tap(find.textContaining('Xôi thịt'));
      await tester.pumpAndSettle();
      expect(inDialog('Sửa Xôi thịt'), findsOneWidget);
      expect(isTicked(tester, 'Thêm chả'), isTrue);
      expect(inDialog('Đồ uống'), findsNothing);
      await tapInDialog(tester, 'Thêm chả');
      await tapInDialog(tester, 'Thêm thịt');
      await tapInDialog(tester, 'Lưu');

      expect(cartLines(), ['Xôi thịt [thit] x1']);
    });

    testWidgets('Cancel keeps the line', (tester) async {
      await pumpCart(tester, ['cha']);

      await tester.tap(find.textContaining('Xôi thịt'));
      await tester.pumpAndSettle();
      await tapInDialog(tester, 'Thêm chả');
      await tapInDialog(tester, 'Hủy');

      expect(cartLines(), ['Xôi thịt [cha] x1']);
    });

    testWidgets('editing into an existing line merges the two', (tester) async {
      await pumpCart(tester, ['cha']);
      final dish = Cart.instance.lines.keys.single.item;
      Cart.instance.add(dish);
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Xôi thịt').first);
      await tester.pumpAndSettle();
      await tapInDialog(tester, 'Thêm chả');
      await tapInDialog(tester, 'Lưu');

      expect(cartLines(), ['Xôi thịt [] x2']);
    });
  });
}
