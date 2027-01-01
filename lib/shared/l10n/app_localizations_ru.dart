// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitleCustomer => 'Заказ еды';

  @override
  String get appTitleRestaurant => 'Заказ еды — Ресторан';

  @override
  String get statusAwaitingPayment => 'Ожидает оплаты';

  @override
  String get statusPreparing => 'Готовится';

  @override
  String get statusCancelled => 'Отменён';

  @override
  String get paymentCash => 'Наличные';

  @override
  String get paymentBankTransfer => 'Банковский перевод';

  @override
  String get commonCancel => 'Отмена';

  @override
  String get commonConfirm => 'Подтвердить';

  @override
  String get commonSave => 'Сохранить';

  @override
  String get commonRetry => 'Повторить';

  @override
  String get commonDownload => 'Скачать';

  @override
  String get staffLoginTitle => 'Вход для сотрудников';

  @override
  String get staffIdLabel => 'ID сотрудника';

  @override
  String get staffPasswordLabel => 'Пароль сотрудника';

  @override
  String get staffPlainCharsError =>
      'Используйте только обычные буквы без диакритики, цифры и символы';

  @override
  String get staffWrongCredentials => 'Неверный ID сотрудника или пароль';

  @override
  String get tooManyTriesLater =>
      'Слишком много неудачных попыток. Повторите позже.';

  @override
  String tooManyTriesWait(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other:
          'Слишком много неудачных попыток. Повторите через $seconds секунды.',
      many: 'Слишком много неудачных попыток. Повторите через $seconds секунд.',
      few: 'Слишком много неудачных попыток. Повторите через $seconds секунды.',
      one: 'Слишком много неудачных попыток. Повторите через $seconds секунду.',
    );
    return '$_temp0';
  }

  @override
  String get exportTitle => 'Экспорт заказов за месяц';

  @override
  String get exportMonthLabel => 'Месяц';

  @override
  String get exportReportLabel => 'Тип отчёта';

  @override
  String get exportSummaryOption => 'Сводный отчёт по дням (Excel)';

  @override
  String get exportDetailOption =>
      'Подробности по каждому заказу за месяц (Excel)';

  @override
  String get exportLinesOption => 'Список позиций заказов (CSV)';

  @override
  String get exportDisabled => 'Экспорт отключён на сервере';

  @override
  String get exportNotConfigured => 'Данные заведения не настроены на сервере';

  @override
  String get exportFailed =>
      'Не удалось экспортировать данные. Повторите попытку.';

  @override
  String get ordersTitle => 'Входящие заказы';

  @override
  String get ordersEmpty => 'Заказов пока нет. Ждём клиентов…';

  @override
  String get ordersColumnHandled => 'Принятые заказы';

  @override
  String get ordersColumnWaiting => 'Ожидают подтверждения оплаты';

  @override
  String get ordersHandledEmpty => 'Принятых заказов пока нет.';

  @override
  String get ordersWaitingEmpty =>
      'Нет заказов, ожидающих подтверждения оплаты.';

  @override
  String ordersWaitingCountSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count заказа ожидают подтверждения оплаты',
      many: '$count заказов ожидают подтверждения оплаты',
      few: '$count заказа ожидают подтверждения оплаты',
      one: '$count заказ ожидает подтверждения оплаты',
    );
    return '$_temp0';
  }

  @override
  String get ordersEditMenuTooltip => 'Редактировать меню';

  @override
  String get ordersExportTooltip => 'Экспорт заказов за месяц';

  @override
  String orderNewFrom(String customerName) {
    return 'Новый заказ от $customerName';
  }

  @override
  String orderNewFromWaitingTransfer(String customerName) {
    return 'Новый заказ от $customerName — ожидает банковского перевода';
  }

  @override
  String get orderUpdateFailed =>
      'Не удалось обновить заказ. Повторите попытку.';

  @override
  String orderCardTitle(String shortId, String customerName) {
    return 'Заказ #$shortId — $customerName';
  }

  @override
  String orderTotal(String total) {
    return 'Итого: $total';
  }

  @override
  String get statusFinished => 'Подан';

  @override
  String get orderMarkFinished => 'Отметить поданным';

  @override
  String get orderCheckPaidNote => 'Пожалуйста, проверьте, оплачен ли заказ';

  @override
  String get orderCancel => 'Отменить заказ';

  @override
  String get orderCancelConfirm => 'Отменить этот заказ?';

  @override
  String get orderCancelPaidNote =>
      'Клиент мог уже оплатить. Возврат средств оформляйте вручную, вне приложения.';

  @override
  String get orderCancelFinalNote => 'Отменённый заказ нельзя вернуть.';

  @override
  String get orderChangeStatus => 'Изменить статус';

  @override
  String get orderChangeStatusFinishedNote => 'Это изменит месячный отчёт.';

  @override
  String get orderChangeStatusNotAllowed =>
      'Статус этого заказа нельзя изменить.';

  @override
  String get orderChangeStatusCancelled =>
      'Заказ отменён и не может быть изменён.';

  @override
  String get orderUnpaid => 'Не оплачен';

  @override
  String orderTransferContent(String reference) {
    return 'Назначение перевода: $reference';
  }

  @override
  String get orderPaymentExpired => 'Время оплаты истекло';

  @override
  String get orderConfirmTransferReceived => 'Перевод получен';

  @override
  String get orderConfirmCashReceived => 'Наличные получены';

  @override
  String get orderSwitchToCash => 'Перейти на наличные';

  @override
  String get payDisabled => 'Эта функция отключена на сервере';

  @override
  String get payTryLater => 'Повторите позже.';

  @override
  String get payConflict => 'Этот заказ уже обработан';

  @override
  String get payFailed => 'Не удалось обновить. Повторите попытку.';

  @override
  String get menuEditTitle => 'Редактирование меню';

  @override
  String get menuLoadFailed => 'Меню не удалось загрузить.';

  @override
  String get menuEmpty => 'Меню пусто.';

  @override
  String get menuInStock => 'В наличии';

  @override
  String get menuSoldOut => 'Нет в наличии';

  @override
  String menuItemSubtitle(String price, String stock) {
    return '$price · $stock';
  }

  @override
  String menuEditPriceTooltip(String name) {
    return 'Изменить цену: $name';
  }

  @override
  String menuInStockSemantics(String name) {
    return 'В наличии: $name';
  }

  @override
  String menuEditPriceTitle(String name) {
    return 'Изменить цену: $name';
  }

  @override
  String get menuPriceLabel => 'Цена (VND)';

  @override
  String get menuPriceRangeError => 'Введите целое число от 0 до 1 000 000';

  @override
  String get menuPriceInvalid =>
      'Недопустимая цена. Введите целое число от 0 до 1 000 000';

  @override
  String get menuEditingDisabled => 'Редактирование меню отключено на сервере';

  @override
  String get menuItemNotFound => 'Элемент не найден. Перезагрузите страницу.';

  @override
  String get menuSaveFailed => 'Не удалось сохранить. Повторите попытку.';

  @override
  String get customerMenuTitle => 'Меню';

  @override
  String customerCartPriceChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Цены $count товара в корзине изменились.',
      many: 'Цены $count товаров в корзине изменились.',
      few: 'Цены $count товаров в корзине изменились.',
      one: 'Цена $count товара в корзине изменилась.',
    );
    return '$_temp0';
  }

  @override
  String customerCartRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count блюда больше нет в меню, оно удалено из корзины.',
      many: '$count блюд больше нет в меню, они удалены из корзины.',
      few: '$count блюд больше нет в меню, они удалены из корзины.',
      one: '$count блюда больше нет в меню, оно удалено из корзины.',
    );
    return '$_temp0';
  }

  @override
  String customerOrderStatusSnack(String shortId, String status) {
    return 'Заказ #$shortId: $status';
  }

  @override
  String customerOrderExpiredSnack(String shortId) {
    return 'Заказ #$shortId: время оплаты истекло';
  }

  @override
  String customerOrderNowTransferSnack(String id) {
    return 'Заказ #$id: заведение изменило оплату на банковский перевод, пожалуйста, оплатите';
  }

  @override
  String customerOrderNowCashSnack(String id) {
    return 'Заказ #$id: заведение изменило оплату на наличные';
  }

  @override
  String get customerMenuLoadFailed => 'Не удалось загрузить меню';

  @override
  String get customerCartTooltip => 'Корзина';

  @override
  String get customerCategoryFood => 'Еда';

  @override
  String get customerCategoryDrink => 'Напитки';

  @override
  String get customerCategorySnack => 'Закуски';

  @override
  String get customerCategoryNibble => 'Перекусы';

  @override
  String get customerCategoryEmpty => 'В этой категории пока нет блюд';

  @override
  String get customerYourOrders => 'Ваши заказы';

  @override
  String get customerOrderExpired => 'Время оплаты истекло';

  @override
  String customerAddItem(String name) {
    return 'Добавить: $name';
  }

  @override
  String customerAdded(String names) {
    return 'Добавлено: $names';
  }

  @override
  String get customerSoldOut => 'Нет в наличии';

  @override
  String get customerCartTitle => 'Ваша корзина';

  @override
  String get customerCartEmpty => 'Корзина пуста.';

  @override
  String customerPricePerItem(String price) {
    return '$price / шт.';
  }

  @override
  String get customerNameLabel => 'Ваше имя';

  @override
  String get customerNameRequired => 'Пожалуйста, введите ваше имя';

  @override
  String customerCartTotal(String total) {
    return 'Итого: $total';
  }

  @override
  String get customerOrderFailed =>
      'Не удалось оформить заказ. Попробуйте ещё раз.';

  @override
  String get customerTransferOff => 'Банковский перевод не включён';

  @override
  String customerCashOrderPlaced(String name) {
    return 'Спасибо, $name! Заказ получен, заведение подтвердит оплату.';
  }

  @override
  String get customerToppingsTitle => 'Добавки';

  @override
  String get customerBack => 'Назад';

  @override
  String customerEditItem(String name) {
    return 'Изменить: $name';
  }

  @override
  String get customerAddButton => 'Добавить';

  @override
  String get customerPayNotFound => 'Заказ не найден.';

  @override
  String get customerPayChecking => 'Проверяем оплату…';

  @override
  String get customerPayCancelled => 'Ваш заказ отменён.';

  @override
  String get customerPayReceived => 'Оплата получена. Спасибо!';

  @override
  String get customerPayCashOrder => 'Ваш заказ будет оплачен наличными.';

  @override
  String get customerPayRecheck => 'Проверить снова';

  @override
  String get customerBackToMenu => 'Назад в меню';

  @override
  String get customerSwitchToCash => 'Перейти на оплату наличными';

  @override
  String get customerPayInstruction =>
      'Переведите деньги в течение 5 минут, чтобы сохранить заказ.';

  @override
  String customerCountdown(String time) {
    return 'Осталось $time';
  }

  @override
  String get customerBank => 'Банк';

  @override
  String get customerAccountNumber => 'Номер счёта';

  @override
  String get customerAccountName => 'Владелец счёта';

  @override
  String get customerAmount => 'Сумма';

  @override
  String get customerTransferContent => 'Назначение платежа';

  @override
  String get customerQrLoadFailed => 'Не удалось загрузить QR-код.';

  @override
  String get customerCashHint =>
      'Перейдите на оплату наличными, если не хотите платить сейчас';

  @override
  String get customerPayChanged =>
      'Ваш заказ только что изменился, проверяем снова';

  @override
  String get customerPayActionFailed => 'Не получилось. Попробуйте ещё раз.';

  @override
  String get customerPayTooLate =>
      'Прошло более 15 минут. Оформите заказ заново или сообщите в заведение.';

  @override
  String get customerPayExpired =>
      'Время оплаты вашего заказа истекло. Хотите заплатить наличными?';

  @override
  String get customerPayTransferUnavailable =>
      'Банковский перевод временно недоступен';

  @override
  String get customerNewQr => 'Создать новый QR-код';

  @override
  String get customerQrSemantics => 'QR-код для банковского перевода';

  @override
  String get menuAddTooltip => 'Добавить блюдо';

  @override
  String get menuAddTitle => 'Добавить новое блюдо';

  @override
  String get menuAddAction => 'Добавить';

  @override
  String get menuAddNameLabel => 'Название';

  @override
  String get menuAddDescriptionLabel => 'Описание (необязательно)';

  @override
  String get menuAddCategoryLabel => 'Категория';

  @override
  String get menuAddCategoryRequired => 'Выберите категорию';

  @override
  String get menuAddAllowToppingsLabel => 'Разрешить добавки';

  @override
  String get menuAddImageLabel => 'Имя файла картинки (необязательно)';

  @override
  String get menuAddImageHelp =>
      'Файл уже должен лежать в папке с картинками на сервере.';

  @override
  String get menuAddNameError => 'Введите название, не более 100 символов';

  @override
  String get menuAddDescriptionError => 'Описание: не более 500 символов';

  @override
  String get menuAddImageError =>
      'Недопустимое имя файла. Используйте строчные буквы, цифры и -, окончание .jpg, .jpeg, .png или .webp';

  @override
  String get menuAddDuplicate =>
      'Блюдо с таким названием уже есть в этой категории';

  @override
  String get menuFull => 'Меню заполнено, добавить ещё блюда нельзя';

  @override
  String menuAddedSnack(String name) {
    return 'Добавлено: $name';
  }

  @override
  String get staffLoginButton => 'Войти';

  @override
  String get staffLoginBusy => 'Вход в систему…';

  @override
  String get staffDeviceLabelLabel => 'Название устройства (необязательно)';

  @override
  String get staffDeviceLabelHint => 'Например: планшет на кухне';

  @override
  String get staffLoginDisabled => 'Вход для сотрудников не включён на сервере';

  @override
  String get staffLoginFailed => 'Не удалось войти. Попробуйте снова.';

  @override
  String get staffLogout => 'Выйти';

  @override
  String get staffSessionEnded => 'Сессия истекла. Войдите снова.';

  @override
  String get exportPasswordNote =>
      'Введите пароль ещё раз, чтобы экспортировать файл';

  @override
  String get paymentBankTransferStatic => 'Банковский перевод';

  @override
  String get statusPaid => 'Оплачено';

  @override
  String paymentStaticMessage(String amount) {
    return 'Пожалуйста, переведите $amount на счёт ниже или отсканируйте код, размещённый в кафе, а затем сообщите владельцу. Большое спасибо!';
  }

  @override
  String get paymentStaticDownload => 'Скачать QR-код';

  @override
  String get paymentStaticDownloadFailed => 'Не удалось скачать QR-код';

  @override
  String get paymentStaticAwaitingStaff =>
      'После перевода сообщите владельцу для подтверждения оплаты.';

  @override
  String get paymentStaticQrSemantics => 'QR-код для перевода в кафе';

  @override
  String paymentStaticReference(String items) {
    return 'Назначение платежа: $items';
  }

  @override
  String get paymentStaticReferenceCopy => 'Скопировать';

  @override
  String get paymentStaticReferenceCopied => 'Скопировано';

  @override
  String get paymentStaticCopyFailed =>
      'Не удалось скопировать. Введите текст выше в переводе вручную.';

  @override
  String get customerOrderMenuChanged =>
      'Меню только что изменилось (блюдо закончилось или изменилась цена). Проверьте корзину и закажите снова.';

  @override
  String get customerOrderTooMany =>
      'Вы заказываете слишком быстро. Повторите попытку через несколько минут.';

  @override
  String get customerTransferBusy =>
      'Сейчас много неоплаченных заказов с оплатой переводом. Выберите оплату наличными или повторите позже.';

  @override
  String get customerOrderNotFoundHere =>
      'Этот заказ не найден на этом устройстве. Спросите у владельца заведения.';

  @override
  String get customerOrderMenuChangedDetail =>
      'Меню только что изменилось. Проверьте корзину и оформите заказ снова:';

  @override
  String customerChangeSoldOut(String name) {
    return '$name: нет в наличии';
  }

  @override
  String customerChangePrice(String name, String from, String to) {
    return 'цена $name изменилась с $from на $to';
  }

  @override
  String customerChangeToppingGone(String name) {
    return '$name больше нет в наличии';
  }

  @override
  String get customerPayMethodTitle => 'Способ оплаты';

  @override
  String get customerPayTransferVietQr => 'Банковский перевод (VietQR)';

  @override
  String get customerChooseMethodFirst => 'Пожалуйста, выберите способ оплаты';

  @override
  String get customerCheckoutButton => 'К оплате';

  @override
  String get customerConfirmTitle => 'Подтвердите заказ';

  @override
  String get customerConfirmPay => 'Оплатить';

  @override
  String get customerConfirmBack => 'Назад к редактированию заказа';

  @override
  String customerConfirmName(String name) {
    return 'Имя: $name';
  }

  @override
  String customerConfirmLine(int quantity, String name) {
    return '$quantity × $name';
  }

  @override
  String get customerConfirmChangedTitle =>
      'Цены или позиции в вашем заказе изменились с момента выбора:';

  @override
  String customerConfirmChangedTotal(String total) {
    return 'Новая сумма: $total. Пожалуйста, проверьте и подтвердите ещё раз.';
  }

  @override
  String customerOrderTotalDiffers(String total, String confirmed) {
    return 'Меню только что изменилось, поэтому итоговая сумма — $total, а не $confirmed, которую вы подтвердили.';
  }

  @override
  String get paymentStaticQrTapToEnlarge =>
      'Нажмите на QR-код, чтобы увеличить его';

  @override
  String get paymentStaticQrZoomHint =>
      'Используйте два пальца, чтобы увеличить или уменьшить';

  @override
  String get commonClose => 'Закрыть';

  @override
  String get paymentStaticSaveShareHint =>
      'В меню отправки на телефоне выберите сохранение изображения, чтобы QR-код попал в ваши фото.';

  @override
  String get paymentStaticSavedToDownloads =>
      'QR-код сохранён в загрузках браузера. Вы можете открыть его там и сохранить в свои фото.';

  @override
  String get orderPaymentReceived => 'Оплата получена';

  @override
  String get orderCancelThisOrder => 'Отменить этот заказ';

  @override
  String get orderCancelQuestion =>
      'Вы действительно хотите отменить этот заказ? Уточните ещё раз у клиента.';

  @override
  String get commonYes => 'Да';

  @override
  String get commonNo => 'Нет';

  @override
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  ) {
    return 'Вы получили оплату за заказ: $items, сумма $total, клиент: $customer? Выберите новый статус заказа.';
  }

  @override
  String orderMoveToStatus(String status) {
    return 'Перевести в статус «$status»';
  }

  @override
  String get orderCustomerNameMissing => 'имя не указано';

  @override
  String orderStatusChangeQuestion(String from, String to) {
    return 'Вы уверены, что хотите изменить статус заказа с «$from» на «$to»?';
  }

  @override
  String get orderSwitchPaymentMethod => 'Изменить способ оплаты';

  @override
  String orderSwitchMethodQuestion(String current, String other) {
    return 'Изменить способ оплаты с «$current» на «$other»?';
  }

  @override
  String get orderSwitchStaticNotSetUp =>
      'QR-код для перевода не настроен на сервере';

  @override
  String get customerUnpaidBlocksOrder =>
      'У вас есть заказ, ожидающий оплаты. Новый заказ можно оформить после того, как заведение подтвердит получение денег. Если вы уже оплатили или хотите отменить тот заказ, сообщите сотрудникам.';

  @override
  String get customerUnpaidOpenPayment => 'Открыть страницу оплаты';

  @override
  String customerIncreaseAmount(String name) {
    return 'Увеличить количество: $name';
  }

  @override
  String customerDecreaseAmount(String name) {
    return 'Уменьшить количество: $name';
  }

  @override
  String customerToppingLimit(int max) {
    return 'Максимум добавок на блюдо: $max';
  }

  @override
  String get toppingAmountEach => 'на порцию';

  @override
  String get customerChangeDish => 'Изменить блюдо';
}
