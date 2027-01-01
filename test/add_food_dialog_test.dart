import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/l10n_app.dart';

import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/l10n.dart';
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

Finder plusOf(String name) => find.byTooltip('Tăng số lượng: $name');
Finder minusOf(String name) => find.byTooltip('Giảm số lượng: $name');

Future<void> tapStep(WidgetTester tester, Finder button, int times) async {
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  for (var i = 0; i < times; i++) {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }
}

Future<void> plus(WidgetTester tester, String name, [int times = 1]) =>
    tapStep(tester, plusOf(name), times);
Future<void> minus(WidgetTester tester, String name, [int times = 1]) =>
    tapStep(tester, minusOf(name), times);

bool canPress(WidgetTester tester, Finder tooltip) =>
    tester
        .widget<IconButton>(
          find.ancestor(of: tooltip, matching: find.byType(IconButton)),
        )
        .onPressed !=
    null;

/// The amount shown on the row of [name], from what screen readers get.
int amountOf(WidgetTester tester, String name) {
  final label = tester
      .widgetList<Semantics>(find.byType(Semantics))
      .map((w) => w.properties.label ?? '')
      .singleWhere((l) => l.startsWith('$name: '));
  return int.parse(label.substring(name.length + 2));
}

/// Each cart line as "name [topping ids] x quantity".
List<String> cartLines() => [
  for (final MapEntry(key: line, value: quantity)
      in Cart.instance.lines.entries)
    '${line.item.name} ${[for (final t in line.toppings) t.id]} x$quantity',
];

