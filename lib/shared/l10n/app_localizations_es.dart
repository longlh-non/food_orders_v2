// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitleCustomer => 'Pedir comida';

  @override
  String get appTitleRestaurant => 'Pedir comida — Restaurante';

  @override
  String get statusAwaitingPayment => 'Pendiente de pago';

  @override
  String get statusPreparing => 'En preparación';

  @override
  String get statusCancelled => 'Cancelado';

  @override
  String get paymentCash => 'Efectivo';

  @override
  String get paymentBankTransfer => 'Transferencia bancaria';

  @override
  String get commonCancel => 'Cancelar';

  @override
  String get commonConfirm => 'Confirmar';

  @override
  String get commonSave => 'Guardar';

  @override
  String get commonRetry => 'Reintentar';

  @override
  String get commonDownload => 'Descargar';

  @override
  String get staffLoginTitle => 'Acceso del personal';

  @override
  String get staffIdLabel => 'ID de personal';

  @override
  String get staffPasswordLabel => 'Contraseña del personal';

  @override
  String get staffPlainCharsError =>
      'Usa solo letras sin acentos, números y símbolos comunes';

  @override
  String get staffWrongCredentials => 'ID de personal o contraseña incorrectos';

  @override
  String get tooManyTriesLater =>
      'Demasiados intentos fallidos. Inténtalo de nuevo más tarde.';

  @override
  String tooManyTriesWait(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other:
          'Demasiados intentos fallidos. Inténtalo de nuevo en $seconds segundos.',
      one:
          'Demasiados intentos fallidos. Inténtalo de nuevo en $seconds segundo.',
    );
    return '$_temp0';
  }

  @override
  String get exportTitle => 'Exportar pedidos del mes';

  @override
  String get exportMonthLabel => 'Mes';

  @override
  String get exportReportLabel => 'Tipo de informe';

  @override
  String get exportSummaryOption => 'Informe resumen diario (Excel)';

  @override
  String get exportDetailOption => 'Detalle de cada pedido del mes (Excel)';

  @override
  String get exportLinesOption => 'Lista de líneas de pedido (CSV)';

  @override
  String get exportDisabled => 'La exportación está desactivada en el servidor';

  @override
  String get exportNotConfigured =>
      'Los datos del local no están configurados en el servidor';

  @override
  String get exportFailed =>
      'No se pudieron exportar los datos. Inténtalo de nuevo.';

  @override
  String get ordersTitle => 'Pedidos entrantes';

  @override
  String get ordersEmpty => 'Aún no hay pedidos. Esperando clientes…';

  @override
  String get ordersColumnHandled => 'Pedidos recibidos';

  @override
  String get ordersColumnWaiting => 'Pendientes de confirmar el pago';

  @override
  String get ordersHandledEmpty => 'Aún no hay pedidos recibidos.';

  @override
  String get ordersWaitingEmpty =>
      'No hay pedidos pendientes de confirmar el pago.';

  @override
  String ordersWaitingCountSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pedidos pendientes de confirmar el pago',
      one: '$count pedido pendiente de confirmar el pago',
    );
    return '$_temp0';
  }

  @override
  String get ordersEditMenuTooltip => 'Editar menú';

  @override
  String get ordersExportTooltip => 'Exportar pedidos del mes';

  @override
  String orderNewFrom(String customerName) {
    return 'Pedido nuevo de $customerName';
  }

  @override
  String orderNewFromWaitingTransfer(String customerName) {
    return 'Pedido nuevo de $customerName — pendiente de transferencia';
  }

  @override
  String get orderUpdateFailed =>
      'No se pudo actualizar el pedido. Inténtalo de nuevo.';

  @override
  String orderCardTitle(String shortId, String customerName) {
    return 'Pedido #$shortId — $customerName';
  }

  @override
  String orderTotal(String total) {
    return 'Total: $total';
  }

  @override
  String get statusFinished => 'Servido';

  @override
  String get orderMarkFinished => 'Marcar como servido';

  @override
  String get orderCheckPaidNote =>
      'Por favor, compruebe si el pedido ha sido pagado';

  @override
  String get orderCancel => 'Cancelar pedido';

  @override
  String get orderCancelConfirm => '¿Cancelar este pedido?';

  @override
  String get orderCancelPaidNote =>
      'Es posible que el cliente ya haya pagado. Gestione cualquier reembolso manualmente, fuera de la aplicación.';

  @override
  String get orderCancelFinalNote =>
      'Un pedido cancelado no se puede restaurar.';

  @override
  String get orderChangeStatus => 'Cambiar estado';

  @override
  String get orderChangeStatusFinishedNote => 'Esto cambia el informe mensual.';

  @override
  String get orderChangeStatusNotAllowed =>
      'No se puede cambiar el estado de este pedido.';

  @override
  String get orderChangeStatusCancelled =>
      'El pedido está cancelado y no se puede cambiar.';

  @override
  String get orderUnpaid => 'Sin pagar';

  @override
  String orderTransferContent(String reference) {
    return 'Concepto de la transferencia: $reference';
  }

  @override
  String get orderPaymentExpired => 'Pago caducado';

  @override
  String get orderConfirmTransferReceived => 'Transferencia recibida';

  @override
  String get orderConfirmCashReceived => 'Efectivo recibido';

  @override
  String get orderSwitchToCash => 'Cambiar a efectivo';

  @override
  String get payDisabled => 'Esta función está desactivada en el servidor';

  @override
  String get payTryLater => 'Inténtalo de nuevo más tarde.';

  @override
  String get payConflict => 'Este pedido ya fue gestionado';

  @override
  String get payFailed => 'No se pudo actualizar. Inténtalo de nuevo.';

  @override
  String get menuEditTitle => 'Editar menú';

  @override
  String get menuLoadFailed => 'No se pudo cargar el menú.';

  @override
  String get menuEmpty => 'El menú está vacío.';

  @override
  String get menuInStock => 'Disponible';

  @override
  String get menuSoldOut => 'Agotado';

  @override
  String menuItemSubtitle(String price, String stock) {
    return '$price · $stock';
  }

  @override
  String menuEditPriceTooltip(String name) {
    return 'Editar precio de $name';
  }

  @override
  String menuInStockSemantics(String name) {
    return 'Disponible: $name';
  }

  @override
  String menuEditPriceTitle(String name) {
    return 'Editar precio de $name';
  }

  @override
  String get menuPriceLabel => 'Precio (VND)';

  @override
  String get menuPriceRangeError =>
      'Introduce un número entero de 0 a 1.000.000';

  @override
  String get menuPriceInvalid =>
      'Precio no válido. Introduce un número entero de 0 a 1.000.000';

  @override
  String get menuEditingDisabled =>
      'La edición del menú está desactivada en el servidor';

  @override
  String get menuItemNotFound =>
      'No se encontró este artículo. Recarga la página.';

  @override
  String get menuSaveFailed => 'No se pudo guardar. Inténtalo de nuevo.';

  @override
  String get customerMenuTitle => 'Menú';

  @override
  String customerCartPriceChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Los precios de $count artículos del carrito han cambiado.',
      one: 'El precio de $count artículo del carrito ha cambiado.',
    );
    return '$_temp0';
  }

  @override
  String customerCartRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count artículos ya no están en el menú y se quitaron del carrito.',
      one: '$count artículo ya no está en el menú y se quitó del carrito.',
    );
    return '$_temp0';
  }

  @override
  String customerOrderStatusSnack(String shortId, String status) {
    return 'Pedido #$shortId: $status';
  }

  @override
  String customerOrderExpiredSnack(String shortId) {
    return 'Pedido #$shortId: el pago ha caducado';
  }

  @override
  String customerOrderNowTransferSnack(String id) {
    return 'Pedido #$id: el local lo ha cambiado a transferencia bancaria, realiza el pago';
  }

  @override
  String customerOrderNowCashSnack(String id) {
    return 'Pedido #$id: el local lo ha cambiado a efectivo';
  }

  @override
  String get customerMenuLoadFailed => 'No se pudo cargar el menú';

  @override
  String get customerCartTooltip => 'Carrito';

  @override
  String get customerCategoryFood => 'Comida';

  @override
  String get customerCategoryDrink => 'Bebidas';

  @override
  String get customerCategorySnack => 'Para picar';

  @override
  String get customerCategoryNibble => 'Tentempiés';

  @override
  String get customerCategoryEmpty => 'Aún no hay artículos en esta categoría';

  @override
  String get customerYourOrders => 'Tus pedidos';

  @override
  String get customerOrderExpired => 'Pago caducado';

  @override
  String customerAddItem(String name) {
    return 'Añadir $name';
  }

  @override
  String customerAdded(String names) {
    return 'Añadido: $names';
  }

  @override
  String get customerSoldOut => 'Agotado';

  @override
  String get customerCartTitle => 'Tu carrito';

  @override
  String get customerCartEmpty => 'Tu carrito está vacío.';

  @override
  String customerPricePerItem(String price) {
    return '$price / unidad';
  }

  @override
  String get customerNameLabel => 'Tu nombre';

  @override
  String get customerNameRequired => 'Introduce tu nombre';

  @override
  String customerCartTotal(String total) {
    return 'Total: $total';
  }

  @override
  String get customerOrderFailed =>
      'No se pudo realizar el pedido. Inténtalo de nuevo.';

  @override
  String get customerTransferOff =>
      'La transferencia bancaria no está activada';

  @override
  String customerCashOrderPlaced(String name) {
    return '¡Gracias, $name! El local ha recibido tu pedido y confirmará tu pago.';
  }

  @override
  String get customerToppingsTitle => 'Extras';

  @override
  String get customerBack => 'Atrás';

  @override
  String customerEditItem(String name) {
    return 'Editar $name';
  }

  @override
  String get customerAddButton => 'Añadir';

  @override
  String get customerPayNotFound => 'No se encontró el pedido.';

  @override
  String get customerPayChecking => 'Comprobando el pago…';

  @override
  String get customerPayCancelled => 'Tu pedido fue cancelado.';

  @override
  String get customerPayReceived => 'Pago recibido. ¡Gracias!';

  @override
  String get customerPayCashOrder => 'Tu pedido se pagará en efectivo.';

  @override
  String get customerPayRecheck => 'Comprobar de nuevo';

  @override
  String get customerBackToMenu => 'Volver al menú';

  @override
  String get customerSwitchToCash => 'Cambiar a efectivo';

  @override
  String get customerPayInstruction =>
      'Haz la transferencia en 5 minutos para conservar tu pedido.';

  @override
  String customerCountdown(String time) {
    return 'Quedan $time';
  }

  @override
  String get customerBank => 'Banco';

  @override
  String get customerAccountNumber => 'Número de cuenta';

  @override
  String get customerAccountName => 'Titular de la cuenta';

  @override
  String get customerAmount => 'Importe';

  @override
  String get customerTransferContent => 'Concepto de la transferencia';

  @override
  String get customerQrLoadFailed => 'No se pudo cargar el código QR.';

  @override
  String get customerCashHint => 'Cambia a efectivo si no quieres pagar ahora';

  @override
  String get customerPayChanged =>
      'Tu pedido acaba de cambiar, comprobando de nuevo';

  @override
  String get customerPayActionFailed =>
      'No se pudo completar. Inténtalo de nuevo.';

  @override
  String get customerPayTooLate =>
      'Han pasado más de 15 minutos. Haz el pedido de nuevo o avisa al local.';

  @override
  String get customerPayExpired =>
      'El plazo de pago de tu pedido ha terminado. ¿Quieres pagar en efectivo?';

  @override
  String get customerPayTransferUnavailable =>
      'La transferencia bancaria no está disponible por ahora';

  @override
  String get customerNewQr => 'Crear un código QR nuevo';

  @override
  String get customerQrSemantics => 'Código QR de transferencia bancaria';

  @override
  String get menuAddTooltip => 'Añadir plato';

  @override
  String get menuAddTitle => 'Añadir un plato nuevo';

  @override
  String get menuAddAction => 'Añadir';

  @override
  String get menuAddNameLabel => 'Nombre';

  @override
  String get menuAddDescriptionLabel => 'Descripción (opcional)';

  @override
  String get menuAddCategoryLabel => 'Categoría';

  @override
  String get menuAddCategoryRequired => 'Elige una categoría';

  @override
  String get menuAddAllowToppingsLabel => 'Permitir extras';

  @override
  String get menuAddImageLabel => 'Nombre del archivo de imagen (opcional)';

  @override
  String get menuAddImageHelp =>
      'El archivo ya debe estar en la carpeta de imágenes del servidor.';

  @override
  String get menuAddNameError => 'Escribe un nombre, de hasta 100 caracteres';

  @override
  String get menuAddDescriptionError =>
      'La descripción admite hasta 500 caracteres';

  @override
  String get menuAddImageError =>
      'Nombre de archivo no válido. Usa minúsculas, dígitos y -, y termina en .jpg, .jpeg, .png o .webp';

  @override
  String get menuAddDuplicate =>
      'Ya existe un plato con ese nombre en esta categoría';

  @override
  String get menuFull => 'El menú está lleno, no se pueden añadir más platos';

  @override
  String menuAddedSnack(String name) {
    return 'Añadido: $name';
  }

  @override
  String get staffLoginButton => 'Iniciar sesión';

  @override
  String get staffLoginBusy => 'Iniciando sesión…';

  @override
  String get staffDeviceLabelLabel => 'Nombre del dispositivo (opcional)';

  @override
  String get staffDeviceLabelHint => 'Por ejemplo: Tableta de cocina';

  @override
  String get staffLoginDisabled =>
      'El acceso del personal no está habilitado en el servidor';

  @override
  String get staffLoginFailed =>
      'No se pudo iniciar sesión. Inténtalo de nuevo.';

  @override
  String get staffLogout => 'Cerrar sesión';

  @override
  String get staffSessionEnded =>
      'Tu sesión ha terminado. Vuelve a iniciar sesión.';

  @override
  String get exportPasswordNote =>
      'Vuelve a introducir la contraseña para exportar el archivo';

  @override
  String get paymentBankTransferStatic => 'Transferencia bancaria';

  @override
  String get statusPaid => 'Pagado';

  @override
  String paymentStaticMessage(String amount) {
    return 'Por favor, transfiere $amount a la cuenta de abajo o escanea el código que está en el local y luego avisa al dueño. ¡Muchas gracias!';
  }

  @override
  String get paymentStaticDownload => 'Descargar código QR';

  @override
  String get paymentStaticDownloadFailed => 'No se pudo descargar el código QR';

  @override
  String get paymentStaticAwaitingStaff =>
      'Después de transferir, avisa al dueño para que se confirme el pago.';

  @override
  String get paymentStaticQrSemantics => 'Código QR de transferencia del local';

  @override
  String paymentStaticReference(String items) {
    return 'Concepto de la transferencia: $items';
  }

  @override
  String get paymentStaticReferenceCopy => 'Copiar concepto';

  @override
  String get paymentStaticReferenceCopied => 'Copiado';

  @override
  String get paymentStaticCopyFailed =>
      'No se pudo copiar. Escriba el contenido de arriba en su transferencia.';

  @override
  String get customerOrderMenuChanged =>
      'El menú acaba de cambiar (algún plato está agotado o cambió de precio). Revise su carrito y vuelva a pedir.';

  @override
  String get customerOrderTooMany =>
      'Está pidiendo demasiado rápido. Inténtelo de nuevo en unos minutos.';

  @override
  String get customerTransferBusy =>
      'Ahora hay muchos pedidos por transferencia sin pagar. Elija efectivo o inténtelo más tarde.';

  @override
  String get customerOrderNotFoundHere =>
      'No se encontró este pedido en este dispositivo. Pregunte al local.';

  @override
  String get customerOrderMenuChangedDetail =>
      'El menú acaba de cambiar. Revise su carrito y vuelva a hacer el pedido:';

  @override
  String customerChangeSoldOut(String name) {
    return '$name está agotado';
  }

  @override
  String customerChangePrice(String name, String from, String to) {
    return 'el precio de $name cambió de $from → $to';
  }

  @override
  String customerChangeToppingGone(String name) {
    return '$name ya no está disponible';
  }

  @override
  String get customerPayMethodTitle => 'Método de pago';

  @override
  String get customerPayTransferVietQr => 'Transferencia bancaria (VietQR)';

  @override
  String get customerChooseMethodFirst => 'Por favor, elija un método de pago';

  @override
  String get customerCheckoutButton => 'Pagar';

  @override
  String get customerConfirmTitle => 'Confirme su pedido';

  @override
  String get customerConfirmPay => 'Pagar';

  @override
  String get customerConfirmBack => 'Volver para editar el pedido';

  @override
  String customerConfirmName(String name) {
    return 'Nombre: $name';
  }

  @override
  String customerConfirmLine(int quantity, String name) {
    return '$quantity × $name';
  }

  @override
  String get customerConfirmChangedTitle =>
      'Los precios o artículos de su pedido han cambiado desde que los eligió:';

  @override
  String customerConfirmChangedTotal(String total) {
    return 'Nuevo total: $total. Por favor, revíselo y confirme de nuevo.';
  }

  @override
  String customerOrderTotalDiffers(String total, String confirmed) {
    return 'El menú acaba de cambiar, por lo que el total final es $total, no los $confirmed que confirmó.';
  }

  @override
  String get paymentStaticQrTapToEnlarge => 'Toque el código QR para ampliarlo';

  @override
  String get paymentStaticQrZoomHint => 'Use dos dedos para acercar o alejar';

  @override
  String get commonClose => 'Cerrar';

  @override
  String get paymentStaticSaveShareHint =>
      'En el menú de compartir de su teléfono, elija guardar la imagen para tener el código QR en sus fotos.';

  @override
  String get paymentStaticSavedToDownloads =>
      'El código QR se guardó en las descargas de su navegador. Puede abrirlo allí y guardarlo en sus fotos.';

  @override
  String get orderPaymentReceived => 'Pago recibido';

  @override
  String get orderCancelThisOrder => 'Cancelar este pedido';

  @override
  String get orderCancelQuestion =>
      '¿De verdad quiere cancelar este pedido? Vuelva a comprobarlo con el cliente.';

  @override
  String get commonYes => 'Sí';

  @override
  String get commonNo => 'No';

  @override
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  ) {
    return '¿Ha recibido el pago del pedido de $items por $total del cliente $customer? Elija el nuevo estado del pedido.';
  }

  @override
  String orderMoveToStatus(String status) {
    return 'Pasar a $status';
  }

  @override
  String get orderCustomerNameMissing => 'nombre no indicado';

  @override
  String orderStatusChangeQuestion(String from, String to) {
    return '¿Seguro que quiere cambiar el estado del pedido de $from a $to?';
  }

  @override
  String get orderSwitchPaymentMethod => 'Cambiar método de pago';

  @override
  String orderSwitchMethodQuestion(String current, String other) {
    return '¿Quiere cambiar el método de pago de $current a $other?';
  }

  @override
  String get orderSwitchStaticNotSetUp =>
      'El código QR de transferencia no está configurado en el servidor';

  @override
  String get customerUnpaidBlocksOrder =>
      'Tienes un pedido pendiente de pago. Podrás hacer un pedido nuevo cuando el local confirme que ha recibido el dinero. Si ya has pagado o quieres cancelar ese pedido, avisa al local.';

  @override
  String get customerUnpaidOpenPayment => 'Abrir la página de pago';

  @override
  String customerIncreaseAmount(String name) {
    return 'Aumentar cantidad: $name';
  }

  @override
  String customerDecreaseAmount(String name) {
    return 'Reducir cantidad: $name';
  }

  @override
  String customerToppingLimit(int max) {
    return 'Máximo $max extras por plato';
  }

  @override
  String get toppingAmountEach => 'por plato';

  @override
  String get customerChangeDish => 'Editar el plato';
}
