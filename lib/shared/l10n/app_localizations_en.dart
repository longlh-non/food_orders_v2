// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitleCustomer => 'Food Orders';

  @override
  String get appTitleRestaurant => 'Food Orders — Restaurant';

  @override
  String get statusAwaitingPayment => 'Awaiting payment';

  @override
  String get statusPreparing => 'Preparing';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get paymentCash => 'Cash';

  @override
  String get paymentBankTransfer => 'Bank transfer';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonSave => 'Save';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonDownload => 'Download';

  @override
  String get staffLoginTitle => 'Staff login';

  @override
  String get staffIdLabel => 'Staff ID';

  @override
  String get staffPasswordLabel => 'Staff password';

  @override
  String get staffPlainCharsError =>
      'Use plain letters, digits and symbols, no accents';

  @override
  String get staffWrongCredentials => 'Wrong staff ID or password';

  @override
  String get tooManyTriesLater => 'Too many wrong tries. Try again later.';

  @override
  String tooManyTriesWait(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Too many wrong tries. Try again in $seconds seconds.',
      one: 'Too many wrong tries. Try again in $seconds second.',
    );
    return '$_temp0';
  }

  @override
  String get exportTitle => 'Export month';

  @override
  String get exportMonthLabel => 'Month';

  @override
  String get exportReportLabel => 'Report type';

  @override
  String get exportSummaryOption => 'Daily summary report (Excel)';

  @override
  String get exportDetailOption =>
      'Details of every order in the month (Excel)';

  @override
  String get exportLinesOption => 'List of order lines (CSV)';

  @override
  String get exportDisabled => 'Export is turned off on the server';

  @override
  String get exportNotConfigured => 'Shop details are not set up on the server';

  @override
  String get exportFailed => 'Could not export the data. Try again.';

  @override
  String get ordersTitle => 'Incoming Orders';

  @override
  String get ordersEmpty => 'No orders yet. Waiting for customers…';

  @override
  String get ordersColumnHandled => 'Orders received';

  @override
  String get ordersColumnWaiting => 'Awaiting payment confirmation';

  @override
  String get ordersHandledEmpty => 'No orders received yet.';

  @override
  String get ordersWaitingEmpty => 'No orders awaiting payment confirmation.';

  @override
  String ordersWaitingCountSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count orders awaiting payment confirmation',
      one: '$count order awaiting payment confirmation',
    );
    return '$_temp0';
  }

  @override
  String get ordersEditMenuTooltip => 'Edit menu';

  @override
  String get ordersExportTooltip => 'Export month';

  @override
  String orderNewFrom(String customerName) {
    return 'New order from $customerName';
  }

  @override
  String orderNewFromWaitingTransfer(String customerName) {
    return 'New order from $customerName — awaiting bank transfer';
  }

  @override
  String get orderUpdateFailed => 'Couldn\'t update the order. Try again.';

  @override
  String orderCardTitle(String shortId, String customerName) {
    return 'Order #$shortId — $customerName';
  }

  @override
  String orderTotal(String total) {
    return 'Total: $total';
  }

  @override
  String get statusFinished => 'Served';

  @override
  String get orderMarkFinished => 'Mark served';

  @override
  String get orderCheckPaidNote =>
      'Please check whether the order has been paid';

  @override
  String get orderCancel => 'Cancel order';

  @override
  String get orderCancelConfirm => 'Cancel this order?';

  @override
  String get orderCancelPaidNote =>
      'The customer may have already paid. Handle any refund by hand, outside the app.';

  @override
  String get orderCancelFinalNote =>
      'A cancelled order cannot be changed back.';

  @override
  String get orderChangeStatus => 'Change status';

  @override
  String get orderChangeStatusFinishedNote =>
      'This changes the monthly report.';

  @override
  String get orderChangeStatusNotAllowed =>
      'This order\'s status cannot be changed.';

  @override
  String get orderChangeStatusCancelled =>
      'The order is cancelled and cannot be changed.';

  @override
  String get orderUnpaid => 'Not paid yet';

  @override
  String orderTransferContent(String reference) {
    return 'Transfer reference: $reference';
  }

  @override
  String get orderPaymentExpired => 'Payment expired';

  @override
  String get orderConfirmTransferReceived => 'Transfer received';

  @override
  String get orderConfirmCashReceived => 'Cash received';

  @override
  String get orderSwitchToCash => 'Switch to cash';

  @override
  String get payDisabled => 'This function is turned off on the server';

  @override
  String get payTryLater => 'Try again later.';

  @override
  String get payConflict => 'This order has already been handled';

  @override
  String get payFailed => 'Could not update. Try again.';

  @override
  String get menuEditTitle => 'Edit menu';

  @override
  String get menuLoadFailed => 'Could not load the menu.';

  @override
  String get menuEmpty => 'The menu is empty.';

  @override
  String get menuInStock => 'In stock';

  @override
  String get menuSoldOut => 'Sold out';

  @override
  String menuItemSubtitle(String price, String stock) {
    return '$price · $stock';
  }

  @override
  String menuEditPriceTooltip(String name) {
    return 'Edit price of $name';
  }

  @override
  String menuInStockSemantics(String name) {
    return 'In stock: $name';
  }

  @override
  String menuEditPriceTitle(String name) {
    return 'Edit price of $name';
  }

  @override
  String get menuPriceLabel => 'Price (VND)';

  @override
  String get menuPriceRangeError => 'Enter a whole number from 0 to 1,000,000';

  @override
  String get menuPriceInvalid =>
      'Invalid price. Enter a whole number from 0 to 1,000,000';

  @override
  String get menuEditingDisabled => 'Menu editing is turned off on the server';

  @override
  String get menuItemNotFound => 'Could not find this item. Reload the page.';

  @override
  String get menuSaveFailed => 'Could not save. Try again.';

  @override
  String get customerMenuTitle => 'Menu';

  @override
  String customerCartPriceChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The prices of $count items in your cart have changed.',
      one: 'The price of $count item in your cart has changed.',
    );
    return '$_temp0';
  }

  @override
  String customerCartRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count items are no longer on the menu and were removed from your cart.',
      one:
          '$count item is no longer on the menu and was removed from your cart.',
    );
    return '$_temp0';
  }

  @override
  String customerOrderStatusSnack(String shortId, String status) {
    return 'Order #$shortId: $status';
  }

  @override
  String customerOrderExpiredSnack(String shortId) {
    return 'Order #$shortId: payment expired';
  }

  @override
  String customerOrderNowTransferSnack(String id) {
    return 'Order #$id: the shop changed it to bank transfer, please pay';
  }

  @override
  String customerOrderNowCashSnack(String id) {
    return 'Order #$id: the shop changed it to cash';
  }

  @override
  String get customerMenuLoadFailed => 'Could not load the menu';

  @override
  String get customerCartTooltip => 'Cart';

  @override
  String get customerCategoryFood => 'Food';

  @override
  String get customerCategoryDrink => 'Drinks';

  @override
  String get customerCategorySnack => 'Light bites';

  @override
  String get customerCategoryNibble => 'Snacks';

  @override
  String get customerCategoryEmpty => 'No items in this category yet';

  @override
  String get customerYourOrders => 'Your orders';

  @override
  String get customerOrderExpired => 'Payment expired';

  @override
  String customerAddItem(String name) {
    return 'Add $name';
  }

  @override
  String customerAdded(String names) {
    return 'Added $names';
  }

  @override
  String get customerSoldOut => 'Sold out';

  @override
  String get customerCartTitle => 'Your cart';

  @override
  String get customerCartEmpty => 'Your cart is empty.';

  @override
  String customerPricePerItem(String price) {
    return '$price / item';
  }

  @override
  String get customerNameLabel => 'Your name';

  @override
  String get customerNameRequired => 'Please enter your name';

  @override
  String customerCartTotal(String total) {
    return 'Total: $total';
  }

  @override
  String get customerOrderFailed =>
      'Could not place your order. Please try again.';

  @override
  String get customerTransferOff => 'Bank transfer is not turned on';

  @override
  String customerCashOrderPlaced(String name) {
    return 'Thank you, $name! The shop has your order and will confirm your payment.';
  }

  @override
  String get customerToppingsTitle => 'Toppings';

  @override
  String get customerBack => 'Back';

  @override
  String customerEditItem(String name) {
    return 'Edit $name';
  }

  @override
  String get customerAddButton => 'Add';

  @override
  String get customerPayNotFound => 'Order not found.';

  @override
  String get customerPayChecking => 'Checking payment…';

  @override
  String get customerPayCancelled => 'Your order was cancelled.';

  @override
  String get customerPayReceived => 'Payment received. Thank you!';

  @override
  String get customerPayCashOrder => 'Your order will be paid in cash.';

  @override
  String get customerPayRecheck => 'Check again';

  @override
  String get customerBackToMenu => 'Back to menu';

  @override
  String get customerSwitchToCash => 'Switch to cash';

  @override
  String get customerPayInstruction =>
      'Please transfer within 5 minutes to keep your order.';

  @override
  String customerCountdown(String time) {
    return 'Time left $time';
  }

  @override
  String get customerBank => 'Bank';

  @override
  String get customerAccountNumber => 'Account number';

  @override
  String get customerAccountName => 'Account holder';

  @override
  String get customerAmount => 'Amount';

  @override
  String get customerTransferContent => 'Transfer reference';

  @override
  String get customerQrLoadFailed => 'Could not load the QR code.';

  @override
  String get customerCashHint =>
      'Switch to cash if you do not want to pay right now';

  @override
  String get customerPayChanged => 'Your order just changed, checking again';

  @override
  String get customerPayActionFailed => 'That did not work. Please try again.';

  @override
  String get customerPayTooLate =>
      'More than 15 minutes have passed. Please order again or tell the shop.';

  @override
  String get customerPayExpired =>
      'The payment time for your order has run out. Would you like to pay in cash instead?';

  @override
  String get customerPayTransferUnavailable =>
      'Bank transfer is temporarily unavailable';

  @override
  String get customerNewQr => 'Create a new QR code';

  @override
  String get customerQrSemantics => 'Bank transfer QR code';

  @override
  String get menuAddTooltip => 'Add item';

  @override
  String get menuAddTitle => 'Add a new item';

  @override
  String get menuAddAction => 'Add';

  @override
  String get menuAddNameLabel => 'Name';

  @override
  String get menuAddDescriptionLabel => 'Description (optional)';

  @override
  String get menuAddCategoryLabel => 'Category';

  @override
  String get menuAddCategoryRequired => 'Choose a category';

  @override
  String get menuAddAllowToppingsLabel => 'Allow toppings';

  @override
  String get menuAddImageLabel => 'Picture file name (optional)';

  @override
  String get menuAddImageHelp =>
      'The file must already be in the images folder on the server.';

  @override
  String get menuAddNameError => 'Enter a name, up to 100 characters';

  @override
  String get menuAddDescriptionError => 'Description: up to 500 characters';

  @override
  String get menuAddImageError =>
      'Not a valid file name. Use lowercase letters, digits and -, ending in .jpg, .jpeg, .png or .webp';

  @override
  String get menuAddDuplicate =>
      'An item with this name already exists in this category';

  @override
  String get menuFull => 'The menu is full, no more items can be added';

  @override
  String menuAddedSnack(String name) {
    return 'Added: $name';
  }

  @override
  String get staffLoginButton => 'Log in';

  @override
  String get staffLoginBusy => 'Logging in...';

  @override
  String get staffDeviceLabelLabel => 'Device name (optional)';

  @override
  String get staffDeviceLabelHint => 'e.g. Kitchen tablet';

  @override
  String get staffLoginDisabled => 'Staff login is not enabled on the server';

  @override
  String get staffLoginFailed => 'Could not log in. Please try again.';

  @override
  String get staffLogout => 'Log out';

  @override
  String get staffSessionEnded =>
      'Your session has ended. Please log in again.';

  @override
  String get exportPasswordNote =>
      'Enter the password again to export the file';

  @override
  String get paymentBankTransferStatic => 'Bank transfer';

  @override
  String get statusPaid => 'Paid';

  @override
  String paymentStaticMessage(String amount) {
    return 'Please transfer $amount to the account below or scan the code posted in the shop, then let the owner know. Thank you very much!';
  }

  @override
  String get paymentStaticDownload => 'Download QR code';

  @override
  String get paymentStaticDownloadFailed => 'Could not download the QR code';

  @override
  String get paymentStaticAwaitingStaff =>
      'After transferring, please tell the owner so the payment can be confirmed.';

  @override
  String get paymentStaticQrSemantics => 'The shop\'s transfer QR code';

  @override
  String paymentStaticReference(String items) {
    return 'Transfer note: $items';
  }

  @override
  String get paymentStaticReferenceCopy => 'Copy note';

  @override
  String get paymentStaticReferenceCopied => 'Copied';

  @override
  String get paymentStaticCopyFailed =>
      'Couldn\'t copy. Please type the content above in your transfer.';

  @override
  String get customerOrderMenuChanged =>
      'The menu has just changed (an item is sold out or a price changed). Please check your cart and order again.';

  @override
  String get customerOrderTooMany =>
      'You are ordering a bit too fast. Please try again in a few minutes.';

  @override
  String get customerTransferBusy =>
      'There are many unpaid transfer orders right now. Please choose cash or try again later.';

  @override
  String get customerOrderNotFoundHere =>
      'This order was not found on this device. Please ask the shop.';

  @override
  String get customerOrderMenuChangedDetail =>
      'The menu has just changed. Please check your cart and order again:';

  @override
  String customerChangeSoldOut(String name) {
    return '$name is sold out';
  }

  @override
  String customerChangePrice(String name, String from, String to) {
    return 'price of $name changed from $from → $to';
  }

  @override
  String customerChangeToppingGone(String name) {
    return '$name is no longer available';
  }

  @override
  String get customerPayMethodTitle => 'Payment method';

  @override
  String get customerPayTransferVietQr => 'Bank transfer (VietQR)';

  @override
  String get customerChooseMethodFirst => 'Please choose a payment method';

  @override
  String get customerCheckoutButton => 'Checkout';

  @override
  String get customerConfirmTitle => 'Confirm your order';

  @override
  String get customerConfirmPay => 'Pay';

  @override
  String get customerConfirmBack => 'Back to edit the order';

  @override
  String customerConfirmName(String name) {
    return 'Name: $name';
  }

  @override
  String customerConfirmLine(int quantity, String name) {
    return '$quantity × $name';
  }

  @override
  String get customerConfirmChangedTitle =>
      'Prices or items in your order changed since you chose them:';

  @override
  String customerConfirmChangedTotal(String total) {
    return 'New total: $total. Please review and confirm again.';
  }

  @override
  String customerOrderTotalDiffers(String total, String confirmed) {
    return 'The menu just changed, so the final total is $total, not the $confirmed you confirmed.';
  }

  @override
  String get paymentStaticQrTapToEnlarge => 'Tap the QR code to enlarge it';

  @override
  String get paymentStaticQrZoomHint => 'Use two fingers to zoom in or out';

  @override
  String get commonClose => 'Close';

  @override
  String get paymentStaticSaveShareHint =>
      'In your phone\'s share menu, choose to save the image to put the QR code in your photos.';

  @override
  String get paymentStaticSavedToDownloads =>
      'The QR code was saved to your browser\'s downloads. You can open it there and save it to your photos.';

  @override
  String get orderPaymentReceived => 'Payment received';

  @override
  String get orderCancelThisOrder => 'Cancel this order';

  @override
  String get orderCancelQuestion =>
      'Do you really want to cancel this order? Please check with the customer again.';

  @override
  String get commonYes => 'Yes';

  @override
  String get commonNo => 'No';

  @override
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  ) {
    return 'Have you received the payment for the order of $items, total $total, from customer $customer? Choose the new status for the order.';
  }

  @override
  String orderMoveToStatus(String status) {
    return 'Move to $status';
  }

  @override
  String get orderCustomerNameMissing => 'name not given';

  @override
  String orderStatusChangeQuestion(String from, String to) {
    return 'Are you sure you want to change the order status from $from to $to?';
  }

  @override
  String get orderSwitchPaymentMethod => 'Change payment method';

  @override
  String orderSwitchMethodQuestion(String current, String other) {
    return 'Do you want to change the payment method from $current to $other?';
  }

  @override
  String get orderSwitchStaticNotSetUp =>
      'The transfer QR code is not set up on the server';

  @override
  String get customerUnpaidBlocksOrder =>
      'You have an order waiting for payment. You can place a new order once the shop confirms it has received the money. If you have already paid or want to cancel that order, please tell the shop.';

  @override
  String get customerUnpaidOpenPayment => 'Open payment page';

  @override
  String customerIncreaseAmount(String name) {
    return 'Increase amount: $name';
  }

  @override
  String customerDecreaseAmount(String name) {
    return 'Decrease amount: $name';
  }

  @override
  String customerToppingLimit(int max) {
    return 'At most $max toppings per dish';
  }

  @override
  String get toppingAmountEach => 'each';

  @override
  String get customerChangeDish => 'Edit dish';
}
