// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Lao (`lo`).
class AppLocalizationsLo extends AppLocalizations {
  AppLocalizationsLo([String locale = 'lo']) : super(locale);

  @override
  String get appTitleCustomer => 'ສັ່ງອາຫານ';

  @override
  String get appTitleRestaurant => 'ສັ່ງອາຫານ — ຮ້ານອາຫານ';

  @override
  String get statusAwaitingPayment => 'ລໍຖ້າການຊຳລະເງິນ';

  @override
  String get statusPreparing => 'ກຳລັງກະກຽມ';

  @override
  String get statusCancelled => 'ຍົກເລີກແລ້ວ';

  @override
  String get paymentCash => 'ເງິນສົດ';

  @override
  String get paymentBankTransfer => 'ໂອນເງິນຜ່ານທະນາຄານ';

  @override
  String get commonCancel => 'ຍົກເລີກ';

  @override
  String get commonConfirm => 'ຢືນຢັນ';

  @override
  String get commonSave => 'ບັນທຶກ';

  @override
  String get commonRetry => 'ລອງໃໝ່';

  @override
  String get commonDownload => 'ດາວໂຫຼດ';

  @override
  String get staffLoginTitle => 'ເຂົ້າສູ່ລະບົບພະນັກງານ';

  @override
  String get staffIdLabel => 'ລະຫັດພະນັກງານ';

  @override
  String get staffPasswordLabel => 'ລະຫັດຜ່ານພະນັກງານ';

  @override
  String get staffPlainCharsError =>
      'ໃຊ້ສະເພາະຕົວອັກສອນທຳມະດາທີ່ບໍ່ມີວັນນະຍຸດ, ຕົວເລກ ແລະ ສັນຍາລັກທົ່ວໄປ';

  @override
  String get staffWrongCredentials => 'ລະຫັດພະນັກງານ ຫຼື ລະຫັດຜ່ານບໍ່ຖືກຕ້ອງ';

  @override
  String get tooManyTriesLater => 'ລອງຜິດຫຼາຍເກີນໄປ. ກະລຸນາລອງໃໝ່ພາຍຫຼັງ.';

  @override
  String tooManyTriesWait(int seconds) {
    return 'ລອງຜິດຫຼາຍເກີນໄປ. ລອງໃໝ່ອີກຄັ້ງໃນ $seconds ວິນາທີ.';
  }

  @override
  String get exportTitle => 'ສົ່ງອອກຄຳສັ່ງຊື້ຕາມເດືອນ';

  @override
  String get exportMonthLabel => 'ເດືອນ';

  @override
  String get exportReportLabel => 'ປະເພດລາຍງານ';

  @override
  String get exportSummaryOption => 'ລາຍງານສະຫຼຸບລາຍວັນ (Excel)';

  @override
  String get exportDetailOption => 'ລາຍລະອຽດທຸກຄຳສັ່ງຊື້ໃນເດືອນ (Excel)';

  @override
  String get exportLinesOption => 'ລາຍການແຖວອາຫານ (CSV)';

  @override
  String get exportDisabled => 'ຟັງຊັນສົ່ງອອກຖືກປິດຢູ່ເທິງເຊີບເວີ';

  @override
  String get exportNotConfigured => 'ຍັງບໍ່ໄດ້ຕັ້ງຄ່າຂໍ້ມູນຮ້ານຢູ່ເທິງເຊີບເວີ';

  @override
  String get exportFailed => 'ບໍ່ສາມາດສົ່ງອອກຂໍ້ມູນໄດ້. ລອງໃໝ່.';

  @override
  String get ordersTitle => 'ລາຍການຄຳສັ່ງຊື້';

  @override
  String get ordersEmpty => 'ຍັງບໍ່ມີຄຳສັ່ງຊື້. ກຳລັງລໍຖ້າລູກຄ້າ…';

