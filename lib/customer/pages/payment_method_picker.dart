// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/l10n.dart';
import '../../shared/localized_labels.dart';
import '../../shared/models/order.dart';

/// The narrowest a card may be, in logical px at text scale 1.0, before the
/// picker stacks its cards instead of putting them side by side. It is scaled
/// with the user's text size (`TextScaler.scale`), so on a 360 px phone the
/// two cards sit side by side up to about text x1.3 and stack above that.
/// One place for the rule: tune the number here if a label gets cut.
const paymentCardMinWidth = 120.0;

const _gap = 8.0;

/// The icon for [method] (Material icons from the SDK, no asset).
IconData paymentMethodIcon(PaymentMethod method) => switch (method) {
  PaymentMethod.cash => Icons.payments,
  PaymentMethod.bank_transfer_static => Icons.qr_code_2,
  PaymentMethod.bank_transfer => Icons.account_balance,
};

/// The customer-facing label of [method]. The no-amount transfer is
/// "Chuyển khoản VietQR" here; the restaurant keeps its own wording.
String paymentMethodLabel(AppLocalizations l10n, PaymentMethod method) =>
    switch (method) {
      PaymentMethod.cash => l10n.paymentCash,
      PaymentMethod.bank_transfer_static => l10n.customerPayTransferVietQr,
      PaymentMethod.bank_transfer => method.localized(l10n),
    };

/// Payment methods as large tappable cards, side by side when there is room
/// and stacked otherwise. It has no state: the page owns the selection.
class PaymentMethodPicker extends StatelessWidget {
  const PaymentMethodPicker({
    super.key,
    required this.methods,
    required this.selected,
    required this.enabled,
    required this.showOffReason,
    required this.onSelected,
  });

  /// The methods to show, in order.
  final List<PaymentMethod> methods;

  /// The chosen method; null means none.
  final PaymentMethod? selected;

  /// The methods that can be tapped.
  final Set<PaymentMethod> enabled;

  /// The disabled methods that show "not turned on" under their label (the
  /// server said no); a disabled method not listed here is only loading.
  final Set<PaymentMethod> showOffReason;

  final ValueChanged<PaymentMethod> onSelected;

  Widget _card(BuildContext context, PaymentMethod method) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isSelected = selected == method;
    final isEnabled = enabled.contains(method);
    final foreground = !isEnabled
        ? scheme.onSurface.withValues(alpha: 0.38)
        : isSelected
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    final reason = !isEnabled && showOffReason.contains(method);
    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      enabled: isEnabled,
      child: Material(
        color: isSelected ? scheme.primaryContainer : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isSelected ? scheme.primary : scheme.outlineVariant,
            width: isSelected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isEnabled ? () => onSelected(method) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Stack(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          paymentMethodIcon(method),
                          size: 36,
                          color: foreground,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          paymentMethodLabel(l10n, method),
                          textAlign: TextAlign.center,
                          style: text.titleMedium?.copyWith(color: foreground),
                        ),
                        if (reason) ...[
                          const SizedBox(height: 4),
                          Text(
                            l10n.customerTransferOff,
                            textAlign: TextAlign.center,
                            style: text.bodySmall?.copyWith(color: foreground),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (isSelected)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Icon(
                      Icons.check_circle,
                      size: 20,
                      color: scheme.primary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = methods.length;
        final cardWidth = (constraints.maxWidth - _gap * (count - 1)) / count;
        final sideBySide =
            cardWidth >=
            MediaQuery.textScalerOf(context).scale(paymentCardMinWidth);
        if (sideBySide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Expanded(child: _card(context, methods[i])),
                ],
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(height: _gap),
              _card(context, methods[i]),
            ],
          ],
        );
      },
    );
  }
}
