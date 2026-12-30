// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/l10n.dart';
import '../../shared/localized_labels.dart';
import '../../shared/models/order.dart';

/// The statuses staff may pick for [order] in "Đổi trạng thái" (SF14, SF16),
/// in enum order, without the current one. The backend stays the judge; this
/// only hides moves it would refuse.
///
/// - A `cancelled` order (final) and an [expired] card get none, so no
///   picker.
/// - `awaiting_payment` is offered for a `cash` order (it starts there, and
///   staff may move it back, owner decision A) and a `bank_transfer_static`
///   one (it has no deadline); never for the old `bank_transfer`, which gets
///   it only through POST.
/// - `paid` is offered for both transfer methods, never for cash.
List<OrderStatus> allowedTargets(Order order, {bool expired = false}) {
  if (expired || order.status == OrderStatus.cancelled) return const [];
  final method = order.paymentMethod;
  bool fits(OrderStatus target) => switch (target) {
    OrderStatus.awaiting_payment =>
      method == PaymentMethod.cash ||
          method == PaymentMethod.bank_transfer_static,
    OrderStatus.paid => method != PaymentMethod.cash,
    _ => true,
  };
  return [
    for (final target in OrderStatus.values)
      if (target != order.status && fits(target)) target,
  ];
}

/// Whether a move to [target] needs a confirmation first (SF12, SF14):
/// only the moves to `paid`, `finished` and `cancelled`.
bool needsConfirmation(OrderStatus target) =>
    target == OrderStatus.paid ||
    target == OrderStatus.finished ||
    target == OrderStatus.cancelled;

/// Asks before a move that ends in `paid` or `finished`:
/// one Yes / No dialog with the owner's sentence "Vui lòng kiểm tra nếu đơn
/// hàng đã được thanh toán" (SF18), plus the report note for `finished`.
/// Used by the main button, the picker and "Đã nhận chuyển khoản" on a
/// no-amount (`bank_transfer_static`) order, which ends in `paid`. True only
/// on Yes.
Future<bool> confirmCheckPaid(
  BuildContext context, {
  required OrderStatus target,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(target.localized(l10n)),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.orderCheckPaidNote),
          if (target == OrderStatus.finished) ...[
            const SizedBox(height: 8),
            Text(l10n.orderChangeStatusFinishedNote),
          ],
        ],
      ),
      actions: [
        // "Quay lại" in all three dialogs: a plain "Hủy" reads as "cancel
        // the order" here.
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.customerBack),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.commonConfirm),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// Asks before cancelling [order] (SF5, SF12): "Hủy đơn này?", for a
/// transfer order past `awaiting_payment` the note that the customer may
/// have paid (any refund is by hand), and always the line that a cancelled
/// order can't be changed back. Used by the cancel button and the picker.
/// True only on Yes.
Future<bool> confirmCancel(BuildContext context, Order order) async {
  final l10n = AppLocalizations.of(context)!;
  final mayHavePaid =
      order.paymentMethod != PaymentMethod.cash &&
      order.status != OrderStatus.awaiting_payment;
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.orderCancelConfirm),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mayHavePaid) ...[
            Text(l10n.orderCancelPaidNote),
            const SizedBox(height: 8),
          ],
          Text(l10n.orderCancelFinalNote),
        ],
      ),
      actions: [
        // "Quay lại", not "Hủy": next to "Hủy đơn", a plain "Hủy" would
        // read as "cancel the order".
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.customerBack),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.orderCancel),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// The "Đổi trạng thái" list: one row per status in [targets], with its
/// localized label. Returns the pick, or null when staff close it.
Future<OrderStatus?> pickStatus(
  BuildContext context,
  List<OrderStatus> targets,
) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<OrderStatus>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l10n.orderChangeStatus),
      children: [
        for (final target in targets)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(target),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(target.localized(l10n)),
            ),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l10n.customerBack,
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ),
      ],
    ),
  );
}