  @override
  String get ordersColumnHandled => 'ຄຳສັ່ງຊື້ທີ່ໄດ້ຮັບແລ້ວ';

  @override
  String get ordersColumnWaiting => 'ລໍຖ້າຢືນຢັນການຊຳລະ';

  @override
  String get ordersHandledEmpty => 'ຍັງບໍ່ມີຄຳສັ່ງຊື້ທີ່ໄດ້ຮັບ.';

  @override
  String get ordersWaitingEmpty => 'ບໍ່ມີຄຳສັ່ງຊື້ທີ່ລໍຖ້າຢືນຢັນການຊຳລະ.';

  @override
  String ordersWaitingCountSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ຄຳສັ່ງຊື້ລໍຖ້າຢືນຢັນການຊຳລະ',
    );
    return '$_temp0';
  }

  @override
  String get ordersEditMenuTooltip => 'ແກ້ໄຂເມນູ';

  @override
  String get ordersExportTooltip => 'ສົ່ງອອກຄຳສັ່ງຊື້ຕາມເດືອນ';

  @override
  String orderNewFrom(String customerName) {
    return 'ມີຄຳສັ່ງຊື້ໃໝ່ຈາກ $customerName';
  }

  @override
  String orderNewFromWaitingTransfer(String customerName) {
    return 'ມີຄຳສັ່ງຊື້ໃໝ່ຈາກ $customerName — ລໍຖ້າການໂອນເງິນ';
  }

  @override
  String get orderUpdateFailed => 'ບໍ່ສາມາດອັບເດດຄຳສັ່ງຊື້ໄດ້. ລອງໃໝ່.';

  @override
  String orderCardTitle(String shortId, String customerName) {
    return 'ຄຳສັ່ງຊື້ #$shortId — $customerName';
  }

  @override
  String orderTotal(String total) {
    return 'ລວມ: $total';
  }

  @override
  String get statusFinished => 'ເສີບແລ້ວ';

  @override
  String get orderMarkFinished => 'ໝາຍວ່າເສີບແລ້ວ';

  @override
  String get orderCheckPaidNote => 'ກະລຸນາກວດເບິ່ງວ່າອໍເດີໄດ້ຊຳລະແລ້ວຫຼືບໍ່';

  @override
  String get orderCancel => 'ຍົກເລີກອໍເດີ';

  @override
  String get orderCancelConfirm => 'ຍົກເລີກອໍເດີນີ້ບໍ?';

  @override
  String get orderCancelPaidNote =>
      'ລູກຄ້າອາດຈະຊຳລະແລ້ວ. ການຄືນເງິນໃຫ້ເຮັດດ້ວຍມື ນອກແອັບ.';

  @override
  String get orderCancelFinalNote => 'ອໍເດີທີ່ຍົກເລີກແລ້ວປ່ຽນກັບຄືນບໍ່ໄດ້.';

  @override
  String get orderChangeStatus => 'ປ່ຽນສະຖານະ';

  @override
  String get orderChangeStatusFinishedNote =>
      'ການດຳເນີນການນີ້ຈະປ່ຽນລາຍງານປະຈຳເດືອນ.';

  @override
  String get orderChangeStatusNotAllowed => 'ບໍ່ສາມາດປ່ຽນສະຖານະຂອງອໍເດີນີ້ໄດ້.';

  @override
  String get orderChangeStatusCancelled =>
      'ອໍເດີຖືກຍົກເລີກແລ້ວ ແລະ ປ່ຽນບໍ່ໄດ້.';

  @override
  String get orderUnpaid => 'ຍັງບໍ່ໄດ້ຊຳລະ';

  @override
  String orderTransferContent(String reference) {
    return 'ເນື້ອໃນການໂອນ: $reference';
  }

  @override
  String get orderPaymentExpired => 'ໝົດເວລາຊຳລະເງິນ';

  @override
  String get orderConfirmTransferReceived => 'ໄດ້ຮັບເງິນໂອນແລ້ວ';

  @override
  String get orderConfirmCashReceived => 'ໄດ້ຮັບເງິນສົດແລ້ວ';

  @override
  String get orderSwitchToCash => 'ປ່ຽນເປັນເງິນສົດ';

  @override
  String get payDisabled => 'ຟັງຊັນນີ້ຖືກປິດຢູ່ເທິງເຊີບເວີ';

  @override
  String get payTryLater => 'ລອງໃໝ່ພາຍຫຼັງ.';

  @override
  String get payConflict => 'ຄຳສັ່ງຊື້ນີ້ໄດ້ຖືກດຳເນີນການແລ້ວ';

  @override
  String get payFailed => 'ບໍ່ສາມາດອັບເດດໄດ້. ລອງໃໝ່.';

  @override
  String get menuEditTitle => 'ແກ້ໄຂເມນູ';

  @override
  String get menuLoadFailed => 'ບໍ່ສາມາດໂຫຼດເມນູໄດ້.';

  @override
  String get menuEmpty => 'ເມນູຫວ່າງເປົ່າ.';

  @override
  String get menuInStock => 'ມີສິນຄ້າ';

  @override
  String get menuSoldOut => 'ໝົດແລ້ວ';

  @override
  String menuItemSubtitle(String price, String stock) {
    return '$price · $stock';
  }

  @override
  String menuEditPriceTooltip(String name) {
    return 'ແກ້ໄຂລາຄາ $name';
  }

  @override
  String menuInStockSemantics(String name) {
    return 'ມີສິນຄ້າ: $name';
  }

  @override
  String menuEditPriceTitle(String name) {
    return 'ແກ້ໄຂລາຄາ $name';
  }

  @override
  String get menuPriceLabel => 'ລາຄາ (VNĐ)';

  @override
  String get menuPriceRangeError => 'ປ້ອນຈຳນວນເຕັມຕັ້ງແຕ່ 0 ຫາ 1,000,000';

  @override
  String get menuPriceInvalid =>
      'ລາຄາບໍ່ຖືກຕ້ອງ. ປ້ອນຈຳນວນເຕັມຕັ້ງແຕ່ 0 ຫາ 1,000,000';

  @override
  String get menuEditingDisabled => 'ຟັງຊັນແກ້ໄຂເມນູຖືກປິດຢູ່ເທິງເຊີບເວີ';

  @override
  String get menuItemNotFound => 'ບໍ່ພົບລາຍການນີ້. ກະລຸນາໂຫຼດໜ້າໃໝ່.';

  @override
  String get menuSaveFailed => 'ບໍ່ສາມາດບັນທຶກໄດ້. ລອງໃໝ່.';

  @override
  String get customerMenuTitle => 'ເມນູ';

  @override
  String customerCartPriceChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ລາຄາຂອງ $count ລາຍການໃນກະຕ່າປ່ຽນແປງແລ້ວ.',
    );
    return '$_temp0';
  }

  @override
  String customerCartRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ລາຍການບໍ່ຢູ່ໃນເມນູແລ້ວ ແລະ ຖືກເອົາອອກຈາກກະຕ່າ.',
    );
    return '$_temp0';
  }

  @override
  String customerOrderStatusSnack(String shortId, String status) {
    return 'ຄຳສັ່ງ #$shortId: $status';
  }

  @override
  String customerOrderExpiredSnack(String shortId) {
    return 'ຄຳສັ່ງ #$shortId: ໝົດເວລາຊຳລະເງິນ';
  }

  @override
  String customerOrderNowTransferSnack(String id) {
    return 'ຄຳສັ່ງ #$id: ຮ້ານໄດ້ປ່ຽນເປັນໂອນເງິນຜ່ານທະນາຄານ, ກະລຸນາຊຳລະເງິນ';
  }

  @override
  String customerOrderNowCashSnack(String id) {
    return 'ຄຳສັ່ງ #$id: ຮ້ານໄດ້ປ່ຽນເປັນເງິນສົດ';
  }

  @override
  String get customerMenuLoadFailed => 'ບໍ່ສາມາດໂຫຼດເມນູໄດ້';

  @override
  String get customerCartTooltip => 'ກະຕ່າ';

  @override
  String get customerCategoryFood => 'ອາຫານ';

  @override
  String get customerCategoryDrink => 'ເຄື່ອງດື່ມ';

  @override
  String get customerCategorySnack => 'ອາຫານເບົາ';

  @override
  String get customerCategoryNibble => 'ຂອງກິນຫຼິ້ນ';

  @override
  String get customerCategoryEmpty => 'ຍັງບໍ່ມີລາຍການໃນໝວດນີ້';

  @override
  String get customerYourOrders => 'ຄຳສັ່ງຂອງທ່ານ';

  @override
  String get customerOrderExpired => 'ໝົດເວລາຊຳລະເງິນ';

  @override
  String customerAddItem(String name) {
    return 'ເພີ່ມ $name';
  }

  @override
  String customerAdded(String names) {
    return 'ເພີ່ມ $names ແລ້ວ';
  }

  @override
  String get customerSoldOut => 'ໝົດແລ້ວ';

  @override
  String get customerCartTitle => 'ກະຕ່າຂອງທ່ານ';

  @override
  String get customerCartEmpty => 'ກະຕ່າຫວ່າງເປົ່າ.';

  @override
  String customerPricePerItem(String price) {
    return '$price / ລາຍການ';
  }

  @override
  String get customerNameLabel => 'ຊື່ຂອງທ່ານ';

  @override
  String get customerNameRequired => 'ກະລຸນາໃສ່ຊື່ຂອງທ່ານ';

  @override
  String customerCartTotal(String total) {
    return 'ລວມທັງໝົດ: $total';
  }

  @override
  String get customerOrderFailed => 'ບໍ່ສາມາດສັ່ງຊື້ໄດ້. ກະລຸນາລອງໃໝ່.';

  @override
  String get customerTransferOff => 'ການໂອນເງິນຍັງບໍ່ໄດ້ເປີດໃຊ້';

  @override
  String customerCashOrderPlaced(String name) {
    return 'ຂອບໃຈ, $name! ຮ້ານໄດ້ຮັບຄຳສັ່ງຊື້ແລ້ວ ແລະ ຈະຢືນຢັນການຊຳລະຂອງທ່ານ.';
  }

  @override
  String get customerToppingsTitle => 'ທັອບປິ້ງ';

  @override
  String get customerBack => 'ກັບຄືນ';

  @override
  String customerEditItem(String name) {
    return 'ແກ້ໄຂ $name';
  }

  @override
  String get customerAddButton => 'ເພີ່ມ';

  @override
  String get customerPayNotFound => 'ບໍ່ພົບຄຳສັ່ງຊື້.';

  @override
  String get customerPayChecking => 'ກຳລັງກວດສອບການຊຳລະ…';

  @override
  String get customerPayCancelled => 'ຄຳສັ່ງຊື້ຂອງທ່ານຖືກຍົກເລີກແລ້ວ.';

  @override
  String get customerPayReceived => 'ໄດ້ຮັບການຊຳລະແລ້ວ. ຂອບໃຈ!';

  @override
  String get customerPayCashOrder => 'ຄຳສັ່ງຊື້ຂອງທ່ານຈະຊຳລະເປັນເງິນສົດ.';

  @override
  String get customerPayRecheck => 'ກວດສອບອີກຄັ້ງ';

  @override
  String get customerBackToMenu => 'ກັບໄປເມນູ';

  @override
  String get customerSwitchToCash => 'ປ່ຽນເປັນເງິນສົດ';

  @override
  String get customerPayInstruction =>
      'ກະລຸນາໂອນເງິນພາຍໃນ 5 ນາທີ ເພື່ອຮັກສາຄຳສັ່ງຊື້ຂອງທ່ານ.';

  @override
  String customerCountdown(String time) {
    return 'ເຫຼືອ $time';
  }

  @override
  String get customerBank => 'ທະນາຄານ';

  @override
  String get customerAccountNumber => 'ເລກບັນຊີ';

  @override
  String get customerAccountName => 'ເຈົ້າຂອງບັນຊີ';

  @override
  String get customerAmount => 'ຈຳນວນເງິນ';

  @override
  String get customerTransferContent => 'ເນື້ອໃນການໂອນ';

  @override
  String get customerQrLoadFailed => 'ບໍ່ສາມາດໂຫຼດລະຫັດ QR ໄດ້.';

  @override
  String get customerCashHint => 'ປ່ຽນເປັນເງິນສົດ ຖ້າທ່ານຍັງບໍ່ຢາກຊຳລະດຽວນີ້';

  @override
  String get customerPayChanged =>
      'ຄຳສັ່ງຊື້ຂອງທ່ານຫາກໍປ່ຽນແປງ, ກຳລັງກວດສອບອີກຄັ້ງ';

  @override
  String get customerPayActionFailed => 'ບໍ່ສຳເລັດ. ກະລຸນາລອງໃໝ່.';

  @override
  String get customerPayTooLate =>
      'ເກີນ 15 ນາທີແລ້ວ. ກະລຸນາສັ່ງໃໝ່ ຫຼື ແຈ້ງຮ້ານ.';

  @override
  String get customerPayExpired =>
      'ໝົດເວລາຊຳລະເງິນສຳລັບຄຳສັ່ງຊື້ຂອງທ່ານແລ້ວ. ທ່ານຕ້ອງການປ່ຽນເປັນຊຳລະເງິນສົດບໍ?';

  @override
  String get customerPayTransferUnavailable => 'ການໂອນເງິນຊົ່ວຄາວໃຊ້ບໍ່ໄດ້';

  @override
  String get customerNewQr => 'ສ້າງລະຫັດ QR ໃໝ່';

  @override
  String get customerQrSemantics => 'ລະຫັດ QR ສຳລັບໂອນເງິນ';

  @override
  String get menuAddTooltip => 'ເພີ່ມເມນູ';

  @override
  String get menuAddTitle => 'ເພີ່ມເມນູໃໝ່';

  @override
  String get menuAddAction => 'ເພີ່ມ';

  @override
  String get menuAddNameLabel => 'ຊື່';

  @override
  String get menuAddDescriptionLabel => 'ລາຍລະອຽດ (ບໍ່ບັງຄັບ)';

  @override
  String get menuAddCategoryLabel => 'ໝວດ';

  @override
  String get menuAddCategoryRequired => 'ກະລຸນາເລືອກໝວດ';

  @override
  String get menuAddAllowToppingsLabel => 'ອະນຸຍາດໃຫ້ເພີ່ມທ໊ອບປິງ';

  @override
  String get menuAddImageLabel => 'ຊື່ໄຟລ໌ຮູບ (ບໍ່ບັງຄັບ)';

  @override
  String get menuAddImageHelp => 'ໄຟລ໌ຕ້ອງຢູ່ໃນໂຟນເດີຮູບຂອງເຊີບເວີແລ້ວ.';

  @override
  String get menuAddNameError => 'ໃສ່ຊື່, ສູງສຸດ 100 ຕົວອັກສອນ';

  @override
  String get menuAddDescriptionError => 'ລາຍລະອຽດສູງສຸດ 500 ຕົວອັກສອນ';

  @override
  String get menuAddImageError =>
      'ຊື່ໄຟລ໌ບໍ່ຖືກຕ້ອງ. ໃຊ້ແຕ່ຕົວອັກສອນນ້ອຍ, ຕົວເລກ ແລະ - ແລະລົງທ້າຍດ້ວຍ .jpg, .jpeg, .png ຫຼື .webp';

  @override
  String get menuAddDuplicate => 'ມີເມນູຊື່ນີ້ໃນໝວດນີ້ແລ້ວ';

  @override
  String get menuFull => 'ເມນູເຕັມແລ້ວ, ເພີ່ມອີກບໍ່ໄດ້';

  @override
  String menuAddedSnack(String name) {
    return 'ເພີ່ມແລ້ວ: $name';
  }

  @override
  String get staffLoginButton => 'ເຂົ້າສູ່ລະບົບ';

  @override
  String get staffLoginBusy => 'ກຳລັງເຂົ້າສູ່ລະບົບ...';

  @override
  String get staffDeviceLabelLabel => 'ຊື່ອຸປະກອນ (ບໍ່ຈຳເປັນ)';

  @override
  String get staffDeviceLabelHint => 'ຕົວຢ່າງ: ແທັບເລັດຫ້ອງຄົວ';

  @override
  String get staffLoginDisabled =>
      'ເຊີບເວີຍັງບໍ່ໄດ້ເປີດໃຊ້ການເຂົ້າສູ່ລະບົບພະນັກງານ';

  @override
  String get staffLoginFailed => 'ເຂົ້າສູ່ລະບົບບໍ່ໄດ້, ກະລຸນາລອງໃໝ່';

  @override
  String get staffLogout => 'ອອກຈາກລະບົບ';

  @override
  String get staffSessionEnded =>
      'ການເຂົ້າສູ່ລະບົບໝົດອາຍຸແລ້ວ, ກະລຸນາເຂົ້າສູ່ລະບົບໃໝ່';

  @override
  String get exportPasswordNote => 'ກະລຸນາປ້ອນລະຫັດຜ່ານອີກຄັ້ງເພື່ອສົ່ງອອກໄຟລ໌';

  @override
  String get paymentBankTransferStatic => 'ໂອນເງິນຜ່ານທະນາຄານ';

  @override
  String get statusPaid => 'ຈ່າຍແລ້ວ';

  @override
  String paymentStaticMessage(String amount) {
    return 'ກະລຸນາໂອນ $amount ເຂົ້າບັນຊີລຸ່ມນີ້ ຫຼື ສະແກນລະຫັດທີ່ຕິດຢູ່ຮ້ານ ແລ້ວແຈ້ງໃຫ້ເຈົ້າຂອງຮ້ານຮູ້. ຂອບໃຈຫຼາຍໆ!';
  }

  @override
  String get paymentStaticDownload => 'ດາວໂຫຼດລະຫັດ QR';

  @override
  String get paymentStaticDownloadFailed => 'ດາວໂຫຼດລະຫັດ QR ບໍ່ໄດ້';

  @override
  String get paymentStaticAwaitingStaff =>
      'ຫຼັງຈາກໂອນແລ້ວ ກະລຸນາແຈ້ງເຈົ້າຂອງຮ້ານເພື່ອຢືນຢັນ.';

  @override
  String get paymentStaticQrSemantics => 'ລະຫັດ QR ໂອນເງິນຂອງຮ້ານ';

  @override
  String paymentStaticReference(String items) {
    return 'ເນື້ອໃນການໂອນ: $items';
  }

  @override
  String get paymentStaticReferenceCopy => 'ສຳເນົາເນື້ອໃນ';

  @override
  String get paymentStaticReferenceCopied => 'ສຳເນົາແລ້ວ';

  @override
  String get paymentStaticCopyFailed =>
      'ສຳເນົາບໍ່ໄດ້. ກະລຸນາພິມເນື້ອຫາຂ້າງເທິງເອງເວລາໂອນເງິນ.';

  @override
  String get customerOrderMenuChanged =>
      'ເມນູຫາກໍປ່ຽນແປງ (ມີເມນູໝົດ ຫຼື ປ່ຽນລາຄາ). ກະລຸນາກວດກະຕ່າຂອງທ່ານ ແລ້ວສັ່ງໃໝ່.';

  @override
  String get customerOrderTooMany =>
      'ທ່ານສັ່ງໄວເກີນໄປ. ກະລຸນາລອງໃໝ່ອີກໃນສອງສາມນາທີ.';

  @override
  String get customerTransferBusy =>
      'ຕອນນີ້ມີຄຳສັ່ງໂອນເງິນທີ່ຍັງບໍ່ໄດ້ຈ່າຍຫຼາຍ. ກະລຸນາເລືອກຈ່າຍເງິນສົດ ຫຼື ລອງໃໝ່ພາຍຫຼັງ.';

  @override
  String get customerOrderNotFoundHere =>
      'ບໍ່ພົບຄຳສັ່ງນີ້ໃນອຸປະກອນນີ້. ກະລຸນາສອບຖາມເຈົ້າຂອງຮ້ານ.';

  @override
  String get customerOrderMenuChangedDetail =>
      'ເມນູເພິ່ງປ່ຽນແປງ. ກະລຸນາກວດເບິ່ງກະຕ່າຂອງທ່ານແລ້ວສັ່ງໃໝ່:';

  @override
  String customerChangeSoldOut(String name) {
    return '$name ໝົດແລ້ວ';
  }

  @override
  String customerChangePrice(String name, String from, String to) {
    return 'ລາຄາ $name ປ່ຽນຈາກ $from → $to';
  }

  @override
  String customerChangeToppingGone(String name) {
    return '$name ບໍ່ມີອີກແລ້ວ';
  }

  @override
  String get customerPayMethodTitle => 'ວິທີຊຳລະເງິນ';

  @override
  String get customerPayTransferVietQr => 'ໂອນເງິນ VietQR';

  @override
  String get customerChooseMethodFirst => 'ກະລຸນາເລືອກວິທີຊຳລະເງິນ';

  @override
  String get customerCheckoutButton => 'ຊຳລະເງິນ';

  @override
  String get customerConfirmTitle => 'ຢືນຢັນການສັ່ງຊື້';

  @override
  String get customerConfirmPay => 'ຊຳລະເງິນ';

  @override
  String get customerConfirmBack => 'ກັບຄືນເພື່ອແກ້ໄຂການສັ່ງຊື້';

  @override
  String customerConfirmName(String name) {
    return 'ຊື່: $name';
  }

  @override
  String customerConfirmLine(int quantity, String name) {
    return '$quantity × $name';
  }

  @override
  String get customerConfirmChangedTitle =>
      'ລາຄາ ຫຼື ລາຍການໃນອໍເດີຂອງທ່ານປ່ຽນແປງຕັ້ງແຕ່ທ່ານເລືອກ:';

  @override
  String customerConfirmChangedTotal(String total) {
    return 'ຍອດລວມໃໝ່: $total. ກະລຸນາກວດເບິ່ງ ແລ້ວຢືນຢັນອີກຄັ້ງ.';
  }

  @override
  String customerOrderTotalDiffers(String total, String confirmed) {
    return 'ເມນູຫາກໍປ່ຽນແປງ ດັ່ງນັ້ນຍອດລວມສຸດທ້າຍແມ່ນ $total ບໍ່ແມ່ນ $confirmed ທີ່ທ່ານຢືນຢັນ.';
  }

  @override
  String get paymentStaticQrTapToEnlarge => 'ແຕະທີ່ QR ເພື່ອຂະຫຍາຍ';

  @override
  String get paymentStaticQrZoomHint => 'ໃຊ້ສອງນິ້ວເພື່ອຂະຫຍາຍ ຫຼື ຫຍໍ້';

  @override
  String get commonClose => 'ປິດ';

  @override
  String get paymentStaticSaveShareHint =>
      'ໃນເມນູແບ່ງປັນຂອງໂທລະສັບ ເລືອກບັນທຶກຮູບ ເພື່ອເກັບ QR ໄວ້ໃນຮູບຖ່າຍຂອງທ່ານ.';

  @override
  String get paymentStaticSavedToDownloads =>
      'ບັນທຶກ QR ໄວ້ໃນການດາວໂຫຼດຂອງບຣາວເຊີແລ້ວ ທ່ານສາມາດເປີດຮູບນັ້ນ ແລ້ວບັນທຶກລົງໃນຮູບຖ່າຍໄດ້.';

  @override
  String get orderPaymentReceived => 'ໄດ້ຮັບການຊຳລະແລ້ວ';

  @override
  String get orderCancelThisOrder => 'ຍົກເລີກອໍເດີນີ້';

  @override
  String get orderCancelQuestion =>
      'ທ່ານຕ້ອງການຍົກເລີກອໍເດີນີ້ແທ້ບໍ? ກະລຸນາກວດສອບກັບລູກຄ້າອີກຄັ້ງ.';

  @override
  String get commonYes => 'ແມ່ນ';

  @override
  String get commonNo => 'ບໍ່';

  @override
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  ) {
    return 'ທ່ານໄດ້ຮັບການຊຳລະສຳລັບອໍເດີ $items ຈຳນວນ $total ຂອງລູກຄ້າ $customer ແລ້ວບໍ? ກະລຸນາເລືອກສະຖານະໃໝ່ຂອງອໍເດີ.';
  }

  @override
  String orderMoveToStatus(String status) {
    return 'ປ່ຽນເປັນ $status';
  }

  @override
  String get orderCustomerNameMissing => 'ບໍ່ຮູ້ຊື່';

  @override
  String orderStatusChangeQuestion(String from, String to) {
    return 'ທ່ານແນ່ໃຈບໍວ່າຕ້ອງການປ່ຽນສະຖານະອໍເດີຈາກ $from ເປັນ $to?';
  }

  @override
  String get orderSwitchPaymentMethod => 'ປ່ຽນວິທີຊຳລະເງິນ';

  @override
  String orderSwitchMethodQuestion(String current, String other) {
    return 'ທ່ານຕ້ອງການປ່ຽນວິທີຊຳລະເງິນຈາກ $current ເປັນ $other ບໍ?';
  }

  @override
  String get orderSwitchStaticNotSetUp =>
      'ຍັງບໍ່ໄດ້ຕັ້ງຄ່າ QR ໂອນເງິນໃນເຊີບເວີ';

  @override
  String get customerUnpaidBlocksOrder =>
      'ທ່ານມີອໍເດີທີ່ກຳລັງລໍຖ້າການຊຳລະເງິນ. ທ່ານສາມາດສັ່ງໃໝ່ໄດ້ຫຼັງຈາກຮ້ານຢືນຢັນວ່າໄດ້ຮັບເງິນແລ້ວ. ຖ້າທ່ານຈ່າຍແລ້ວ ຫຼື ຕ້ອງການຍົກເລີກອໍເດີນັ້ນ, ກະລຸນາແຈ້ງຮ້ານ.';

  @override
  String get customerUnpaidOpenPayment => 'ເປີດໜ້າຊຳລະເງິນ';

  @override
  String customerIncreaseAmount(String name) {
    return 'ເພີ່ມຈຳນວນ: $name';
  }

  @override
  String customerDecreaseAmount(String name) {
    return 'ຫຼຸດຈຳນວນ: $name';
  }

  @override
  String customerToppingLimit(int max) {
    return 'ທັອບປິ້ງສູງສຸດ $max ຢ່າງຕໍ່ຈານ';
  }

  @override
  String get toppingAmountEach => 'ຕໍ່ຈານ';

  @override
  String get customerChangeDish => 'ປ່ຽນແປງອາຫານ';
}
