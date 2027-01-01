// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../../shared/localized_labels.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';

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
/// - `paid` is offered for every payment method. For cash this picker is the
///   only way the app reaches it (owner decision D14).
///
/// The page shows the picker only on cards that have left `awaiting_payment`.
List<OrderStatus> allowedTargets(Order order, {bool expired = false}) {
  if (expired || order.status == OrderStatus.cancelled) return const [];
  final method = order.paymentMethod;
  bool fits(OrderStatus target) => switch (target) {
    OrderStatus.awaiting_payment =>
      method == PaymentMethod.cash ||
          method == PaymentMethod.bank_transfer_static,
    _ => true,
  };
  return [
    for (final target in OrderStatus.values)
      if (target != order.status && fits(target)) target,
  ];
}

/// The items of [order] in one line, for the payment-received popup:
/// `2× Xôi thịt (+ Thêm chả, + Thêm trứng), 1× Trà đá`. Nothing is cut and
/// accents stay (unlike the customer's transfer note, which banks limit).
String orderItemsSummary(AppLocalizations l10n, Order order) => [
  for (final item in order.items)
    '${item.quantity}× ${item.name}'
        '${item.toppings.isEmpty ? '' : ' (${countedNames(item.toppings.map((t) => t.name), each: item.quantity > 1 ? l10n.toppingAmountEach : null).map((name) => '+ $name').join(', ')})'}',
].join(', ');

/// Asks "did you receive the payment?" for the unpaid [order] (its items,
/// total and customer), and lets staff choose where it goes next:
/// `preparing`, or `paid` for a transfer order only (cash gets `paid` only
/// from the picker, owner decision B2). Null when staff close it.
///
/// The customer's name is only shown here, never logged.
Future<OrderStatus?> confirmPaymentReceived(BuildContext context, Order order) {
  final l10n = AppLocalizations.of(context)!;
  final name = order.customerName.trim();
  return showDialog<OrderStatus>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      // On a phone the buttons are stacked; without this they nearly touch.
      actionsOverflowButtonSpacing: 12,
      content: Text(
        l10n.orderPaymentReceivedQuestion(
          orderItemsSummary(l10n, order),
          formatVnd(order.total),
          name.isEmpty ? l10n.orderCustomerNameMissing : name,
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(OrderStatus.preparing),
          child: Text(
            l10n.orderMoveToStatus(OrderStatus.preparing.localized(l10n)),
            textAlign: TextAlign.center,
          ),
        ),
        if (order.paymentMethod != PaymentMethod.cash)
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(OrderStatus.paid),
            child: Text(
              l10n.orderMoveToStatus(OrderStatus.paid.localized(l10n)),
              textAlign: TextAlign.center,
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
      ],
    ),
  );
}

/// One question with two buttons, [yes] first and [no] last. [notes] are
/// extra lines under the [question]; [destructive] paints [yes] in the error
/// colour. True only on [yes]; closing the dialog any other way is false.
Future<bool> _ask(
  BuildContext context, {
  required String question,
  required String yes,
  required String no,
  List<String> notes = const [],
  bool destructive = false,
}) async {
  final colors = Theme.of(context).colorScheme;
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(question),
          for (final note in notes) ...[const SizedBox(height: 8), Text(note)],
        ],
      ),
      actions: [
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                )
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(yes),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(no),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Asks before cancelling [order], with the owner's one question for every
/// cancel (the card's buttons and the picker), and the line that a cancelled
/// order can't be changed back. When the customer may already have paid (any
/// `paid` order, or a transfer in `preparing`) a note says that a
/// refund is by hand. True only on "Có".
Future<bool> confirmCancel(BuildContext context, Order order) {
  final l10n = AppLocalizations.of(context)!;
  final mayHavePaid =
      order.status == OrderStatus.paid ||
      (order.paymentMethod != PaymentMethod.cash &&
          order.status == OrderStatus.preparing);
  return _ask(
    context,
    question: l10n.orderCancelQuestion,
    notes: [
      if (mayHavePaid) l10n.orderCancelPaidNote,
      l10n.orderCancelFinalNote,
    ],
    yes: l10n.commonYes,
    no: l10n.commonNo,
    destructive: true,
  );
}

/// The payment method "Đổi phương thức thanh toán" switches [order] to: cash
/// becomes the no-amount transfer, both transfer kinds become cash.
PaymentMethod otherPaymentMethod(Order order) =>
    order.paymentMethod == PaymentMethod.cash
    ? PaymentMethod.bank_transfer_static
    : PaymentMethod.cash;

/// Asks before switching the payment method of the unpaid [order] to
/// [otherPaymentMethod]. True only on "Có".
Future<bool> confirmSwitchPaymentMethod(BuildContext context, Order order) {
  final l10n = AppLocalizations.of(context)!;
  return _ask(
    context,
    question: l10n.orderSwitchMethodQuestion(
      order.paymentMethod.localized(l10n),
      otherPaymentMethod(order).localized(l10n),
    ),
    yes: l10n.commonYes,
    no: l10n.commonNo,
  );
}

/// Asks before moving [order] to the picked [target] ("từ ... sang ..."). A
/// cancel has its own question, [confirmCancel]. True only on "Xác nhận".
Future<bool> confirmStatusChange(
  BuildContext context,
  Order order,
  OrderStatus target,
) {
  final l10n = AppLocalizations.of(context)!;
  return _ask(
    context,
    question: l10n.orderStatusChangeQuestion(
      order.status.localized(l10n),
      target.localized(l10n),
    ),
    yes: l10n.commonConfirm,
    no: l10n.commonCancel,
  );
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
