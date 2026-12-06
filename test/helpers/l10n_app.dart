// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/theme.dart';

/// A [MaterialApp] with the app's translations switched on, for widget tests
/// of pages that read `AppLocalizations`. Vietnamese unless [locale] says
/// otherwise; [builder] is for tests that change the text scale.
///
/// It uses the app's theme, so layout tests see the real colours and text
/// sizes. [theme] defaults to [customerTheme]; one default is enough for the
/// restaurant pages too: both themes share the colour scheme and the text
/// theme, and the only difference, the customer `cardTheme`, changes a card's
/// corner radius, shadow and clip, not its size or padding.
MaterialApp l10nApp({
  required Widget home,
  Locale locale = const Locale('vi'),
  TransitionBuilder? builder,
  ThemeData? theme,
}) => MaterialApp(
  theme: theme ?? customerTheme(),
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: builder,
  home: home,
);

/// Taps the app bar's back button. `WidgetTester.pageBack` looks for the
/// English tooltip "Back", which Material translates (Vietnamese: "Quay lại"),
/// so it can't be used under [l10nApp].
Future<void> goBack(WidgetTester tester) => tester.tap(find.byType(BackButton));
