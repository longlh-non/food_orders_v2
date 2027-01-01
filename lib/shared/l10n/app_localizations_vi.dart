// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitleCustomer => 'Đặt Món';

  @override
  String get appTitleRestaurant => 'Đặt Món — Nhà hàng';

  @override
  String get statusAwaitingPayment => 'Chờ thanh toán';

  @override
  String get statusPreparing => 'Đang chuẩn bị';

  @override
  String get statusCancelled => 'Đã hủy';

  @override
  String get paymentCash => 'Tiền mặt';

  @override
  String get paymentBankTransfer => 'Chuyển khoản';

  @override
  String get commonCancel => 'Hủy';

  @override
  String get commonConfirm => 'Xác nhận';

  @override
  String get commonSave => 'Lưu';

  @override
  String get commonRetry => 'Thử lại';

  @override
  String get commonDownload => 'Tải xuống';

  @override
  String get staffLoginTitle => 'Đăng nhập nhân viên';

  @override
  String get staffIdLabel => 'Mã nhân viên';

  @override
  String get staffPasswordLabel => 'Mật khẩu nhân viên';

  @override
  String get staffPlainCharsError =>
      'Chỉ dùng chữ không dấu, số và ký hiệu thông thường';

  @override
  String get staffWrongCredentials => 'Sai mã nhân viên hoặc mật khẩu';

  @override
  String get tooManyTriesLater =>
      'Thử sai quá nhiều lần. Vui lòng thử lại sau.';

  @override
  String tooManyTriesWait(int seconds) {
    return 'Thử sai quá nhiều lần. Thử lại sau $seconds giây.';
  }

  @override
  String get exportTitle => 'Xuất đơn hàng theo tháng';

  @override
  String get exportMonthLabel => 'Tháng';

  @override
  String get exportReportLabel => 'Loại báo cáo';

  @override
  String get exportSummaryOption => 'Báo cáo tổng hợp theo ngày (Excel)';

  @override
  String get exportDetailOption => 'Chi tiết từng đơn trong tháng (Excel)';

  @override
  String get exportLinesOption => 'Danh sách dòng món (CSV)';

  @override
  String get exportDisabled => 'Chức năng xuất dữ liệu đang tắt trên máy chủ';

  @override
  String get exportNotConfigured => 'Chưa cài đặt thông tin quán trên máy chủ';

  @override
  String get exportFailed => 'Không thể xuất dữ liệu. Thử lại.';

  @override
  String get ordersTitle => 'Danh sách đơn hàng';

  @override
  String get ordersEmpty => 'Chưa có đơn hàng nào. Đang chờ khách…';

  @override
  String get ordersColumnHandled => 'Đơn đã nhận';

  @override
  String get ordersColumnWaiting => 'Chờ xác nhận thanh toán';

  @override
  String get ordersHandledEmpty => 'Chưa có đơn nào đã nhận.';

  @override
  String get ordersWaitingEmpty => 'Không có đơn nào chờ xác nhận thanh toán.';

  @override
  String ordersWaitingCountSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count đơn chờ xác nhận thanh toán',
    );
    return '$_temp0';
  }

  @override
  String get ordersEditMenuTooltip => 'Chỉnh sửa thực đơn';

  @override
  String get ordersExportTooltip => 'Xuất đơn hàng theo tháng';

  @override
  String orderNewFrom(String customerName) {
    return 'Đơn mới từ $customerName';
  }

  @override
  String orderNewFromWaitingTransfer(String customerName) {
    return 'Đơn mới từ $customerName — chờ chuyển khoản';
  }

  @override
  String get orderUpdateFailed => 'Không thể cập nhật đơn hàng. Thử lại.';

  @override
  String orderCardTitle(String shortId, String customerName) {
    return 'Đơn #$shortId — $customerName';
  }

  @override
  String orderTotal(String total) {
    return 'Tổng: $total';
  }

  @override
  String get statusFinished => 'Đã phục vụ';

  @override
  String get orderMarkFinished => 'Đánh dấu đã phục vụ';

  @override
  String get orderCheckPaidNote =>
      'Vui lòng kiểm tra nếu đơn hàng đã được thanh toán';

  @override
  String get orderCancel => 'Hủy đơn';

  @override
  String get orderCancelConfirm => 'Hủy đơn này?';

  @override
  String get orderCancelPaidNote =>
      'Khách có thể đã thanh toán. Nếu có hoàn tiền, hãy xử lý thủ công ngoài ứng dụng.';

  @override
  String get orderCancelFinalNote => 'Đơn đã hủy không thể đổi lại.';

  @override
  String get orderChangeStatus => 'Đổi trạng thái';

  @override
  String get orderChangeStatusFinishedNote =>
      'Thao tác này sẽ thay đổi báo cáo tháng.';

  @override
  String get orderChangeStatusNotAllowed => 'Không thể đổi trạng thái đơn này.';

  @override
  String get orderChangeStatusCancelled =>
      'Đơn đã bị hủy nên không thể thay đổi.';

  @override
  String get orderUnpaid => 'Chưa thanh toán';

  @override
  String orderTransferContent(String reference) {
    return 'Nội dung chuyển khoản: $reference';
  }

  @override
  String get orderPaymentExpired => 'Hết hạn thanh toán';

  @override
  String get orderConfirmTransferReceived => 'Đã nhận chuyển khoản';

  @override
  String get orderConfirmCashReceived => 'Đã nhận tiền mặt';

  @override
  String get orderSwitchToCash => 'Chuyển sang tiền mặt';

  @override
  String get payDisabled => 'Chức năng đang tắt trên máy chủ';

  @override
  String get payTryLater => 'Thử lại sau.';

  @override
  String get payConflict => 'Đơn này đã được xử lý';

  @override
  String get payFailed => 'Không thể cập nhật. Thử lại.';

  @override
  String get menuEditTitle => 'Chỉnh sửa thực đơn';

  @override
  String get menuLoadFailed => 'Không tải được thực đơn.';

  @override
  String get menuEmpty => 'Thực đơn đang trống.';

  @override
  String get menuInStock => 'Còn hàng';

  @override
  String get menuSoldOut => 'Hết hàng';

  @override
  String menuItemSubtitle(String price, String stock) {
    return '$price · $stock';
  }

  @override
  String menuEditPriceTooltip(String name) {
    return 'Sửa giá $name';
  }

  @override
  String menuInStockSemantics(String name) {
    return 'Còn hàng: $name';
  }

  @override
  String menuEditPriceTitle(String name) {
    return 'Sửa giá $name';
  }

  @override
  String get menuPriceLabel => 'Giá (VNĐ)';

  @override
  String get menuPriceRangeError => 'Nhập số nguyên từ 0 đến 1.000.000';

  @override
  String get menuPriceInvalid =>
      'Giá không hợp lệ. Nhập số nguyên từ 0 đến 1.000.000';

  @override
  String get menuEditingDisabled =>
      'Chức năng sửa thực đơn đang tắt trên máy chủ';

  @override
  String get menuItemNotFound => 'Không tìm thấy món này. Hãy tải lại trang.';

  @override
  String get menuSaveFailed => 'Không lưu được. Thử lại.';

  @override
  String get customerMenuTitle => 'Thực đơn';

  @override
  String customerCartPriceChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Giá của $count món trong giỏ hàng đã thay đổi.',
    );
    return '$_temp0';
  }

  @override
  String customerCartRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count món không còn trong thực đơn và đã bị xóa khỏi giỏ hàng.',
    );
    return '$_temp0';
  }

  @override
  String customerOrderStatusSnack(String shortId, String status) {
    return 'Đơn #$shortId: $status';
  }

  @override
  String customerOrderExpiredSnack(String shortId) {
    return 'Đơn #$shortId: hết hạn thanh toán';
  }

  @override
  String customerOrderNowTransferSnack(String id) {
    return 'Đơn #$id: quán đã đổi sang chuyển khoản, vui lòng thanh toán';
  }

  @override
  String customerOrderNowCashSnack(String id) {
    return 'Đơn #$id: quán đã đổi sang tiền mặt';
  }

  @override
  String get customerMenuLoadFailed => 'Không tải được thực đơn';

  @override
  String get customerCartTooltip => 'Giỏ hàng';

  @override
  String get customerCategoryFood => 'Đồ ăn';

  @override
  String get customerCategoryDrink => 'Đồ uống';

  @override
  String get customerCategorySnack => 'Ăn nhẹ';

  @override
  String get customerCategoryNibble => 'Ăn vặt';

  @override
  String get customerCategoryEmpty => 'Chưa có món nào trong mục này';

  @override
  String get customerYourOrders => 'Đơn của bạn';

  @override
  String get customerOrderExpired => 'Hết hạn thanh toán';

  @override
  String customerAddItem(String name) {
    return 'Thêm $name';
  }

  @override
  String customerAdded(String names) {
    return 'Đã thêm $names';
  }

  @override
  String get customerSoldOut => 'Hết hàng';

  @override
  String get customerCartTitle => 'Giỏ hàng của bạn';

  @override
  String get customerCartEmpty => 'Giỏ hàng trống.';

  @override
  String customerPricePerItem(String price) {
    return '$price / món';
  }

  @override
  String get customerNameLabel => 'Tên của bạn';

  @override
  String get customerNameRequired => 'Vui lòng nhập tên của bạn';

  @override
  String customerCartTotal(String total) {
    return 'Tổng cộng: $total';
  }

  @override
  String get customerOrderFailed => 'Không thể đặt hàng. Vui lòng thử lại.';

  @override
  String get customerTransferOff => 'Chuyển khoản chưa được bật';

  @override
  String customerCashOrderPlaced(String name) {
    return 'Cảm ơn $name! Quán đã nhận đơn và sẽ xác nhận thanh toán của bạn.';
  }

  @override
  String get customerToppingsTitle => 'Topping';

  @override
  String get customerBack => 'Quay lại';

  @override
  String customerEditItem(String name) {
    return 'Sửa $name';
  }

  @override
  String get customerAddButton => 'Thêm';

  @override
  String get customerPayNotFound => 'Không tìm thấy đơn hàng.';

  @override
  String get customerPayChecking => 'Đang kiểm tra thanh toán…';

  @override
  String get customerPayCancelled => 'Đơn của bạn đã bị hủy.';

  @override
  String get customerPayReceived => 'Đã nhận thanh toán. Cảm ơn bạn!';

  @override
  String get customerPayCashOrder =>
      'Đơn của bạn sẽ được thanh toán bằng tiền mặt.';

  @override
  String get customerPayRecheck => 'Kiểm tra lại';

  @override
  String get customerBackToMenu => 'Về menu';

  @override
  String get customerSwitchToCash => 'Chuyển sang tiền mặt';

  @override
  String get customerPayInstruction =>
      'Hãy chuyển khoản trong vòng 5 phút để giữ đơn.';

  @override
  String customerCountdown(String time) {
    return 'Còn lại $time';
  }

  @override
  String get customerBank => 'Ngân hàng';

  @override
  String get customerAccountNumber => 'Số tài khoản';

  @override
  String get customerAccountName => 'Chủ tài khoản';

  @override
  String get customerAmount => 'Số tiền';

  @override
  String get customerTransferContent => 'Nội dung chuyển khoản';

  @override
  String get customerQrLoadFailed => 'Không tải được mã QR.';

  @override
  String get customerCashHint =>
      'Đổi sang thanh toán tiền mặt nếu bạn chưa muốn thanh toán luôn';

  @override
  String get customerPayChanged => 'Đơn vừa thay đổi, đang kiểm tra lại';

  @override
  String get customerPayActionFailed =>
      'Không thực hiện được. Vui lòng thử lại.';

  @override
  String get customerPayTooLate =>
      'Đã quá 15 phút. Hãy đặt lại đơn hoặc báo cho quán.';

  @override
  String get customerPayExpired =>
      'Đơn của bạn đã hết hạn thanh toán. Bạn có muốn chuyển sang thanh toán tiền mặt không?';

  @override
  String get customerPayTransferUnavailable =>
      'Chuyển khoản tạm thời không dùng được';

  @override
  String get customerNewQr => 'Tạo mã QR mới';

  @override
  String get customerQrSemantics => 'Mã QR chuyển khoản';

  @override
  String get menuAddTooltip => 'Thêm món';

  @override
  String get menuAddTitle => 'Thêm món mới';

  @override
  String get menuAddAction => 'Thêm';

  @override
  String get menuAddNameLabel => 'Tên món';

  @override
  String get menuAddDescriptionLabel => 'Mô tả (không bắt buộc)';

  @override
  String get menuAddCategoryLabel => 'Mục';

  @override
  String get menuAddCategoryRequired => 'Hãy chọn một mục';

  @override
  String get menuAddAllowToppingsLabel => 'Cho phép thêm topping';

  @override
  String get menuAddImageLabel => 'Tên tệp ảnh (không bắt buộc)';

  @override
  String get menuAddImageHelp =>
      'Tệp ảnh phải có sẵn trong thư mục ảnh trên máy chủ.';

  @override
  String get menuAddNameError => 'Nhập tên món, tối đa 100 ký tự';

  @override
  String get menuAddDescriptionError => 'Mô tả tối đa 500 ký tự';

  @override
  String get menuAddImageError =>
      'Tên tệp không hợp lệ. Chỉ dùng chữ thường, số và dấu -, đuôi .jpg, .jpeg, .png hoặc .webp';

  @override
  String get menuAddDuplicate => 'Đã có món trùng tên trong mục này';

  @override
  String get menuFull => 'Thực đơn đã đầy, không thêm được món nữa';

  @override
  String menuAddedSnack(String name) {
    return 'Đã thêm: $name';
  }

  @override
  String get staffLoginButton => 'Đăng nhập';

  @override
  String get staffLoginBusy => 'Đang đăng nhập...';

  @override
  String get staffDeviceLabelLabel => 'Tên thiết bị (không bắt buộc)';

  @override
  String get staffDeviceLabelHint => 'Ví dụ: Tablet bếp';

  @override
  String get staffLoginDisabled => 'Máy chủ chưa bật đăng nhập nhân viên';

  @override
  String get staffLoginFailed => 'Không đăng nhập được, vui lòng thử lại';

  @override
  String get staffLogout => 'Đăng xuất';

  @override
  String get staffSessionEnded =>
      'Phiên đăng nhập đã hết, vui lòng đăng nhập lại';

  @override
  String get exportPasswordNote => 'Nhập lại mật khẩu để xuất file';

  @override
  String get paymentBankTransferStatic => 'Chuyển khoản';

  @override
  String get statusPaid => 'Đã thanh toán';

  @override
  String paymentStaticMessage(String amount) {
    return 'Vui lòng chuyển khoản $amount vào tài khoản dưới đây hoặc quét mã được dán tại quán sau đó thông báo với chủ quán. Rất chân thành cảm ơn!';
  }

  @override
  String get paymentStaticDownload => 'Tải mã QR';

  @override
  String get paymentStaticDownloadFailed => 'Không tải xuống được mã QR';

  @override
  String get paymentStaticAwaitingStaff =>
      'Sau khi chuyển khoản, hãy báo với chủ quán để xác nhận.';

  @override
  String get paymentStaticQrSemantics => 'Mã QR chuyển khoản của quán';

  @override
  String paymentStaticReference(String items) {
    return 'Nội dung chuyển khoản: $items';
  }

  @override
  String get paymentStaticReferenceCopy => 'Sao chép nội dung';

  @override
  String get paymentStaticReferenceCopied => 'Đã sao chép';

  @override
  String get paymentStaticCopyFailed =>
      'Không sao chép được. Vui lòng tự gõ nội dung trên khi chuyển khoản.';

  @override
  String get customerOrderMenuChanged =>
      'Thực đơn vừa thay đổi (có món hết hoặc đổi giá). Vui lòng kiểm tra lại giỏ hàng rồi đặt lại.';

  @override
  String get customerOrderTooMany =>
      'Bạn đặt đơn hơi nhanh. Vui lòng thử lại sau ít phút.';

  @override
  String get customerTransferBusy =>
      'Hiện có nhiều đơn chuyển khoản chưa thanh toán. Vui lòng chọn tiền mặt hoặc thử lại sau.';

  @override
  String get customerOrderNotFoundHere =>
      'Không tìm thấy đơn này trên thiết bị. Vui lòng hỏi chủ quán.';

  @override
  String get customerOrderMenuChangedDetail =>
      'Thực đơn vừa thay đổi. Vui lòng kiểm tra lại giỏ hàng rồi đặt lại:';

  @override
  String customerChangeSoldOut(String name) {
    return '$name đã hết';
  }

  @override
  String customerChangePrice(String name, String from, String to) {
    return 'giá $name đổi từ $from → $to';
  }

  @override
  String customerChangeToppingGone(String name) {
    return '$name không còn';
  }

  @override
  String get customerPayMethodTitle => 'Phương thức thanh toán';

  @override
  String get customerPayTransferVietQr => 'Chuyển khoản VietQR';

  @override
  String get customerChooseMethodFirst =>
      'Vui lòng chọn phương thức thanh toán';

  @override
  String get customerCheckoutButton => 'Thanh toán';

  @override
  String get customerConfirmTitle => 'Xác nhận đơn hàng';

  @override
  String get customerConfirmPay => 'Thanh toán';

  @override
  String get customerConfirmBack => 'Quay lại để chỉnh sửa đơn';

  @override
  String customerConfirmName(String name) {
    return 'Tên: $name';
  }

  @override
  String customerConfirmLine(int quantity, String name) {
    return '$quantity × $name';
  }

  @override
  String get customerConfirmChangedTitle =>
      'Giá hoặc món trong đơn vừa thay đổi so với lúc bạn chọn:';

  @override
  String customerConfirmChangedTotal(String total) {
    return 'Tổng mới: $total. Vui lòng xem lại rồi xác nhận lại.';
  }

  @override
  String customerOrderTotalDiffers(String total, String confirmed) {
    return 'Thực đơn vừa đổi nên tổng tiền cuối cùng là $total, khác $confirmed bạn đã xác nhận.';
  }

  @override
  String get paymentStaticQrTapToEnlarge => 'Chạm vào mã QR để phóng to';

  @override
  String get paymentStaticQrZoomHint =>
      'Dùng hai ngón tay để phóng to hoặc thu nhỏ';

  @override
  String get commonClose => 'Đóng';

  @override
  String get paymentStaticSaveShareHint =>
      'Trong bảng chia sẻ của điện thoại, chọn lưu ảnh để đưa mã QR vào thư viện ảnh.';

  @override
  String get paymentStaticSavedToDownloads =>
      'Đã tải mã QR về mục Tải xuống của trình duyệt. Bạn có thể mở ảnh đó và lưu vào thư viện ảnh.';

  @override
  String get orderPaymentReceived => 'Đã nhận thanh toán';

  @override
  String get orderCancelThisOrder => 'Hủy đơn này';

  @override
  String get orderCancelQuestion =>
      'Bạn có thực sự muốn hủy đơn hàng này? Vui lòng kiểm tra lại với khách hàng.';

  @override
  String get commonYes => 'Có';

  @override
  String get commonNo => 'Không';

  @override
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  ) {
    return 'Bạn đã nhận được thanh toán cho đơn hàng gồm $items với số tiền $total của khách $customer chưa? Hãy chọn trạng thái mới cho đơn hàng.';
  }

  @override
  String orderMoveToStatus(String status) {
    return 'Chuyển sang $status';
  }

  @override
  String get orderCustomerNameMissing => 'không rõ tên';

  @override
  String orderStatusChangeQuestion(String from, String to) {
    return 'Bạn có chắc muốn đổi trạng thái của đơn hàng từ $from sang $to không?';
  }

  @override
  String get orderSwitchPaymentMethod => 'Đổi phương thức thanh toán';

  @override
  String orderSwitchMethodQuestion(String current, String other) {
    return 'Bạn có muốn đổi phương thức thanh toán từ $current sang $other không?';
  }

  @override
  String get orderSwitchStaticNotSetUp =>
      'Chưa cài đặt mã QR chuyển khoản trên máy chủ';

  @override
  String get customerUnpaidBlocksOrder =>
      'Bạn có đơn đang chờ thanh toán. Bạn có thể đặt đơn mới sau khi quán xác nhận đã nhận tiền. Nếu bạn đã trả tiền hoặc muốn hủy đơn đó, hãy báo với quán.';

  @override
  String get customerUnpaidOpenPayment => 'Mở trang thanh toán';

  @override
  String customerIncreaseAmount(String name) {
    return 'Tăng số lượng: $name';
  }

  @override
  String customerDecreaseAmount(String name) {
    return 'Giảm số lượng: $name';
  }

  @override
  String customerToppingLimit(int max) {
    return 'Tối đa $max topping cho mỗi món';
  }

  @override
  String get toppingAmountEach => 'mỗi phần';

  @override
  String get customerChangeDish => 'Chỉnh sửa món ăn';
}
