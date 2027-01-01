import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/pages/add_food_dialog.dart';
import 'package:food_orders/customer/pages/cart_page.dart';
import 'package:food_orders/customer/pages/checkout_confirm_page.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/state/cart.dart';
import 'package:food_orders/customer/state/menu_changes.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/customer/widgets/order_panel.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/models/menu_item.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:food_orders/shared/models/topping.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/l10n_app.dart';

/// The longest dish or drink name and topping name of each language, from
/// `docs/menu-name-translations.md`.
const longest = {
  'en': (
    'Lavie still water with extra minerals',
    'Extra greens (bean sprouts, mustard greens, mugwort, ...)',
  ),
  'de': (
    'Lavie stilles Wasser mit extra Mineralien',
    'Extra Gemüse (Sojasprossen, Senfkohl, Beifuß, ...)',
  ),
  'es': (
    'Fideos instantáneos con huevo escalfado',
    'Extra de verduras (brotes de soja, mostaza china, artemisa, ...)',
  ),
  'fr': (
    'Nouilles instantanées à l\'œuf au plat',
    'Supplément légumes (pousses de soja, moutarde chinoise, armoise, ...)',
  ),
  'ru': (
    'Лапша быстрого приготовления с яйцом пашот',
    'Добавка: зелень (ростки фасоли, листовая горчица, полынь, ...)',
  ),
  'lo': (
    'Lavie ນ້ຳດື່ມບໍ່ມີແກັສເພີ່ມແຮ່ທາດ',
    'ເພີ່ມຜັກ (ຖົ່ວງອກ, ຜັກກາດ, ໃບໂກດຈຸລາລຳພາ, ...)',
  ),
  'ja': ('Lavie 炭酸なしの水（ミネラル添加）', '野菜追加（もやし、からし菜、よもぎなど）'),
  'zh': ('Lavie 无气饮用水（加矿物质）', '加蔬菜（豆芽、芥菜、艾草等）'),
  'ko': ('Lavie 탄산 없는 물 (미네랄 첨가)', '채소 추가 (숙주, 갓, 쑥 등)'),
};
const longVi = 'Lạp xưởng nướng đá';
const longToppingVi = 'Thêm rau (giá, cải, ngải cứu, ...)';

const languages = ['en', 'de', 'es', 'fr', 'ru', 'lo', 'ja', 'zh', 'ko'];

const xoi = MenuItem(
  id: 'xoi',
  name: 'Xôi thịt',
  description: '',
  price: 25000,
  nameTranslations: {'en': 'Pork sticky rice', 'ja': '豚肉のおこわ'},
);
const cha = Topping(
  id: 'cha',
  name: 'Thêm chả',
  price: 10000,
  nameTranslations: {'en': 'Extra pork roll', 'ja': 'チャー追加'},
);

/// No translation at all.
const pate = Topping(id: 'pate', name: 'Thêm pate', price: 5000);
const banhMi = MenuItem(
  id: 'banh-mi',
  name: 'Bánh mì',
  description: '',
  price: 20000,
);

/// The same text in every language: a dish and a drink.
const bun = MenuItem(
  id: 'bun',
  name: 'Bún',
  description: '',
  price: 20000,
  nameTranslations: {'en': 'Bún', 'ja': 'Bún'},
);
const lavie = MenuItem(
  id: 'lavie',
  name: 'Lavie',
  description: '',
  price: 8000,
  category: MenuCategory.drink,
  nameTranslations: {'en': 'Lavie', 'ja': 'Lavie'},
);
const tea = MenuItem(
  id: 'tra-da',
  name: 'Trà đá',
  description: '',
  price: 5000,
  category: MenuCategory.drink,
  nameTranslations: {'en': 'Iced tea', 'ja': 'アイスティー'},
);

Map<String, Object?> itemJson(MenuItem i) => {
  'id': i.id,
  'name': i.name,
  'description': '',
  'price': i.price,
  'category': i.category.name,
  'allowToppings': i.allowToppings && i.category == MenuCategory.food,
  'image': i.image,
  'available': i.available,
  'nameTranslations': i.nameTranslations,
};

