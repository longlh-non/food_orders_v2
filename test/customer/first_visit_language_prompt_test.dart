// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/main.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/widgets/first_visit_language_prompt.dart';
import 'package:food_orders/shared/locale_controller.dart';

import '../helpers/l10n_app.dart';

const names = [
  'Tiếng Việt',
  'English',
  'Deutsch',
  'Español',
  'Français',
  'Русский',
  'ລາວ',
  '日本語',
  '中文',
  '한국어',
];

/// What the browser has saved. [blocked]: reads nothing, saves nothing.
class FakeStorage {
  FakeStorage([this.code]);

  String? code;
  bool blocked = false;
  final saved = <String>[];

  /// A page load: a new controller that reads this storage.
  LocaleController load() => LocaleController(
    readCode: () => blocked ? null : code,
    writeCode: (c) {
      if (blocked) return;
      code = c;
      saved.add(c);
    },
  )..init();
}

Future<void> open(
  WidgetTester tester,
  LocaleController controller, {
  double textScale = 1.0,
  Key? key,
}) async {
  await tester.pumpWidget(
    l10nApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: FirstVisitLanguagePrompt(
        // A new page load starts a new state.
        key: key ?? ObjectKey(controller),
        controller: controller,
        child: const Scaffold(body: Text('page')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final dialog = find.byType(SimpleDialog);
Finder row(String name) => find.widgetWithText(ListTile, name);

void main() {
  testWidgets('first visit: asks over the page, Vietnamese marked', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final storage = FakeStorage();
    await open(tester, storage.load());
    expect(dialog, findsOneWidget);
    expect(find.text('page'), findsOneWidget);
    expect(find.text('Chọn ngôn ngữ / Choose your language'), findsOneWidget);
    expect(
      [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
          ((tile.title! as Text).data, tile.selected),
      ],
      [for (final name in names) (name, name == 'Tiếng Việt')],
    );
    expect(
      tester.getSemantics(row('Tiếng Việt')),
      isSemantics(isSelected: true),
    );
    expect(tester.getSemantics(row('English')), isSemantics(isSelected: false));
    // A screen reader announces the question, not just "dialog".
    expect(
      tester.widget<SimpleDialog>(dialog).semanticLabel,
      'Chọn ngôn ngữ / Choose your language',
    );
    expect(storage.saved, isEmpty);
    semantics.dispose();
  });

  testWidgets('a saved language: not asked', (tester) async {
    for (final code in ['vi', 'ja']) {
      await open(tester, FakeStorage(code).load());
      expect(dialog, findsNothing);
    }
  });

  for (final (what, act, code)
      in <(String, Future<void> Function(WidgetTester), String)>[
        ('picking Français', (t) => t.tap(row('Français')), 'fr'),
        ('picking Tiếng Việt', (t) => t.tap(row('Tiếng Việt')), 'vi'),
        ('tapping outside', (t) => t.tapAt(const Offset(5, 5)), 'vi'),
        ('Escape', (t) => t.sendKeyEvent(LogicalKeyboardKey.escape), 'vi'),
        ('back', (t) => t.binding.handlePopRoute(), 'vi'),
      ]) {
    testWidgets('$what closes it and saves $code once; the next visit does '
        'not ask', (tester) async {
      final storage = FakeStorage();
      final controller = storage.load();
      await open(tester, controller);
      await act(tester);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(storage.saved, [code]);
      expect(controller.locale, Locale(code));

      await open(tester, storage.load());
      expect(dialog, findsNothing);
    });
  }

  testWidgets('a double tap closes only the question, not the page', (
    tester,
  ) async {
    final storage = FakeStorage();
    await open(tester, storage.load());
    final place = tester.getCenter(row('English'));
    await tester.tapAt(place);
    await tester.tapAt(place); // before the next frame
    await tester.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
    expect(storage.saved, ['en']);
  });

  testWidgets('blocked storage: asked once per page load, no loop', (
    tester,
  ) async {
    final storage = FakeStorage()..blocked = true;
    final controller = storage.load();
    await open(tester, controller);
    await tester.tap(row('English'));
    await tester.pumpAndSettle();
    expect(controller.locale, const Locale('en'));
    controller.setLocale(const Locale('de'));
    // Another key: the widget starts over within the same page load.
    await open(tester, controller, key: UniqueKey());
    expect(dialog, findsNothing);

    await open(tester, storage.load());
    expect(dialog, findsOneWidget);
  });

  testWidgets('360 x 640 with text x2.0: scrolls to the last language, rows '
      'at least 48 px', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final storage = FakeStorage();
    await open(tester, storage.load(), textScale: 2.0);
    expect(tester.takeException(), isNull);
    for (final name in names) {
      expect(tester.getSize(row(name)).height, greaterThanOrEqualTo(48));
    }
    await tester.ensureVisible(row('한국어'));
    await tester.pumpAndSettle();
    await tester.tap(row('한국어'));
    await tester.pumpAndSettle();
    expect(storage.saved, ['ko']);
  });

  testWidgets('in the customer app: the menu page is behind it and turns '
      'French at once', (tester) async {
    addTearDown(
      () => LocaleController.instance.setLocale(LocaleController.defaultLocale),
    );
    // The test storage is always empty, so this is a first visit.
    LocaleController.instance.init();
    await tester.pumpWidget(const CustomerApp());
    // No pumpAndSettle: the menu's spinner never stops here.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MenuPage), findsOneWidget);
    expect(find.text('Thực đơn'), findsOneWidget);
    await tester.tap(row('Français'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(dialog, findsNothing);
    expect(find.text('Thực đơn'), findsNothing);
    expect(find.text('Menu'), findsOneWidget);
  });
}
