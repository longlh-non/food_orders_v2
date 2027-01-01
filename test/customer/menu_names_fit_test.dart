import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/pages/menu_page.dart';
import 'package:food_orders/customer/state/menu_state.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/l10n_app.dart';

/// Every dish and drink of `docs/menu-name-translations.md`: Vietnamese name
/// to its translations by language.
Map<String, Map<String, String>> readNames() {
  final names = <String, Map<String, String>>{};
  List<String>? languages;
  for (final line in File('docs/menu-name-translations.md').readAsLinesSync()) {
    if (!line.startsWith('|')) {
      languages = null;
      continue;
    }
    final cells = [
      for (final cell in line.substring(1, line.lastIndexOf('|')).split('|'))
        cell.trim(),
    ];
    if (cells.first == 'vi') {
      languages = cells;
    } else if (languages != null && !cells.first.startsWith('--')) {
      for (var i = 1; i < cells.length; i++) {
        (names[cells.first] ??= {})[languages[i]] = cells[i];
      }
    }
  }
  return names..removeWhere((name, _) => name.startsWith('Thêm'));
}

/// With the app's real fonts, unlike the other tests: on a 360 px phone at
/// the normal text size no name and no translation is cut. Japanese, Chinese
/// and Korean are left out: the browser brings their font, not the app.
void main() {
  setUpAll(() async {
    for (final (family, file) in [
      ('Roboto', 'fonts/Roboto-Bold.ttf'),
      ('Noto Sans Lao', 'fonts/NotoSansLao-Bold.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(file))).load();
    }
  });

  final names = readNames();

  for (final language in ['en', 'de', 'es', 'fr', 'ru', 'lo']) {
    testWidgets('$language: all ingredients are visible on the tiles', (
      tester,
    ) async {
      expect(names, hasLength(25));
      final menu = MenuState(
        OrderApiClient(
          client: MockClient(
            (request) async => http.Response.bytes(
              utf8.encode(
                jsonEncode([
                  if (!request.url.path.endsWith('/toppings'))
                    for (final (i, name) in names.keys.indexed)
                      {
                        'id': 'm$i',
                        'name': name,
                        'description': '',
                        'price': 25000,
                        'category': 'food',
                        'nameTranslations': names[name],
                      },
                ]),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        ),
      );
      await menu.load();
      tester.view.physicalSize = const Size(360, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        l10nApp(
          locale: Locale(language),
          home: MenuPage(state: menu),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final MapEntry(key: name, value: texts) in names.entries) {
        for (final text in {name, texts[language]!}) {
          final shown = tester.renderObject<RenderParagraph>(find.text(text));
          expect(shown.didExceedMaxLines, isFalse, reason: text);
        }
      }
    });
  }
}
