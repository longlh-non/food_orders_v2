import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/money.dart';

/// `qr-static-l10n-strings`: the owner's sentence for the no-amount transfer
/// page is verbatim in `vi`, and every language keeps the two placeholders
/// (`arb_completeness_test.dart` checks the key sets generically).
void main() {
  test('paymentStaticMessage in vi is the owner\'s exact sentence', () {
    final vi = lookupAppLocalizations(const Locale('vi'));
    expect(
      vi.paymentStaticMessage(formatVnd(25000)),
      'Vui lòng chuyển khoản 25.000 VNĐ vào tài khoản dưới đây hoặc quét mã '
      'được dán tại quán sau đó thông báo với chủ quán. Rất chân thành cảm ơn!',
    );
    expect(vi.statusPaid, 'Đã thanh toán');
    expect(vi.paymentStaticDownload, 'Tải mã QR');
  });

  test('{amount} and {items} appear in all 10 languages', () {
    for (final locale in LocaleController.supported) {
      final arb = jsonDecode(
        File('lib/shared/l10n/app_${locale.languageCode}.arb')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(
        arb['paymentStaticMessage'] as String,
        contains('{amount}'),
        reason: locale.languageCode,
      );
      expect(
        arb['paymentStaticReference'] as String,
        contains('{items}'),
        reason: locale.languageCode,
      );
      final l10n = lookupAppLocalizations(locale);
      expect(
        l10n.paymentStaticMessage('25.000 VNĐ'),
        contains('25.000 VNĐ'),
        reason: locale.languageCode,
      );
    }
  });
}
