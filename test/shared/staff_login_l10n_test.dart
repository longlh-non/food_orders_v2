import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/locale_controller.dart';

/// `staff-login-l10n`: the login screen and logout keys exist with real
/// text in all 10 locales (`test/shared/arb_completeness_test.dart` checks
/// every key is present and non-empty generically; this pins the one piece
/// of exact wording the card calls for).
void main() {
  test('staffLogout and staffSessionEnded are non-empty in all 10 locales, '
      'and staffLogout in vi is "Đăng xuất"', () {
    for (final locale in LocaleController.supported) {
      final arb = jsonDecode(
        File('lib/shared/l10n/app_${locale.languageCode}.arb')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(
        (arb['staffLogout'] as String).trim(),
        isNotEmpty,
        reason: locale.languageCode,
      );
      expect(
        (arb['staffSessionEnded'] as String).trim(),
        isNotEmpty,
        reason: locale.languageCode,
      );
    }

    final vi = jsonDecode(
      File('lib/shared/l10n/app_vi.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(vi['staffLogout'], 'Đăng xuất');
  });
}
