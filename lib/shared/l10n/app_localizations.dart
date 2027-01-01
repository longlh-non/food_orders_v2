import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_lo.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('ja'),
    Locale('ko'),
    Locale('lo'),
    Locale('ru'),
    Locale('vi'),
    Locale('zh'),
  ];

  /// Title of the customer app (browser tab, task switcher).
  ///
  /// In vi, this message translates to:
  /// **'Đặt Món'**
  String get appTitleCustomer;

  /// Title of the restaurant (staff) app.
  ///
  /// In vi, this message translates to:
  /// **'Đặt Món — Nhà hàng'**
  String get appTitleRestaurant;

  /// Order status chip: waiting for the customer to pay.
  ///
  /// In vi, this message translates to:
  /// **'Chờ thanh toán'**
  String get statusAwaitingPayment;

  /// Order status chip: the kitchen is preparing the order.
  ///
  /// In vi, this message translates to:
  /// **'Đang chuẩn bị'**
  String get statusPreparing;

  /// Order status chip: cancelled.
  ///
  /// In vi, this message translates to:
  /// **'Đã hủy'**
  String get statusCancelled;

  /// Payment method label: cash.
  ///
  /// In vi, this message translates to:
  /// **'Tiền mặt'**
  String get paymentCash;

  /// Payment method label: bank transfer.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển khoản'**
  String get paymentBankTransfer;

  /// Button: close a dialog without doing anything.
  ///
  /// In vi, this message translates to:
  /// **'Hủy'**
  String get commonCancel;

  /// Button: confirm a dialog.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận'**
  String get commonConfirm;

  /// Button: save a change.
  ///
  /// In vi, this message translates to:
  /// **'Lưu'**
  String get commonSave;

  /// Button: try a failed action again.
  ///
  /// In vi, this message translates to:
  /// **'Thử lại'**
  String get commonRetry;

  /// Button: download the file.
  ///
  /// In vi, this message translates to:
  /// **'Tải xuống'**
  String get commonDownload;

  /// Title of the staff login dialog.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập nhân viên'**
  String get staffLoginTitle;

  /// Field label: staff ID.
  ///
  /// In vi, this message translates to:
  /// **'Mã nhân viên'**
  String get staffIdLabel;

  /// Field label: staff password.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu nhân viên'**
  String get staffPasswordLabel;

  /// Error: the staff ID or password has characters browsers cannot send in a header.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ dùng chữ không dấu, số và ký hiệu thông thường'**
  String get staffPlainCharsError;

  /// Error: wrong staff ID or password.
  ///
  /// In vi, this message translates to:
  /// **'Sai mã nhân viên hoặc mật khẩu'**
  String get staffWrongCredentials;

  /// Error: too many wrong staff logins, no wait time known.
  ///
  /// In vi, this message translates to:
  /// **'Thử sai quá nhiều lần. Vui lòng thử lại sau.'**
  String get tooManyTriesLater;

  /// Error: too many wrong staff logins; {seconds} is how long to wait.
  ///
  /// In vi, this message translates to:
  /// **'Thử sai quá nhiều lần. Thử lại sau {seconds} giây.'**
  String tooManyTriesWait(int seconds);

  /// Title of the export-month dialog.
  ///
  /// In vi, this message translates to:
  /// **'Xuất đơn hàng theo tháng'**
  String get exportTitle;

  /// Field label: month to export.
  ///
  /// In vi, this message translates to:
  /// **'Tháng'**
  String get exportMonthLabel;

  /// Field label: which report to export.
  ///
  /// In vi, this message translates to:
  /// **'Loại báo cáo'**
  String get exportReportLabel;

  /// Report choice: daily summary spreadsheet.
  ///
  /// In vi, this message translates to:
  /// **'Báo cáo tổng hợp theo ngày (Excel)'**
  String get exportSummaryOption;

  /// Report choice: one row per order for the month.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết từng đơn trong tháng (Excel)'**
  String get exportDetailOption;

  /// Report choice: one row per order line (CSV).
  ///
  /// In vi, this message translates to:
  /// **'Danh sách dòng món (CSV)'**
  String get exportLinesOption;

  /// Error: the server has staff export switched off.
  ///
  /// In vi, this message translates to:
  /// **'Chức năng xuất dữ liệu đang tắt trên máy chủ'**
  String get exportDisabled;

  /// Error: the shop details are not set up on the server.
  ///
  /// In vi, this message translates to:
  /// **'Chưa cài đặt thông tin quán trên máy chủ'**
  String get exportNotConfigured;

  /// Error: the export failed; try again.
  ///
  /// In vi, this message translates to:
  /// **'Không thể xuất dữ liệu. Thử lại.'**
  String get exportFailed;

  /// Title of the restaurant orders screen.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách đơn hàng'**
  String get ordersTitle;

  /// Message when there are no orders yet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có đơn hàng nào. Đang chờ khách…'**
  String get ordersEmpty;

  /// Orders screen: header of the left column, and the first tab on a narrow screen: orders the shop has taken on (preparing, paid, served or cancelled).
  ///
  /// In vi, this message translates to:
  /// **'Đơn đã nhận'**
  String get ordersColumnHandled;

  /// Orders screen: header of the right column, and the second tab on a narrow screen: orders whose payment staff still have to confirm. Keep it short.
  ///
  /// In vi, this message translates to:
  /// **'Chờ xác nhận thanh toán'**
  String get ordersColumnWaiting;

  /// Orders screen: message in the left column when it has no orders.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có đơn nào đã nhận.'**
  String get ordersHandledEmpty;

  /// Orders screen: message in the right column when it has no orders.
  ///
  /// In vi, this message translates to:
  /// **'Không có đơn nào chờ xác nhận thanh toán.'**
  String get ordersWaitingEmpty;

  /// Screen-reader label of the red count circle: {count} orders are waiting for payment confirmation.
  ///
  /// In vi, this message translates to:
  /// **'{count, plural, other{{count} đơn chờ xác nhận thanh toán}}'**
  String ordersWaitingCountSemantics(int count);

  /// Tooltip of the app-bar button that opens the menu editor.
  ///
  /// In vi, this message translates to:
  /// **'Chỉnh sửa thực đơn'**
  String get ordersEditMenuTooltip;

  /// Tooltip of the app-bar button that opens the export dialog.
  ///
  /// In vi, this message translates to:
  /// **'Xuất đơn hàng theo tháng'**
  String get ordersExportTooltip;

  /// Snackbar: a new order arrived from {customerName}.
  ///
  /// In vi, this message translates to:
  /// **'Đơn mới từ {customerName}'**
  String orderNewFrom(String customerName);

  /// Snackbar: a new order from {customerName} that still waits for a bank transfer.
  ///
  /// In vi, this message translates to:
  /// **'Đơn mới từ {customerName} — chờ chuyển khoản'**
  String orderNewFromWaitingTransfer(String customerName);

  /// Snackbar: changing an order status failed.
  ///
  /// In vi, this message translates to:
  /// **'Không thể cập nhật đơn hàng. Thử lại.'**
  String get orderUpdateFailed;

  /// Title of an order card; {shortId} is the last 4 characters of the order id.
  ///
  /// In vi, this message translates to:
  /// **'Đơn #{shortId} — {customerName}'**
  String orderCardTitle(String shortId, String customerName);

  /// Total of an order; {total} is already formatted money (for example 25.000 VNĐ).
  ///
  /// In vi, this message translates to:
  /// **'Tổng: {total}'**
  String orderTotal(String total);

  /// Order status: the order has been served to the customer (the end of a normal order).
  ///
  /// In vi, this message translates to:
  /// **'Đã phục vụ'**
  String get statusFinished;

  /// Button: staff mark an order as served.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu đã phục vụ'**
  String get orderMarkFinished;

  /// Note on a card staff must check: please check whether the order has been paid.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng kiểm tra nếu đơn hàng đã được thanh toán'**
  String get orderCheckPaidNote;

  /// Button: staff cancel an order.
  ///
  /// In vi, this message translates to:
  /// **'Hủy đơn'**
  String get orderCancel;

  /// Dialog title: confirm cancelling this order.
  ///
  /// In vi, this message translates to:
  /// **'Hủy đơn này?'**
  String get orderCancelConfirm;

  /// Dialog line: the customer may already have paid; any refund is handled by hand outside the app.
  ///
  /// In vi, this message translates to:
  /// **'Khách có thể đã thanh toán. Nếu có hoàn tiền, hãy xử lý thủ công ngoài ứng dụng.'**
  String get orderCancelPaidNote;

  /// Dialog line: a cancelled order cannot be changed back.
  ///
  /// In vi, this message translates to:
  /// **'Đơn đã hủy không thể đổi lại.'**
  String get orderCancelFinalNote;

  /// Button and dialog title: staff change an order status.
  ///
  /// In vi, this message translates to:
  /// **'Đổi trạng thái'**
  String get orderChangeStatus;

  /// Second line in the served confirmation dialog: this changes the monthly report.
  ///
  /// In vi, this message translates to:
  /// **'Thao tác này sẽ thay đổi báo cáo tháng.'**
  String get orderChangeStatusFinishedNote;

  /// Snackbar: the server refused this status change for this order.
  ///
  /// In vi, this message translates to:
  /// **'Không thể đổi trạng thái đơn này.'**
  String get orderChangeStatusNotAllowed;

  /// Snackbar: the order is cancelled and cannot be changed.
  ///
  /// In vi, this message translates to:
  /// **'Đơn đã bị hủy nên không thể thay đổi.'**
  String get orderChangeStatusCancelled;

  /// Text on an order card that has not been paid yet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa thanh toán'**
  String get orderUnpaid;

  /// Text on an unpaid transfer order: the transfer content (reference) the customer must type, for example DH482913.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung chuyển khoản: {reference}'**
  String orderTransferContent(String reference);

  /// Text on an order whose payment window ran out.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn thanh toán'**
  String get orderPaymentExpired;

  /// Button: staff confirm the bank transfer arrived.
  ///
  /// In vi, this message translates to:
  /// **'Đã nhận chuyển khoản'**
  String get orderConfirmTransferReceived;

  /// Button: staff confirm they were given the cash for this order; it then goes to the kitchen.
  ///
  /// In vi, this message translates to:
  /// **'Đã nhận tiền mặt'**
  String get orderConfirmCashReceived;

  /// Button: staff switch an unpaid transfer order to cash.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển sang tiền mặt'**
  String get orderSwitchToCash;

  /// Snackbar: the payment action is switched off on the server.
  ///
  /// In vi, this message translates to:
  /// **'Chức năng đang tắt trên máy chủ'**
  String get payDisabled;

  /// Snackbar: too many wrong staff logins, try later.
  ///
  /// In vi, this message translates to:
  /// **'Thử lại sau.'**
  String get payTryLater;

  /// Snackbar: another device already handled this order.
  ///
  /// In vi, this message translates to:
  /// **'Đơn này đã được xử lý'**
  String get payConflict;

  /// Snackbar: a payment action failed.
  ///
  /// In vi, this message translates to:
  /// **'Không thể cập nhật. Thử lại.'**
  String get payFailed;

  /// Title of the menu editing screen.
  ///
  /// In vi, this message translates to:
  /// **'Chỉnh sửa thực đơn'**
  String get menuEditTitle;

  /// Error: the menu could not be loaded.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được thực đơn.'**
  String get menuLoadFailed;

  /// Message when the menu has no items.
  ///
  /// In vi, this message translates to:
  /// **'Thực đơn đang trống.'**
  String get menuEmpty;

  /// Stock text of a menu item that is available.
  ///
  /// In vi, this message translates to:
  /// **'Còn hàng'**
  String get menuInStock;

  /// Stock text of a menu item that is sold out.
  ///
  /// In vi, this message translates to:
  /// **'Hết hàng'**
  String get menuSoldOut;

  /// Second line of a menu row: {price} is formatted money, {stock} is the stock text.
  ///
  /// In vi, this message translates to:
  /// **'{price} · {stock}'**
  String menuItemSubtitle(String price, String stock);

  /// Tooltip of the edit-price button of the menu item {name}.
  ///
  /// In vi, this message translates to:
  /// **'Sửa giá {name}'**
  String menuEditPriceTooltip(String name);

  /// Screen-reader label of the in-stock switch of the menu item {name}.
  ///
  /// In vi, this message translates to:
  /// **'Còn hàng: {name}'**
  String menuInStockSemantics(String name);

  /// Title of the edit-price dialog for the menu item {name}.
  ///
  /// In vi, this message translates to:
  /// **'Sửa giá {name}'**
  String menuEditPriceTitle(String name);

  /// Field label: price in Vietnamese đồng.
  ///
  /// In vi, this message translates to:
  /// **'Giá (VNĐ)'**
  String get menuPriceLabel;

  /// Error under the price field: not a whole number from 0 to 1,000,000.
  ///
  /// In vi, this message translates to:
  /// **'Nhập số nguyên từ 0 đến 1.000.000'**
  String get menuPriceRangeError;

  /// Error after a save: the server refused the price.
  ///
  /// In vi, this message translates to:
  /// **'Giá không hợp lệ. Nhập số nguyên từ 0 đến 1.000.000'**
  String get menuPriceInvalid;

  /// Error: menu editing is switched off on the server.
  ///
  /// In vi, this message translates to:
  /// **'Chức năng sửa thực đơn đang tắt trên máy chủ'**
  String get menuEditingDisabled;

  /// Error: the menu item no longer exists on the server.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy món này. Hãy tải lại trang.'**
  String get menuItemNotFound;

  /// Error: the menu change could not be saved.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được. Thử lại.'**
  String get menuSaveFailed;

  /// Customer menu page title.
  ///
  /// In vi, this message translates to:
  /// **'Thực đơn'**
  String get customerMenuTitle;

  /// Snackbar note after a menu reload: prices of {count} cart lines changed.
  ///
  /// In vi, this message translates to:
  /// **'{count, plural, other{Giá của {count} món trong giỏ hàng đã thay đổi.}}'**
  String customerCartPriceChanged(int count);

  /// Snackbar note after a menu reload: {count} cart lines left the menu and were removed.
  ///
  /// In vi, this message translates to:
  /// **'{count, plural, other{{count} món không còn trong thực đơn và đã bị xóa khỏi giỏ hàng.}}'**
  String customerCartRemoved(int count);

  /// Snackbar when a tracked order changes status; {shortId} is the last 4 characters of the order id, {status} the new status label.
  ///
  /// In vi, this message translates to:
  /// **'Đơn #{shortId}: {status}'**
  String customerOrderStatusSnack(String shortId, String status);

  /// Snackbar when a tracked transfer order expired unpaid.
  ///
  /// In vi, this message translates to:
  /// **'Đơn #{shortId}: hết hạn thanh toán'**
  String customerOrderExpiredSnack(String shortId);

  /// Snackbar when the shop changed an unpaid cash order to bank transfer; {id} is the last 4 characters of the order id.
  ///
  /// In vi, this message translates to:
  /// **'Đơn #{id}: quán đã đổi sang chuyển khoản, vui lòng thanh toán'**
  String customerOrderNowTransferSnack(String id);

  /// Snackbar when the shop changed an unpaid bank transfer order to cash; {id} is the last 4 characters of the order id.
  ///
  /// In vi, this message translates to:
  /// **'Đơn #{id}: quán đã đổi sang tiền mặt'**
  String customerOrderNowCashSnack(String id);

  /// Menu page: the menu could not be loaded.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được thực đơn'**
  String get customerMenuLoadFailed;

  /// Tooltip of the round cart button on the menu page.
  ///
  /// In vi, this message translates to:
  /// **'Giỏ hàng'**
  String get customerCartTooltip;

  /// Menu tab: main dishes.
  ///
  /// In vi, this message translates to:
  /// **'Đồ ăn'**
  String get customerCategoryFood;

  /// Menu tab: drinks.
  ///
  /// In vi, this message translates to:
  /// **'Đồ uống'**
  String get customerCategoryDrink;

  /// Menu tab: light bites (Ăn nhẹ).
  ///
  /// In vi, this message translates to:
  /// **'Ăn nhẹ'**
  String get customerCategorySnack;

  /// Menu tab: snacks (Ăn vặt).
  ///
  /// In vi, this message translates to:
  /// **'Ăn vặt'**
  String get customerCategoryNibble;

  /// Menu page: the chosen tab has no items.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có món nào trong mục này'**
  String get customerCategoryEmpty;

  /// Title of the banner listing the customer's active orders.
  ///
  /// In vi, this message translates to:
  /// **'Đơn của bạn'**
  String get customerYourOrders;

  /// Order line in the banner: the unpaid transfer order expired.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn thanh toán'**
  String get customerOrderExpired;

  /// Tooltip of the + button and title of the add dialog; {name} is the dish name.
  ///
  /// In vi, this message translates to:
  /// **'Thêm {name}'**
  String customerAddItem(String name);

  /// Snackbar after adding to the cart; {names} is one name or "dish + drink".
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm {names}'**
  String customerAdded(String names);

  /// Pill over a sold-out menu tile, and subtitle in the add dialog.
  ///
  /// In vi, this message translates to:
  /// **'Hết hàng'**
  String get customerSoldOut;

  /// Cart page title.
  ///
  /// In vi, this message translates to:
  /// **'Giỏ hàng của bạn'**
  String get customerCartTitle;

  /// Cart page: nothing in the cart.
  ///
  /// In vi, this message translates to:
  /// **'Giỏ hàng trống.'**
  String get customerCartEmpty;

  /// Cart line: price of one unit; {price} is already formatted.
  ///
  /// In vi, this message translates to:
  /// **'{price} / món'**
  String customerPricePerItem(String price);

  /// Cart page: label of the name field.
  ///
  /// In vi, this message translates to:
  /// **'Tên của bạn'**
  String get customerNameLabel;

  /// Cart page: snackbar when the name is empty.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập tên của bạn'**
  String get customerNameRequired;

  /// Cart page: the total; {total} is already formatted.
  ///
  /// In vi, this message translates to:
  /// **'Tổng cộng: {total}'**
  String customerCartTotal(String total);

  /// Cart page: the order could not be sent.
  ///
  /// In vi, this message translates to:
  /// **'Không thể đặt hàng. Vui lòng thử lại.'**
  String get customerOrderFailed;

  /// Cart page: bank transfer is not set up on the server.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển khoản chưa được bật'**
  String get customerTransferOff;

  /// Thank-you snackbar after a cash order was accepted; the shop still has to confirm the cash. {name} is the customer name.
  ///
  /// In vi, this message translates to:
  /// **'Cảm ơn {name}! Quán đã nhận đơn và sẽ xác nhận thanh toán của bạn.'**
  String customerCashOrderPlaced(String name);

  /// Add dialog: heading of the toppings list.
  ///
  /// In vi, this message translates to:
  /// **'Topping'**
  String get customerToppingsTitle;

  /// Button: go back without doing it.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại'**
  String get customerBack;

  /// Cart: title of the dialog that changes a line, and the label of its pencil icon; {name} is the dish name.
  ///
  /// In vi, this message translates to:
  /// **'Sửa {name}'**
  String customerEditItem(String name);

  /// Add dialog: confirm adding to the cart.
  ///
  /// In vi, this message translates to:
  /// **'Thêm'**
  String get customerAddButton;

  /// Payment page: the order is not in the list.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy đơn hàng.'**
  String get customerPayNotFound;

  /// Payment page: waiting for the server to settle an overdue order.
  ///
  /// In vi, this message translates to:
  /// **'Đang kiểm tra thanh toán…'**
  String get customerPayChecking;

  /// Payment page: the order was cancelled by the shop.
  ///
  /// In vi, this message translates to:
  /// **'Đơn của bạn đã bị hủy.'**
  String get customerPayCancelled;

  /// Payment page: payment received.
  ///
  /// In vi, this message translates to:
  /// **'Đã nhận thanh toán. Cảm ơn bạn!'**
  String get customerPayReceived;

  /// Payment page: the order is paid in cash.
  ///
  /// In vi, this message translates to:
  /// **'Đơn của bạn sẽ được thanh toán bằng tiền mặt.'**
  String get customerPayCashOrder;

  /// Payment page: button to read the order again.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra lại'**
  String get customerPayRecheck;

  /// Payment page: button back to the menu.
  ///
  /// In vi, this message translates to:
  /// **'Về menu'**
  String get customerBackToMenu;

  /// Payment page: switch the order to cash.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển sang tiền mặt'**
  String get customerSwitchToCash;

  /// Payment page: instruction above the QR.
  ///
  /// In vi, this message translates to:
  /// **'Hãy chuyển khoản trong vòng 5 phút để giữ đơn.'**
  String get customerPayInstruction;

  /// Payment page: countdown; {time} is mm:ss.
  ///
  /// In vi, this message translates to:
  /// **'Còn lại {time}'**
  String customerCountdown(String time);

  /// Payment page: label of the bank name.
  ///
  /// In vi, this message translates to:
  /// **'Ngân hàng'**
  String get customerBank;

  /// Payment page: label of the account number.
  ///
  /// In vi, this message translates to:
  /// **'Số tài khoản'**
  String get customerAccountNumber;

  /// Payment page: label of the account holder.
  ///
  /// In vi, this message translates to:
  /// **'Chủ tài khoản'**
  String get customerAccountName;

  /// Payment page: label of the amount.
  ///
  /// In vi, this message translates to:
  /// **'Số tiền'**
  String get customerAmount;

  /// Payment page: label of the transfer reference.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung chuyển khoản'**
  String get customerTransferContent;

  /// Payment page: the QR could not be loaded.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được mã QR.'**
  String get customerQrLoadFailed;

  /// Payment page: hint above the switch-to-cash button.
  ///
  /// In vi, this message translates to:
  /// **'Đổi sang thanh toán tiền mặt nếu bạn chưa muốn thanh toán luôn'**
  String get customerCashHint;

  /// Payment page: the order changed while an action ran.
  ///
  /// In vi, this message translates to:
  /// **'Đơn vừa thay đổi, đang kiểm tra lại'**
  String get customerPayChanged;

  /// Payment page: a customer action failed.
  ///
  /// In vi, this message translates to:
  /// **'Không thực hiện được. Vui lòng thử lại.'**
  String get customerPayActionFailed;

  /// Payment page: more than 15 minutes since the expiry.
  ///
  /// In vi, this message translates to:
  /// **'Đã quá 15 phút. Hãy đặt lại đơn hoặc báo cho quán.'**
  String get customerPayTooLate;

  /// Payment page: the payment time ran out; ask what to do.
  ///
  /// In vi, this message translates to:
  /// **'Đơn của bạn đã hết hạn thanh toán. Bạn có muốn chuyển sang thanh toán tiền mặt không?'**
  String get customerPayExpired;

  /// Payment page: renewing the QR failed because transfer is off.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển khoản tạm thời không dùng được'**
  String get customerPayTransferUnavailable;

  /// Payment page: ask for a fresh QR code.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mã QR mới'**
  String get customerNewQr;

  /// Payment page: screen reader label of the QR.
  ///
  /// In vi, this message translates to:
  /// **'Mã QR chuyển khoản'**
  String get customerQrSemantics;

  /// Tooltip of the app bar button that opens the add-item form.
  ///
  /// In vi, this message translates to:
  /// **'Thêm món'**
  String get menuAddTooltip;

  /// Title of the add-item form.
  ///
  /// In vi, this message translates to:
  /// **'Thêm món mới'**
  String get menuAddTitle;

  /// Button: add the new item to the menu.
  ///
  /// In vi, this message translates to:
  /// **'Thêm'**
  String get menuAddAction;

  /// Field label: name of the new menu item.
  ///
  /// In vi, this message translates to:
  /// **'Tên món'**
  String get menuAddNameLabel;

  /// Field label: optional description of the new item.
  ///
  /// In vi, this message translates to:
  /// **'Mô tả (không bắt buộc)'**
  String get menuAddDescriptionLabel;

  /// Dropdown label: category of the new item.
  ///
  /// In vi, this message translates to:
  /// **'Mục'**
  String get menuAddCategoryLabel;

  /// Error under the category dropdown: nothing chosen yet.
  ///
  /// In vi, this message translates to:
  /// **'Hãy chọn một mục'**
  String get menuAddCategoryRequired;

  /// Switch label: the new food can take toppings. Shown only for food.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép thêm topping'**
  String get menuAddAllowToppingsLabel;

  /// Field label: optional picture file name.
  ///
  /// In vi, this message translates to:
  /// **'Tên tệp ảnh (không bắt buộc)'**
  String get menuAddImageLabel;

  /// Hint under the picture field: the file must already be in the images folder on the server.
  ///
  /// In vi, this message translates to:
  /// **'Tệp ảnh phải có sẵn trong thư mục ảnh trên máy chủ.'**
  String get menuAddImageHelp;

  /// Error under the name field: empty, longer than 100 characters, or has control characters.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên món, tối đa 100 ký tự'**
  String get menuAddNameError;

  /// Error under the description field: longer than 500 characters or has control characters.
  ///
  /// In vi, this message translates to:
  /// **'Mô tả tối đa 500 ký tự'**
  String get menuAddDescriptionError;

  /// Error under the picture field: not a valid file name (lowercase letters, digits and -, ending .jpg, .jpeg, .png or .webp).
  ///
  /// In vi, this message translates to:
  /// **'Tên tệp không hợp lệ. Chỉ dùng chữ thường, số và dấu -, đuôi .jpg, .jpeg, .png hoặc .webp'**
  String get menuAddImageError;

  /// Error: an item with that name already exists in that category.
  ///
  /// In vi, this message translates to:
  /// **'Đã có món trùng tên trong mục này'**
  String get menuAddDuplicate;

  /// Error: the menu already has the most items it can hold.
  ///
  /// In vi, this message translates to:
  /// **'Thực đơn đã đầy, không thêm được món nữa'**
  String get menuFull;

  /// Snack bar after adding: {name} is the name of the new item.
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm: {name}'**
  String menuAddedSnack(String name);

  /// Button: submit the staff login form.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get staffLoginButton;

  /// Shown on the login button while the login request is in flight.
  ///
  /// In vi, this message translates to:
  /// **'Đang đăng nhập...'**
  String get staffLoginBusy;

  /// Field label: the optional device label sent with staff login.
  ///
  /// In vi, this message translates to:
  /// **'Tên thiết bị (không bắt buộc)'**
  String get staffDeviceLabelLabel;

  /// Hint text inside the device label field.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: Tablet bếp'**
  String get staffDeviceLabelHint;

  /// Error: the server answered 403, staff routes are disabled.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ chưa bật đăng nhập nhân viên'**
  String get staffLoginDisabled;

  /// Generic login failure: no answer from the server, or an unexpected reply.
  ///
  /// In vi, this message translates to:
  /// **'Không đăng nhập được, vui lòng thử lại'**
  String get staffLoginFailed;

  /// Button and tooltip: end the current staff session.
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất'**
  String get staffLogout;

  /// Shown on the login screen after a 401 on a staff action or the 16-hour session expiry.
  ///
  /// In vi, this message translates to:
  /// **'Phiên đăng nhập đã hết, vui lòng đăng nhập lại'**
  String get staffSessionEnded;

  /// Line on the export dialog: the export always asks for the staff password, even when signed in.
  ///
  /// In vi, this message translates to:
  /// **'Nhập lại mật khẩu để xuất file'**
  String get exportPasswordNote;

  /// Payment method: transfer by scanning the shop's own QR image (no amount in the code). Cart choice and the restaurant card.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển khoản'**
  String get paymentBankTransferStatic;

  /// Order status: the money was received and the order is in the kitchen queue.
  ///
  /// In vi, this message translates to:
  /// **'Đã thanh toán'**
  String get statusPaid;

  /// No-amount transfer page: the owner's message, verbatim. {amount} is already formatted (e.g. 25.000 VNĐ).
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng chuyển khoản {amount} vào tài khoản dưới đây hoặc quét mã được dán tại quán sau đó thông báo với chủ quán. Rất chân thành cảm ơn!'**
  String paymentStaticMessage(String amount);

  /// No-amount transfer page: button that saves the QR image file.
  ///
  /// In vi, this message translates to:
  /// **'Tải mã QR'**
  String get paymentStaticDownload;

  /// No-amount transfer page: the QR image file could not be saved.
  ///
  /// In vi, this message translates to:
  /// **'Không tải xuống được mã QR'**
  String get paymentStaticDownloadFailed;

  /// No-amount transfer page: tell the shop after paying, so staff confirm.
  ///
  /// In vi, this message translates to:
  /// **'Sau khi chuyển khoản, hãy báo với chủ quán để xác nhận.'**
  String get paymentStaticAwaitingStaff;

  /// No-amount transfer page: screen reader label of the QR image.
  ///
  /// In vi, this message translates to:
  /// **'Mã QR chuyển khoản của quán'**
  String get paymentStaticQrSemantics;

  /// No-amount transfer page: the transfer note line. {items} is the order items without accents, e.g. 2 Xoi thit, 1 Tra da.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung chuyển khoản: {items}'**
  String paymentStaticReference(String items);

  /// No-amount transfer page: button that copies the transfer note (the items only).
  ///
  /// In vi, this message translates to:
  /// **'Sao chép nội dung'**
  String get paymentStaticReferenceCopy;

  /// No-amount transfer page: shown after the note was copied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép'**
  String get paymentStaticReferenceCopied;

  /// No-amount transfer page: shown when the note could not be copied in any way (e.g. a browser that blocks the clipboard). Asks the customer to type the note by hand.
  ///
  /// In vi, this message translates to:
  /// **'Không sao chép được. Vui lòng tự gõ nội dung trên khi chuyển khoản.'**
  String get paymentStaticCopyFailed;

  /// Cart: shown when the server answers 409 (a menu item sold out or its price changed). Asks the customer to check the cart and order again.
  ///
  /// In vi, this message translates to:
  /// **'Thực đơn vừa thay đổi (có món hết hoặc đổi giá). Vui lòng kiểm tra lại giỏ hàng rồi đặt lại.'**
  String get customerOrderMenuChanged;

  /// Cart: shown when the server answers 429 (too many orders from this browser). Asks the customer to wait a few minutes.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đặt đơn hơi nhanh. Vui lòng thử lại sau ít phút.'**
  String get customerOrderTooMany;

  /// Cart: shown when the server answers 503 because too many bank-transfer orders are unpaid. Suggests cash or trying later.
  ///
  /// In vi, this message translates to:
  /// **'Hiện có nhiều đơn chuyển khoản chưa thanh toán. Vui lòng chọn tiền mặt hoặc thử lại sau.'**
  String get customerTransferBusy;

  /// Payment pages: shown when the server answers 404 for an order key this browser holds (the order is not on this device). Tells the customer to ask the shop.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy đơn này trên thiết bị. Vui lòng hỏi chủ quán.'**
  String get customerOrderNotFoundHere;

  /// Cart: heading shown above the list of what changed, after the server answers 409. Ends with a colon; the lines follow.
  ///
  /// In vi, this message translates to:
  /// **'Thực đơn vừa thay đổi. Vui lòng kiểm tra lại giỏ hàng rồi đặt lại:'**
  String get customerOrderMenuChangedDetail;

  /// Cart, one line of the list: {name} is sold out or no longer on the menu.
  ///
  /// In vi, this message translates to:
  /// **'{name} đã hết'**
  String customerChangeSoldOut(String name);

  /// Cart, one line of the list: the price of {name} changed from {from} to {to}; both already formatted as prices. {name} may be a dish or a topping.
  ///
  /// In vi, this message translates to:
  /// **'giá {name} đổi từ {from} → {to}'**
  String customerChangePrice(String name, String from, String to);

  /// Cart, one line of the list: the topping {name} is no longer available (gone, or the dish takes no toppings now).
  ///
  /// In vi, this message translates to:
  /// **'{name} không còn'**
  String customerChangeToppingGone(String name);

  /// Cart, heading above the payment method picker; also the heading of the method on the confirmation screen.
  ///
  /// In vi, this message translates to:
  /// **'Phương thức thanh toán'**
  String get customerPayMethodTitle;

  /// Cart picker and confirmation screen: the bank transfer option, which is the no-amount VietQR transfer (bank_transfer_static). Customer app only; the restaurant keeps paymentBankTransferStatic. Keep "VietQR" as written (a brand name).
  ///
  /// In vi, this message translates to:
  /// **'Chuyển khoản VietQR'**
  String get customerPayTransferVietQr;

  /// Cart: shown when the checkout button is tapped and no payment method is chosen yet.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng chọn phương thức thanh toán'**
  String get customerChooseMethodFirst;

  /// Cart: the button that opens the order confirmation screen (it does not place the order yet).
  ///
  /// In vi, this message translates to:
  /// **'Thanh toán'**
  String get customerCheckoutButton;

  /// Confirmation screen: the app bar title.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận đơn hàng'**
  String get customerConfirmTitle;

  /// Confirmation screen: the main button; it places the order and sends it, for cash as well as for bank transfer.
  ///
  /// In vi, this message translates to:
  /// **'Thanh toán'**
  String get customerConfirmPay;

  /// Confirmation screen: the second button, which goes back to the cart to change the order.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại để chỉnh sửa đơn'**
  String get customerConfirmBack;

  /// Confirmation screen: the customer's name, {name}.
  ///
  /// In vi, this message translates to:
  /// **'Tên: {name}'**
  String customerConfirmName(String name);

  /// Confirmation screen: one order line, {quantity} pieces of {name}. The x sign is plain text.
  ///
  /// In vi, this message translates to:
  /// **'{quantity} × {name}'**
  String customerConfirmLine(int quantity, String name);

  /// Cart confirmation screen: heading above the list of what changed in the menu since the customer chose, shown after they tap Pay and before anything is sent. Ends with a colon; the lines follow (same lines as the 409 list).
  ///
  /// In vi, this message translates to:
  /// **'Giá hoặc món trong đơn vừa thay đổi so với lúc bạn chọn:'**
  String get customerConfirmChangedTitle;

  /// Cart confirmation screen: the new total after the changes, {total} already formatted as a price. Asks the customer to review and confirm again; nothing has been sent yet.
  ///
  /// In vi, this message translates to:
  /// **'Tổng mới: {total}. Vui lòng xem lại rồi xác nhận lại.'**
  String customerConfirmChangedTotal(String total);

  /// Shown in a SnackBar after the order was accepted when the server's total ({total}) differs from the total the customer confirmed ({confirmed}) because the menu changed in the last seconds. Both already formatted as prices.
  ///
  /// In vi, this message translates to:
  /// **'Thực đơn vừa đổi nên tổng tiền cuối cùng là {total}, khác {confirmed} bạn đã xác nhận.'**
  String customerOrderTotalDiffers(String total, String confirmed);

  /// Payment page: short line under the QR picture, also the tap target's semantics hint. The QR opens in an enlarged view when tapped.
  ///
  /// In vi, this message translates to:
  /// **'Chạm vào mã QR để phóng to'**
  String get paymentStaticQrTapToEnlarge;

  /// Enlarged QR view: line at the bottom about pinch-zoom with two fingers.
  ///
  /// In vi, this message translates to:
  /// **'Dùng hai ngón tay để phóng to hoặc thu nhỏ'**
  String get paymentStaticQrZoomHint;

  /// Visible close button of the enlarged QR view. Generic: any screen may reuse it.
  ///
  /// In vi, this message translates to:
  /// **'Đóng'**
  String get commonClose;

  /// Payment page: line under the save button, shown only where the browser can share files. The wording of the phone's own share menu (for example iOS "Save Image") is the phone's, in the phone's language: do not quote a menu label as if it were exact.
  ///
  /// In vi, this message translates to:
  /// **'Trong bảng chia sẻ của điện thoại, chọn lưu ảnh để đưa mã QR vào thư viện ảnh.'**
  String get paymentStaticSaveShareHint;

  /// Snackbar after the fallback download of the QR picture succeeded (the browser could not open the share menu). The location name and any button label on the phone are the phone's own, so do not quote a menu label as if it were exact.
  ///
  /// In vi, this message translates to:
  /// **'Đã tải mã QR về mục Tải xuống của trình duyệt. Bạn có thể mở ảnh đó và lưu vào thư viện ảnh.'**
  String get paymentStaticSavedToDownloads;

  /// Restaurant, unpaid order card: first main button. Opens the payment-received popup (orderPaymentReceivedQuestion).
  ///
  /// In vi, this message translates to:
  /// **'Đã nhận thanh toán'**
  String get orderPaymentReceived;

  /// Restaurant, unpaid order card: second main button, in the error colour. Opens the cancel question.
  ///
  /// In vi, this message translates to:
  /// **'Hủy đơn này'**
  String get orderCancelThisOrder;

  /// Restaurant: the question before cancelling an order, answered with commonYes / commonNo.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có thực sự muốn hủy đơn hàng này? Vui lòng kiểm tra lại với khách hàng.'**
  String get orderCancelQuestion;

  /// Yes button of a yes/no question.
  ///
  /// In vi, this message translates to:
  /// **'Có'**
  String get commonYes;

  /// No button of a yes/no question.
  ///
  /// In vi, this message translates to:
  /// **'Không'**
  String get commonNo;

  /// Restaurant: text of the payment-received popup. items is the order's lines, e.g. "2× Xôi thịt (+ Thêm chả), 1× Trà đá"; total is a formatted price; customer is the name as typed, or orderCustomerNameMissing.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đã nhận được thanh toán cho đơn hàng gồm {items} với số tiền {total} của khách {customer} chưa? Hãy chọn trạng thái mới cho đơn hàng.'**
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  );

  /// Restaurant: button of the payment-received popup. status is a localized order status.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển sang {status}'**
  String orderMoveToStatus(String status);

  /// Restaurant: stands in for the customer's name in orderPaymentReceivedQuestion when it is empty.
  ///
  /// In vi, this message translates to:
  /// **'không rõ tên'**
  String get orderCustomerNameMissing;

  /// Restaurant: the question after a pick in the status picker (not for a cancel). from and to are localized order statuses.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn đổi trạng thái của đơn hàng từ {from} sang {to} không?'**
  String orderStatusChangeQuestion(String from, String to);

  /// Restaurant, unpaid order card: secondary button that switches the payment method between cash and bank transfer.
  ///
  /// In vi, this message translates to:
  /// **'Đổi phương thức thanh toán'**
  String get orderSwitchPaymentMethod;

  /// Restaurant: the question before switching the payment method, answered with commonYes / commonNo. current and other are localized payment methods.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có muốn đổi phương thức thanh toán từ {current} sang {other} không?'**
  String orderSwitchMethodQuestion(String current, String other);

  /// Restaurant: snackbar when a cash order can't be switched to transfer because the server has no transfer QR picture (503).
  ///
  /// In vi, this message translates to:
  /// **'Chưa cài đặt mã QR chuyển khoản trên máy chủ'**
  String get orderSwitchStaticNotSetUp;

  /// Cart: why no new order can be sent while a bank transfer order is waiting for staff to confirm the money.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có đơn đang chờ thanh toán. Bạn có thể đặt đơn mới sau khi quán xác nhận đã nhận tiền. Nếu bạn đã trả tiền hoặc muốn hủy đơn đó, hãy báo với quán.'**
  String get customerUnpaidBlocksOrder;

  /// Cart: button under the unpaid order, opens its payment page.
  ///
  /// In vi, this message translates to:
  /// **'Mở trang thanh toán'**
  String get customerUnpaidOpenPayment;

  /// Add-food dialog: tooltip and screen-reader label of a row's plus button.
  ///
  /// In vi, this message translates to:
  /// **'Tăng số lượng: {name}'**
  String customerIncreaseAmount(String name);

  /// Add-food dialog: tooltip and screen-reader label of a row's minus button.
  ///
  /// In vi, this message translates to:
  /// **'Giảm số lượng: {name}'**
  String customerDecreaseAmount(String name);

  /// Add-food dialog: why no more toppings can be added; {max} is 10.
  ///
  /// In vi, this message translates to:
  /// **'Tối đa {max} topping cho mỗi món'**
  String customerToppingLimit(int max);

  /// After a repeated topping when there are several of the dish: "Thêm chả x2 (mỗi phần)", two on each dish. Shown in both apps.
  ///
  /// In vi, this message translates to:
  /// **'mỗi phần'**
  String get toppingAmountEach;

  /// Cart and slide-up order panel: under a dish whose toppings can be changed; tapping opens the topping dialog.
  ///
  /// In vi, this message translates to:
  /// **'Chỉnh sửa món ăn'**
  String get customerChangeDish;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'de',
    'en',
    'es',
    'fr',
    'ja',
    'ko',
    'lo',
    'ru',
    'vi',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'lo':
      return AppLocalizationsLo();
    case 'ru':
      return AppLocalizationsRu();
    case 'vi':
      return AppLocalizationsVi();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
