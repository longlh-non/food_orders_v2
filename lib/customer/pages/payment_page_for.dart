import 'package:flutter/widgets.dart';

import '../../shared/models/order.dart';
import 'payment_qr_page.dart';
import 'static_qr_payment_page.dart';

/// The payment page of transfer order [id]: [StaticQrPaymentPage] for the
/// no-amount transfer, [PaymentQrPage] for the old one. Not for cash orders.
Widget paymentPageFor(String id, PaymentMethod method) {
  assert(method != PaymentMethod.cash, 'a cash order has no payment page');
  return method == PaymentMethod.bank_transfer_static
      ? StaticQrPaymentPage(orderId: id)
      : PaymentQrPage(orderId: id);
}
