// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/theme.dart';

import 'helpers/l10n_app.dart';

/// WCAG contrast ratio between two colours: 1 (none) to 21 (black on white).
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// The agreed text theme: style name -> (font size, weight). One table, used
/// by every check below.
final _expectedText = <String, (double, FontWeight)>{
  'bodyLarge': (18, FontWeight.w700),
  'bodyMedium': (16, FontWeight.w700),
  'bodySmall': (14, FontWeight.w700),
  'titleLarge': (24, FontWeight.w700),
  'titleMedium': (18, FontWeight.w700),
  'titleSmall': (16, FontWeight.w700),
  'labelLarge': (16, FontWeight.w700),
  'labelMedium': (14, FontWeight.w700),
  'labelSmall': (12, FontWeight.w700),
};

TextStyle? _style(TextTheme t, String name) => switch (name) {
  'bodyLarge' => t.bodyLarge,
  'bodyMedium' => t.bodyMedium,
  'bodySmall' => t.bodySmall,
  'titleLarge' => t.titleLarge,
  'titleMedium' => t.titleMedium,
  'titleSmall' => t.titleSmall,
  'labelLarge' => t.labelLarge,
  'labelMedium' => t.labelMedium,
  'labelSmall' => t.labelSmall,
  _ => throw ArgumentError(name),
};

void main() {
  const brand = Color(0xFF7E1109);
  const cream = Color(0xFFEEE9E3);

  for (final (name, theme) in [
    ('customerTheme', customerTheme),
    ('restaurantTheme', restaurantTheme),
  ]) {
    group(name, () {
      test('uses #7E1109 exactly as the primary colour', () {
        expect(theme().colorScheme.primary, brand);
      });

      test('puts white text on the primary colour', () {
        expect(theme().colorScheme.onPrimary, Colors.white);
      });

      test('text on the primary colour is at least 4.5:1 (WCAG AA)', () {
        final scheme = theme().colorScheme;
        expect(contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
      });

      test('text on primaryContainer (e.g. the "Your orders" banner) is at '
          'least 4.5:1', () {
        final scheme = theme().colorScheme;
        expect(
          contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThan(4.5),
        );
      });

      test('uses #EEE9E3 (cream) as the page background', () {
        expect(theme().colorScheme.surface, cream);
      });

      test('cards are white on the cream page', () {
        expect(theme().colorScheme.surfaceContainerLow, Colors.white);
      });

      test('text on the cream page is at least 4.5:1', () {
        final scheme = theme().colorScheme;
        expect(contrast(scheme.onSurface, scheme.surface), greaterThan(4.5));
        expect(
          contrast(scheme.onSurfaceVariant, scheme.surface),
          greaterThan(4.5),
        );
      });

      test('text on secondaryContainer (tonal buttons, picture placeholders) '
          'is at least 4.5:1', () {
        final scheme = theme().colorScheme;
        expect(
          contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
          greaterThan(4.5),
        );
      });

      testWidgets('a real Scaffold is cream and a real Card is white', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme(),
            home: const Scaffold(body: Card(child: Text('tile'))),
          ),
        );

        Material materialOf(Finder widget) => tester.widget<Material>(
          find.descendant(of: widget, matching: find.byType(Material)).first,
        );
        expect(materialOf(find.byType(Scaffold)).color, cream);
        expect(materialOf(find.byType(Card)).color, Colors.white);
      });

      test('is a Material 3 theme', () {
        expect(theme().useMaterial3, isTrue);
      });

      test('the 9 text styles have the agreed sizes and weights', () {
        for (final e in _expectedText.entries) {
          final style = _style(theme().textTheme, e.key)!;
          expect(style.fontSize, e.value.$1, reason: e.key);
          expect(style.fontWeight, e.value.$2, reason: e.key);
        }
      });

      test(
        'headline and display styles are not set (Material supplies them)',
        () {
          final t = theme().textTheme;
          expect(t.headlineSmall!.fontSize, isNull);
          expect(t.displayLarge!.fontSize, isNull);
        },
      );
    });
  }

  test('both apps share the same colour scheme', () {
    expect(customerTheme().colorScheme, restaurantTheme().colorScheme);
  });

  test('the contrast helper matches known values', () {
    expect(contrast(Colors.black, Colors.white), closeTo(21, 0.01));
    expect(contrast(Colors.white, Colors.white), closeTo(1, 0.0001));
  });

  test('customer cards are rounded with a soft shadow', () {
    final card = customerTheme().cardTheme;
    final shape = card.shape as RoundedRectangleBorder;
    final radius = (shape.borderRadius as BorderRadius).topLeft.x;
    expect(radius, greaterThanOrEqualTo(16));
    expect(card.elevation, isNotNull);
    expect(card.color, Colors.white);
  });

  test('restaurant cards keep the default look', () {
    expect(restaurantTheme().cardTheme.shape, isNull);
    expect(restaurantTheme().cardTheme.elevation, isNull);
  });

  test('both apps use the same text theme', () {
    expect(customerTheme().textTheme, restaurantTheme().textTheme);
  });

  for (final code in ['vi', 'lo', 'ja']) {
    testWidgets('the text sizes survive the per-language merge ($code)', (
      tester,
    ) async {
      late TextTheme seen;
      await tester.pumpWidget(
        l10nApp(
          locale: Locale(code),
          home: Builder(
            builder: (context) {
              seen = Theme.of(context).textTheme;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final e in _expectedText.entries) {
        final style = _style(seen, e.key)!;
        expect(style.fontSize, e.value.$1, reason: '$code ${e.key}');
        expect(style.fontWeight, e.value.$2, reason: '$code ${e.key}');
      }
    });
  }

  testWidgets('the phone text size still applies, unclamped', (tester) async {
    Future<double> heightAt(double scale) async {
      await tester.pumpWidget(
        l10nApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Text(
                'Ab',
                key: const Key('probe'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ),
      );
      return tester.getSize(find.byKey(const Key('probe'))).height;
    }

    final normal = await heightAt(1.0);
    final doubled = await heightAt(2.0);
    expect(doubled, closeTo(normal * 2, 0.5));
  });
}