void main() {
  setUp(Cart.instance.clear);
  tearDown(Cart.instance.clear);

  testWidgets('Add on a food shows both lists at 0, cart untouched', (
    tester,
  ) async {
    await pumpMenu(tester, await loadedState());

    await tapTileAdd(tester, 'Xôi thịt');

    expect(inDialog('Thêm Xôi thịt'), findsOneWidget);
    expect(inDialog('Topping'), findsOneWidget);
    expect(inDialog('Đồ uống'), findsOneWidget);
    for (final name in ['Thêm chả', 'Thêm thịt', 'Trà đá', 'Bò húc']) {
      expect(amountOf(tester, name), 0);
      expect(canPress(tester, minusOf(name)), isFalse);
    }
    expect(Cart.instance.lines, isEmpty);
  });

  testWidgets('Add with nothing chosen adds one plain line', (tester) async {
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
    await plus(tester, 'Thêm chả');
    await plus(tester, 'Thêm trứng tráng');
    // Each row shows its own price; no line with the dish and a total.
    expect(find.textContaining('43.000'), findsNothing);
    expect(find.textContaining('Xôi thịt:'), findsNothing);
    expect(inDialog('+10.000 VNĐ'), findsNWidgets(2));
    expect(inDialog('+8.000 VNĐ'), findsOneWidget);
    await plus(tester, 'Trà đá');
    await plus(tester, 'Bò húc');
    await tapInDialog(tester, 'Thêm');

    expect(cartLines(), [
      'Xôi thịt [cha, trung] x1',
      'Trà đá [] x1',
      'Bò húc [] x1',
    ]);
    expect(find.text('Đã thêm Xôi thịt + Trà đá + Bò húc'), findsOneWidget);
  });

  testWidgets('minus back to 0 drops the choice', (tester) async {
    await pumpMenu(tester, await loadedState());

    await tapTileAdd(tester, 'Xôi thịt');
    await plus(tester, 'Thêm chả');
    await minus(tester, 'Thêm chả');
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
        await plus(tester, 'Thêm chả');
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
      await plus(tester, topping);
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
      for (final name in ['Thêm trứng tráng', 'Bò húc']) {
        await plus(tester, name);
        expect(tester.takeException(), isNull);
      }
      await tapInDialog(tester, 'Thêm');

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

    testWidgets('its toppings start at their amounts; Save changes the line', (
      tester,
    ) async {
      await pumpCart(tester, ['cha']);

      await tester.tap(find.textContaining('Xôi thịt'));
      await tester.pumpAndSettle();
      expect(inDialog('Sửa Xôi thịt'), findsOneWidget);
      expect(amountOf(tester, 'Thêm chả'), 1);
      expect(inDialog('Đồ uống'), findsNothing);
      await minus(tester, 'Thêm chả');
      await plus(tester, 'Thêm thịt');
      await tapInDialog(tester, 'Lưu');

      expect(cartLines(), ['Xôi thịt [thit] x1']);
    });

    testWidgets('Cancel keeps the line', (tester) async {
      await pumpCart(tester, ['cha']);

      await tester.tap(find.textContaining('Xôi thịt'));
      await tester.pumpAndSettle();
      await minus(tester, 'Thêm chả');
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
      await minus(tester, 'Thêm chả');
      await tapInDialog(tester, 'Lưu');

      expect(cartLines(), ['Xôi thịt [] x2']);
    });

    testWidgets('amounts: starts at 2, one more for every dish of the line', (
      tester,
    ) async {
      await pumpCart(tester, ['cha']);
      final cha = Cart.instance.lines.keys.single.toppings.single;
      final dish = Cart.instance.lines.keys.single.item;
      Cart.instance.clear();
      Cart.instance
        ..add(dish, toppings: [cha, cha])
        ..add(dish, toppings: [cha, cha]);
      await tester.pumpAndSettle();
      expect(find.text('+ Thêm chả x2 (mỗi phần)'), findsOneWidget);

      await tester.tap(find.textContaining('Xôi thịt'));
      await tester.pumpAndSettle();
      expect(amountOf(tester, 'Thêm chả'), 2);
      await plus(tester, 'Thêm chả');
      // Only the three toppings' own prices; no price of the dish or a sum.
      expect(
        [
          for (final t in tester.widgetList<Text>(
            find.descendant(of: dialog, matching: find.textContaining('VNĐ')),
          ))
            t.data,
        ],
        ['+10.000 VNĐ', '+10.000 VNĐ', '+8.000 VNĐ'],
      );
      await tapInDialog(tester, 'Lưu');
      expect(cartLines(), ['Xôi thịt [cha, cha, cha] x2']);
      expect(find.text('+ Thêm chả x3 (mỗi phần)'), findsOneWidget);
      // (25.000 + 3 x 10.000) x 2
      expect(find.text('Tổng cộng: 110.000 VNĐ'), findsOneWidget);
    });
  });

  testWidgets('two activations of "Hủy" keep the menu', (tester) async {
    await pumpMenu(tester, await loadedState());
    await tapTileAdd(tester, 'Xôi thịt');
    final press = tester
        .widget<TextButton>(find.widgetWithText(TextButton, 'Hủy'))
        .onPressed!;
    press();
    press();
    await tester.pumpAndSettle();
    expect(find.byType(MenuPage), findsOneWidget);
    expect(cartLines(), isEmpty);
  });

  testWidgets('two activations of "Thêm" add once and keep the menu', (
    tester,
  ) async {
    await pumpMenu(tester, await loadedState());
    await tapTileAdd(tester, 'Xôi thịt');
    final press = tester
        .widget<FilledButton>(
          find.descendant(of: dialog, matching: find.byType(FilledButton)),
        )
        .onPressed!;
    press();
    press();
    await tester.pumpAndSettle();
    expect(find.byType(MenuPage), findsOneWidget);
    expect(cartLines(), ['Xôi thịt [] x1']);
  });

  group('amounts', () {
    testWidgets('2 chả and 3 trà đá: sent as repeats and one drink line', (
      tester,
    ) async {
      await pumpMenu(tester, await loadedState());
      await tapTileAdd(tester, 'Xôi thịt');
      await plus(tester, 'Thêm chả', 2);
      await plus(tester, 'Trà đá', 3);
      expect(amountOf(tester, 'Thêm chả'), 2);
      expect(amountOf(tester, 'Trà đá'), 3);
      expect(find.textContaining('45.000'), findsNothing, reason: 'no total');
      await tapInDialog(tester, 'Thêm');

      expect(find.text('Đã thêm Xôi thịt + Trà đá x3'), findsOneWidget);
      expect(find.text('1× Xôi thịt (Thêm chả x2), 3× Trà đá'), findsOneWidget);
      final sent = [for (final i in Cart.instance.toOrderItems()) i.toJson()];
      expect(sent, hasLength(2));
      expect(sent.first['quantity'], 1);
      expect(
        [for (final t in sent.first['toppings']! as List) (t as Map)['id']],
        ['cha', 'cha'],
      );
      expect(sent.last['quantity'], 3);
      expect(sent.last.containsKey('toppings'), isFalse);
    });

    testWidgets('at most 10 toppings together; a minus makes room again', (
      tester,
    ) async {
      await pumpMenu(tester, await loadedState());
      await tapTileAdd(tester, 'Xôi thịt');
      const limit = 'Tối đa 10 topping cho mỗi món';
      await plus(tester, 'Thêm chả', 6);
      await plus(tester, 'Thêm thịt', 3);
      expect(inDialog(limit), findsNothing);
      await plus(tester, 'Thêm thịt');
      expect(inDialog(limit), findsOneWidget);
      for (final t in ['Thêm chả', 'Thêm thịt', 'Thêm trứng tráng']) {
        expect(canPress(tester, plusOf(t)), isFalse, reason: t);
      }
      expect(canPress(tester, plusOf('Trà đá')), isTrue);

      await minus(tester, 'Thêm chả');
      expect(inDialog(limit), findsNothing);
      // Two presses before the next frame: the second one is over the limit.
      final press = tester
          .widget<IconButton>(
            find.ancestor(
              of: plusOf('Thêm chả'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!;
      press();
      press();
      await tester.pumpAndSettle();
      expect(amountOf(tester, 'Thêm chả'), 6);
      await minus(tester, 'Thêm chả');
      await plus(tester, 'Thêm trứng tráng');
      await tapInDialog(tester, 'Thêm');
      expect(Cart.instance.lines.keys.single.toppings, hasLength(10));
    });

    testWidgets('at most 10 of a drink at a time; a sold-out one none', (
      tester,
    ) async {
      await pumpMenu(
        tester,
        await loadedState(
          menu: [
            xoiThit,
            traDa,
            {...boHuc, 'available': false},
          ],
        ),
      );
      await tapTileAdd(tester, 'Xôi thịt');
      await plus(tester, 'Trà đá', 10);
      expect(canPress(tester, plusOf('Trà đá')), isFalse);
      expect(inDialog('Hết hàng'), findsOneWidget);
      expect(canPress(tester, plusOf('Bò húc')), isFalse);
      expect(canPress(tester, minusOf('Bò húc')), isFalse);
      await tapInDialog(tester, 'Thêm');
      expect(cartLines().last, 'Trà đá [] x10');
    });

    testWidgets('screen readers and keyboard: named 48 px buttons, only the '
        'changed amount is announced', (tester) async {
      await pumpMenu(tester, await loadedState());
      await tapTileAdd(tester, 'Xôi thịt');
      SemanticsNode amount(String name) =>
          tester.getSemantics(find.bySemanticsLabel(RegExp('^$name: ')));
      expect(amount('Thêm chả'), isSemantics(isLiveRegion: false));

      final button = find.ancestor(
        of: plusOf('Thêm chả'),
        matching: find.byType(IconButton),
      );
      expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(plusOf('Thêm chả')),
        isSemantics(isButton: true, tooltip: 'Tăng số lượng: Thêm chả'),
      );

      // The first plus is the first thing Tab reaches: every minus is off.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        amount('Thêm chả'),
        isSemantics(label: 'Thêm chả: 2', isLiveRegion: true),
      );
      expect(amount('Thêm thịt'), isSemantics(isLiveRegion: false));
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('fits at 360 px in all languages with a long topping name '
          'and a sold-out drink (text x$scale)', (tester) async {
        const rau = 'Thêm rau (giá, cải, ngải cứu, ...)';
        for (final locale in AppLocalizations.supportedLocales) {
          Cart.instance.clear();
          final state = await loadedState(
            menu: [
              xoiThit,
              traDa,
              {...boHuc, 'available': false},
            ],
            toppings: [
              ...allToppings,
              {'id': 'rau', 'name': rau, 'price': 5000},
            ],
          );
          await pumpMenu(
            tester,
            state,
            width: 360,
            textScale: scale,
            locale: locale,
          );
          await tester.tap(find.byType(AddItemButton).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$locale');
          final adds = find.descendant(
            of: dialog,
            matching: find.byIcon(Icons.add),
          );
          expect(adds, findsNWidgets(6));
          // The long name's row, up to the limit text.
          await tapStep(tester, adds.at(3), 10);
          await tapStep(tester, adds.at(4), 1);
          expect(tester.takeException(), isNull, reason: '$locale');
          await tester.tap(
            find.descendant(of: dialog, matching: find.byType(FilledButton)),
          );
          await tester.pumpAndSettle();
          expect(cartLines().last, 'Trà đá [] x1', reason: '$locale');
          expect(
            Cart.instance.lines.keys.first.toppings,
            hasLength(10),
            reason: '$locale',
          );
        }
      });
    }
  });
}
