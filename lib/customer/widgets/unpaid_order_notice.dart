// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/l10n.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';
import '../pages/payment_page_for.dart';

/// The last 4 characters of an order id, as the restaurant screen shows it,
/// so both sides can name an order the same way.
String shortOrderId(String id) =>
    id.length <= 4 ? id : id.substring(id.length - 4);

/// Says why the cart can't send an order: [orders] (unpaid transfers) are
/// still waiting for staff to confirm the money. Each one has a button to its
/// payment page, opened on top of the cart so going back keeps it.
class UnpaidOrderNotice extends StatelessWidget {
  const UnpaidOrderNotice({super.key, required this.orders});

  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    final style = theme.textTheme.bodyMedium?.copyWith(color: color);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A live region, so screen readers announce it when it appears.
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(l10n.customerUnpaidBlocksOrder, style: style),
          ),
          for (final order in orders) ...[
            const SizedBox(height: 12),
            Text(
              '#${shortOrderId(order.id)}: ${formatVnd(order.total)}',
              style: style?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(color: color),
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => paymentPageFor(order.id, order.paymentMethod),
                ),
              ),
              child: Text(
                l10n.customerUnpaidOpenPayment,
                // With the order number, so a screen reader can tell the
                // buttons of two orders apart.
                semanticsLabel:
                    '${l10n.customerUnpaidOpenPayment} '
                    '#${shortOrderId(order.id)}',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