void main() {
  var items = <MenuItem>[];
  var toppings = <Topping>[];
  var requests = 0;
  late MenuState menu;

  Future<void> loadMenu() async {
    menu = MenuState(
      OrderApiClient(
        client: MockClient((request) async {
          requests++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode(
                request.url.path.endsWith('/toppings')
                    ? [
                        for (final t in toppings)
                          {
                            'id': t.id,
                            'name': t.name,
                            'price': t.price,
                            'nameTranslations': t.nameTranslations,
                          },
                      ]
                    : [for (final i in items) itemJson(i)],
              ),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );
    await menu.load();
  }

  setUp(() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
    items = [xoi, banhMi, bun, tea, lavie];
    toppings = [cha, pate];
    requests = 0;
  });
  tearDown(() {
    Cart.instance.clear();
    MyOrders.instance.clearForTest();
  });

  /// Draws [page] at 360 px wide; calling it again only changes the language.
  Future<void> show(
    WidgetTester tester,
    Widget page,
    String language, {
    double scale = 1,
    double height = 800,
  }) async {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      l10nApp(
        locale: Locale(language),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tile(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(Card)).first;

  group('menu tile', () {
    testWidgets('follows the language with no new menu request', (
      tester,
    ) async {
      await loadMenu();
      final page = MenuPage(state: menu);
      await show(tester, page, 'vi');
      final before = requests;
      expect(find.text('Xôi thịt'), findsOneWidget);
      expect(find.byTooltip('Thêm Xôi thịt'), findsOneWidget);
      await show(tester, page, 'en');
      // The Vietnamese name is the big one, above the small translation.
      final name = find.text('Xôi thịt');
      final translation = find.text('Pork sticky rice');
      expect(
        tester.getRect(translation).top,
        greaterThanOrEqualTo(tester.getRect(name).bottom),
      );
      expect(
        tester.widget<Text>(name).style!.fontSize,
        greaterThan(tester.widget<Text>(translation).style!.fontSize!),
      );
      expect(find.byTooltip('Add Xôi thịt'), findsOneWidget);
      await show(tester, page, 'ja');
      expect(find.text('豚肉のおこわ'), findsOneWidget);
      expect(find.text('Pork sticky rice'), findsNothing);
      // No translation, and an identical one: once.
      expect(find.text('Bánh mì'), findsOneWidget);
      expect(find.text('Bún'), findsOneWidget);
      await show(tester, page, 'vi');
      expect(find.text('豚肉のおこわ'), findsNothing);
      expect(find.text('Xôi thịt'), findsOneWidget);
      expect(requests, before);
    });

    testWidgets('the Vietnamese menu keeps its tile height', (tester) async {
      await loadMenu();
      for (final (scale, height) in [(1.0, 216.0), (2.0, 262.0)]) {
        await show(tester, MenuPage(state: menu), 'vi', scale: scale);
        // Includes the card's margin.
        final box = tester.getSize(tile('Xôi thịt')).height;
        expect(box, height, reason: 'x$scale');
      }
    });

    testWidgets(
      'the photo has one size in every tile, in Vietnamese and English',
      (tester) async {
        items = [
          ...items,
          const MenuItem(
            id: 'long',
            name: 'Xôi lạp xưởng trứng rán',
            description: '',
            price: 25000,
            nameTranslations: {'en': 'Sticky rice with Chinese pork sausage'},
          ),
        ];
        await loadMenu();
        for (final (language, scale, height) in [
          ('vi', 1.0, 216.0),
          ('vi', 2.0, 262.0),
          ('en', 1.0, 272.0),
          ('en', 2.0, 374.0),
        ]) {
          await show(
            tester,
            MenuPage(state: menu),
            language,
            scale: scale,
            height: 1400,
          );
          for (final name in [
            'Xôi thịt',
            'Bánh mì',
            'Bún',
            'Xôi lạp xưởng trứng rán',
          ]) {
            final reason = '$language x$scale $name';
            final card = tester.getRect(tile(name));
            expect(card.height, closeTo(height, 2), reason: reason);
            final photo = tester.getSize(
              find
                  .ancestor(
                    of: find.descendant(
                      of: tile(name),
                      matching: find.byIcon(Icons.restaurant),
                    ),
                    matching: find.byType(ColoredBox),
                  )
                  .first,
            );
            expect(photo.height, 96, reason: reason);
          }
        }
      },
    );

    for (final language in languages) {
      testWidgets(
        '$language: the longest names fit, tiles are equally high and '
        'the sold-out label stays on the picture',
        (tester) async {
          final (name, _) = longest[language]!;
          items = [
            MenuItem(
              id: 'a',
              name: longVi,
              description: '',
              price: 1000000,
              nameTranslations: {language: name},
            ),
            MenuItem(
              id: 'b',
              name: 'Xôi lạp xưởng trứng rán',
              description: '',
              price: 25000,
              available: false,
              nameTranslations: {language: '$name $name'},
            ),
            banhMi,
          ];
          await loadMenu();
          for (final scale in [1.0, 2.0]) {
            await show(
              tester,
              MenuPage(state: menu),
              language,
              scale: scale,
              height: 1400,
            );
            expect(tester.takeException(), isNull);
            final heights = {
              for (final n in [name, '$name $name', 'Bánh mì'])
                tester.getSize(tile(n)).height,
            };
            expect(heights, hasLength(1), reason: '$language x$scale');
            // The sold-out tile has the most text: two lines of the name and
            // three of the translation.
            final long = find.text('Xôi lạp xưởng trứng rán');
            final small = tester.widget<Text>(find.text('$name $name'));
            expect(small.maxLines, 3);
            expect(small.style!.fontSize, lessThan(16));
            final l10n = AppLocalizations.of(tester.element(long))!;
            final label = tester.getRect(find.text(l10n.customerSoldOut));
            final card = tester.getRect(tile('$name $name'));
            // The text starts 10 px below the picture.
            expect(label.bottom, lessThan(tester.getRect(long).top - 10));
            expect(label.top, greaterThan(card.top));
            // Both styles set their line height, which the tile's height is
            // measured from. Fallback fonts still need a look on a phone.
            final theme = Theme.of(tester.element(tile(name))).textTheme;
            expect(theme.titleSmall!.height, isNotNull);
            expect(small.style!.height, isNotNull);
          }
        },
      );
    }
  });

  testWidgets('the picture label follows the language', (tester) async {
    items = [
      const MenuItem(
        id: 'xoi',
        name: 'Xôi thịt',
        description: '',
        price: 25000,
        image: 'xoi.webp',
        nameTranslations: {'en': 'Pork sticky rice'},
      ),
    ];
    await loadMenu();
    for (final (language, label) in [
      ('en', 'Pork sticky rice'),
      ('vi', 'Xôi thịt'),
    ]) {
      await show(tester, MenuPage(state: menu), language);
      expect(tester.widget<Image>(find.byType(Image)).semanticLabel, label);
    }
  });

  testWidgets('dialog, "added" message, bar and cart use the language', (
    tester,
  ) async {
    await loadMenu();
    final page = MenuPage(state: menu);
    await show(tester, page, 'en', height: 1200);
    await tester.tap(find.byTooltip('Add Xôi thịt'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    Finder inDialog(String text) =>
        find.descendant(of: dialog, matching: find.text(text));
    expect(inDialog('Add Xôi thịt'), findsOneWidget);
    expect(inDialog('Pork sticky rice'), findsOneWidget);
    expect(inDialog('Extra pork roll'), findsOneWidget);
    expect(inDialog('Thêm chả'), findsOneWidget);
    expect(inDialog('Thêm pate'), findsOneWidget); // no translation: once
    expect(inDialog('Iced tea'), findsOneWidget);
    expect(inDialog('Trà đá'), findsOneWidget);
    expect(inDialog('Lavie'), findsOneWidget); // identical: once
    final l10n = AppLocalizations.of(tester.element(dialog))!;
    for (final name in ['Thêm chả', 'Thêm chả', 'Trà đá']) {
      await tester.tap(find.byTooltip(l10n.customerIncreaseAmount(name)));
      await tester.pump();
    }
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(l10n.customerAdded('Xôi thịt + Trà đá')), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    const bar = '1× Xôi thịt (Thêm chả x2), 1× Trà đá';
    expect(find.text(bar), findsOneWidget);

    // The panel slides up; its dishes are the cart's.
    await tester.tap(find.byType(OrderSummaryBar));
    await tester.pumpAndSettle();
    Finder inPanel(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    expect(inPanel('Xôi thịt'), findsOneWidget);
    expect(inPanel('+ Thêm chả x2'), findsOneWidget);
    expect(inPanel('Pork sticky rice (Extra pork roll x2)'), findsOneWidget);
    expect(inPanel('Iced tea'), findsOneWidget);
    expect(inPanel('Trà đá'), findsOneWidget);

    // What is already in the cart follows a switch.
    await show(tester, page, 'ja', height: 1200);
    expect(inPanel('豚肉のおこわ (チャー追加 x2)'), findsOneWidget);
    await show(tester, page, 'vi', height: 1200);
    expect(inPanel('Xôi thịt'), findsOneWidget);
    expect(inPanel('Xôi thịt (Thêm chả x2)'), findsNothing);
  });

  group('cart and confirmation screen', () {
    for (final (label, make) in <(String, Widget Function())>[
      ('cart', () => CartPage(menuState: menu)),
      (
        'confirmation',
        () => CheckoutConfirmPage(
          customerName: 'An',
          method: PaymentMethod.cash,
          menuState: menu,
        ),
      ),
    ]) {
      testWidgets('$label: the translated line, only when something differs', (
        tester,
      ) async {
        await loadMenu();
        Cart.instance
          ..add(xoi, toppings: [cha, cha])
          ..add(xoi, toppings: [cha, cha])
          ..add(banhMi, toppings: [cha])
          ..add(banhMi, toppings: [pate])
          ..add(lavie);
        final page = make();
        await show(tester, page, 'en', height: 1600);
        expect(find.textContaining('Xôi thịt'), findsOneWidget);
        final each = lookupAppLocalizations(const Locale('en'))
            .toppingAmountEach;
        expect(find.text('+ Thêm chả x2 ($each)'), findsOneWidget);
        expect(
          find.text('Pork sticky rice (Extra pork roll x2 ($each))'),
          findsOneWidget,
        );
        // An untranslated dish with a translated topping has the line,
        expect(find.text('Bánh mì (Extra pork roll)'), findsOneWidget);
        // with an untranslated one it doesn't, nor does an identical name.
        expect(find.text('Bánh mì (Thêm pate)'), findsNothing);
        expect(find.textContaining('Lavie'), findsOneWidget);

        await show(tester, page, 'vi', height: 1600);
        expect(find.textContaining('Xôi thịt'), findsOneWidget);
        expect(find.textContaining('Bánh mì ('), findsNothing);
      });
    }
  });

  test('the change list after a 409: Vietnamese names in every language', () {
    final changes = menuChangesFor(
      [
        CartLine(xoi, [cha]),
        CartLine(tea),
      ],
      [
        const MenuItem(
          id: 'xoi',
          name: 'Xôi thịt',
          description: '',
          price: 30000,
        ),
      ],
      const [],
    );
    final en = lookupAppLocalizations(const Locale('en'));
    final vi = lookupAppLocalizations(const Locale('vi'));
    final ko = lookupAppLocalizations(const Locale('ko'));
    expect(changes, hasLength(3));
    for (final l10n in [en, vi, ko]) {
      expect(changes[0].text(l10n), contains('Xôi thịt'));
      expect(changes[1].text(l10n), contains('Thêm chả'));
      expect(changes[2].text(l10n), contains('Trà đá'));
    }
    // The sentence around the name follows the language.
    expect(changes[0].text(en), isNot(changes[0].text(vi)));
  });

  testWidgets('an order placed in English sends the Vietnamese names', (
    tester,
  ) async {
    await loadMenu();
    Cart.instance.add(xoi, toppings: [cha]);
    await show(tester, CartPage(menuState: menu), 'en', height: 1200);
    expect(find.text('Pork sticky rice (Extra pork roll)'), findsOneWidget);
    final sent = Cart.instance.toOrderItems().single;
    expect(sent.name, 'Xôi thịt');
    expect(sent.toppings.single.name, 'Thêm chả');
  });

  for (final language in languages) {
    testWidgets('$language: nothing overflows at 360 px, text x1 to x3', (
      tester,
    ) async {
      final (name, topping) = longest[language]!;
      final dish = MenuItem(
        id: 'a',
        name: longVi,
        description: '',
        price: 1000000,
        nameTranslations: {language: name},
      );
      final drink = MenuItem(
        id: 'd',
        name: longVi,
        description: '',
        price: 1000000,
        category: MenuCategory.drink,
        nameTranslations: {language: name},
      );
      final extra = Topping(
        id: 't',
        name: longToppingVi,
        price: 1000000,
        nameTranslations: {language: topping},
      );
      items = [dish, drink];
      toppings = [extra];
      await loadMenu();
      for (var i = 0; i < 2; i++) {
        Cart.instance.add(dish, toppings: [extra, extra]);
      }
      for (final scale in [1.0, 2.0, 3.0]) {
        for (final page in <Widget>[
          MenuPage(state: menu),
          CartPage(menuState: menu),
          CheckoutConfirmPage(
            customerName: 'An',
            method: PaymentMethod.cash,
            menuState: menu,
          ),
        ]) {
          await show(tester, page, language, scale: scale, height: 640);
          expect(
            tester.takeException(),
            isNull,
            reason: '${page.runtimeType} x$scale',
          );
        }
        await show(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showAddFoodDialog(
                context,
                dish: dish,
                toppings: [extra],
                drinks: [drink],
              ),
              child: const Text('open'),
            ),
          ),
          language,
          scale: scale,
          height: 640,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'dialog x$scale');
        final add = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        );
        expect(add.hitTestable(), findsOneWidget, reason: 'dialog x$scale');
        await tester.tap(add);
        await tester.pumpAndSettle();
      }
    });
  }
}
