// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitleCustomer => 'Commande de repas';

  @override
  String get appTitleRestaurant => 'Commande de repas — Restaurant';

  @override
  String get statusAwaitingPayment => 'En attente de paiement';

  @override
  String get statusPreparing => 'En préparation';

  @override
  String get statusCancelled => 'Annulé';

  @override
  String get paymentCash => 'Espèces';

  @override
  String get paymentBankTransfer => 'Virement bancaire';

  @override
  String get commonCancel => 'Annuler';

  @override
  String get commonConfirm => 'Confirmer';

  @override
  String get commonSave => 'Enregistrer';

  @override
  String get commonRetry => 'Réessayer';

  @override
  String get commonDownload => 'Télécharger';

  @override
  String get staffLoginTitle => 'Connexion du personnel';

  @override
  String get staffIdLabel => 'Identifiant du personnel';

  @override
  String get staffPasswordLabel => 'Mot de passe du personnel';

  @override
  String get staffPlainCharsError =>
      'Utilisez uniquement des lettres sans accents, des chiffres et des symboles courants';

  @override
  String get staffWrongCredentials =>
      'Identifiant ou mot de passe du personnel incorrect';

  @override
  String get tooManyTriesLater =>
      'Trop de tentatives échouées. Réessayez plus tard.';

  @override
  String tooManyTriesWait(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Trop de tentatives échouées. Réessayez dans $seconds secondes.',
      one: 'Trop de tentatives échouées. Réessayez dans $seconds seconde.',
    );
    return '$_temp0';
  }

  @override
  String get exportTitle => 'Exporter les commandes du mois';

  @override
  String get exportMonthLabel => 'Mois';

  @override
  String get exportReportLabel => 'Type de rapport';

  @override
  String get exportSummaryOption => 'Rapport récapitulatif quotidien (Excel)';

  @override
  String get exportDetailOption => 'Détail de chaque commande du mois (Excel)';

  @override
  String get exportLinesOption => 'Liste des lignes de commande (CSV)';

  @override
  String get exportDisabled => 'L\'exportation est désactivée sur le serveur';

  @override
  String get exportNotConfigured =>
      'Les informations du commerce ne sont pas configurées sur le serveur';

  @override
  String get exportFailed => 'Impossible d\'exporter les données. Réessayez.';

  @override
  String get ordersTitle => 'Commandes entrantes';

  @override
  String get ordersEmpty =>
      'Aucune commande pour l\'instant. En attente de clients…';

  @override
  String get ordersColumnHandled => 'Commandes reçues';

  @override
  String get ordersColumnWaiting => 'En attente de confirmation du paiement';

  @override
  String get ordersHandledEmpty => 'Aucune commande reçue pour le moment.';

  @override
  String get ordersWaitingEmpty =>
      'Aucune commande en attente de confirmation du paiement.';

  @override
  String ordersWaitingCountSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commandes en attente de confirmation du paiement',
      one: '$count commande en attente de confirmation du paiement',
    );
    return '$_temp0';
  }

  @override
  String get ordersEditMenuTooltip => 'Modifier le menu';

  @override
  String get ordersExportTooltip => 'Exporter les commandes du mois';

  @override
  String orderNewFrom(String customerName) {
    return 'Nouvelle commande de $customerName';
  }

  @override
  String orderNewFromWaitingTransfer(String customerName) {
    return 'Nouvelle commande de $customerName — en attente de virement';
  }

  @override
  String get orderUpdateFailed =>
      'Impossible de mettre à jour la commande. Réessayez.';

  @override
  String orderCardTitle(String shortId, String customerName) {
    return 'Commande #$shortId — $customerName';
  }

  @override
  String orderTotal(String total) {
    return 'Total : $total';
  }

  @override
  String get statusFinished => 'Servi';

  @override
  String get orderMarkFinished => 'Marquer comme servi';

  @override
  String get orderCheckPaidNote =>
      'Veuillez vérifier si la commande a été payée';

  @override
  String get orderCancel => 'Annuler la commande';

  @override
  String get orderCancelConfirm => 'Annuler cette commande ?';

  @override
  String get orderCancelPaidNote =>
      'Le client a peut-être déjà payé. Gérez tout remboursement à la main, en dehors de l\'application.';

  @override
  String get orderCancelFinalNote =>
      'Une commande annulée ne peut pas être rétablie.';

  @override
  String get orderChangeStatus => 'Changer le statut';

  @override
  String get orderChangeStatusFinishedNote =>
      'Cela modifie le rapport mensuel.';

  @override
  String get orderChangeStatusNotAllowed =>
      'Le statut de cette commande ne peut pas être modifié.';

  @override
  String get orderChangeStatusCancelled =>
      'La commande est annulée et ne peut pas être modifiée.';

  @override
  String get orderUnpaid => 'Non payé';

  @override
  String orderTransferContent(String reference) {
    return 'Référence du virement : $reference';
  }

  @override
  String get orderPaymentExpired => 'Paiement expiré';

  @override
  String get orderConfirmTransferReceived => 'Virement reçu';

  @override
  String get orderConfirmCashReceived => 'Espèces reçues';

  @override
  String get orderSwitchToCash => 'Passer en espèces';

  @override
  String get payDisabled => 'Cette fonction est désactivée sur le serveur';

  @override
  String get payTryLater => 'Réessayez plus tard.';

  @override
  String get payConflict => 'Cette commande a déjà été traitée';

  @override
  String get payFailed => 'Impossible de mettre à jour. Réessayez.';

  @override
  String get menuEditTitle => 'Modifier le menu';

  @override
  String get menuLoadFailed => 'Impossible de charger le menu.';

  @override
  String get menuEmpty => 'Le menu est vide.';

  @override
  String get menuInStock => 'En stock';

  @override
  String get menuSoldOut => 'Épuisé';

  @override
  String menuItemSubtitle(String price, String stock) {
    return '$price · $stock';
  }

  @override
  String menuEditPriceTooltip(String name) {
    return 'Modifier le prix de $name';
  }

  @override
  String menuInStockSemantics(String name) {
    return 'En stock : $name';
  }

  @override
  String menuEditPriceTitle(String name) {
    return 'Modifier le prix de $name';
  }

  @override
  String get menuPriceLabel => 'Prix (VND)';

  @override
  String get menuPriceRangeError =>
      'Saisissez un nombre entier de 0 à 1 000 000';

  @override
  String get menuPriceInvalid =>
      'Prix invalide. Saisissez un nombre entier de 0 à 1 000 000';

  @override
  String get menuEditingDisabled =>
      'La modification du menu est désactivée sur le serveur';

  @override
  String get menuItemNotFound => 'Article introuvable. Rechargez la page.';

  @override
  String get menuSaveFailed => 'Enregistrement impossible. Réessayez.';

  @override
  String get customerMenuTitle => 'Menu';

  @override
  String customerCartPriceChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Les prix de $count articles du panier ont changé.',
      one: 'Le prix de $count article du panier a changé.',
    );
    return '$_temp0';
  }

  @override
  String customerCartRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count articles ne sont plus au menu et ont été retirés du panier.',
      one: '$count article n’est plus au menu et a été retiré du panier.',
    );
    return '$_temp0';
  }

  @override
  String customerOrderStatusSnack(String shortId, String status) {
    return 'Commande #$shortId : $status';
  }

  @override
  String customerOrderExpiredSnack(String shortId) {
    return 'Commande #$shortId : le délai de paiement est dépassé';
  }

  @override
  String customerOrderNowTransferSnack(String id) {
    return 'Commande #$id : le restaurant est passé au virement bancaire, veuillez payer';
  }

  @override
  String customerOrderNowCashSnack(String id) {
    return 'Commande #$id : le restaurant est passé au paiement en espèces';
  }

  @override
  String get customerMenuLoadFailed => 'Impossible de charger le menu';

  @override
  String get customerCartTooltip => 'Panier';

  @override
  String get customerCategoryFood => 'Plats';

  @override
  String get customerCategoryDrink => 'Boissons';

  @override
  String get customerCategorySnack => 'Petits plats';

  @override
  String get customerCategoryNibble => 'Grignotages';

  @override
  String get customerCategoryEmpty =>
      'Aucun article dans cette catégorie pour le moment';

  @override
  String get customerYourOrders => 'Vos commandes';

  @override
  String get customerOrderExpired => 'Délai de paiement dépassé';

  @override
  String customerAddItem(String name) {
    return 'Ajouter $name';
  }

  @override
  String customerAdded(String names) {
    return '$names ajouté';
  }

  @override
  String get customerSoldOut => 'Épuisé';

  @override
  String get customerCartTitle => 'Votre panier';

  @override
  String get customerCartEmpty => 'Votre panier est vide.';

  @override
  String customerPricePerItem(String price) {
    return '$price / article';
  }

  @override
  String get customerNameLabel => 'Votre nom';

  @override
  String get customerNameRequired => 'Veuillez saisir votre nom';

  @override
  String customerCartTotal(String total) {
    return 'Total : $total';
  }

  @override
  String get customerOrderFailed =>
      'Impossible de passer la commande. Veuillez réessayer.';

  @override
  String get customerTransferOff => 'Le virement bancaire n’est pas activé';

  @override
  String customerCashOrderPlaced(String name) {
    return 'Merci, $name ! Le restaurant a reçu votre commande et confirmera votre paiement.';
  }

  @override
  String get customerToppingsTitle => 'Suppléments';

  @override
  String get customerBack => 'Retour';

  @override
  String customerEditItem(String name) {
    return 'Modifier $name';
  }

  @override
  String get customerAddButton => 'Ajouter';

  @override
  String get customerPayNotFound => 'Commande introuvable.';

  @override
  String get customerPayChecking => 'Vérification du paiement…';

  @override
  String get customerPayCancelled => 'Votre commande a été annulée.';

  @override
  String get customerPayReceived => 'Paiement reçu. Merci !';

  @override
  String get customerPayCashOrder => 'Votre commande sera payée en espèces.';

  @override
  String get customerPayRecheck => 'Vérifier à nouveau';

  @override
  String get customerBackToMenu => 'Retour au menu';

  @override
  String get customerSwitchToCash => 'Passer en espèces';

  @override
  String get customerPayInstruction =>
      'Veuillez effectuer le virement dans les 5 minutes pour conserver votre commande.';

  @override
  String customerCountdown(String time) {
    return 'Il reste $time';
  }

  @override
  String get customerBank => 'Banque';

  @override
  String get customerAccountNumber => 'Numéro de compte';

  @override
  String get customerAccountName => 'Titulaire du compte';

  @override
  String get customerAmount => 'Montant';

  @override
  String get customerTransferContent => 'Motif du virement';

  @override
  String get customerQrLoadFailed => 'Impossible de charger le code QR.';

  @override
  String get customerCashHint =>
      'Passez en espèces si vous ne souhaitez pas payer tout de suite';

  @override
  String get customerPayChanged =>
      'Votre commande vient de changer, nouvelle vérification';

  @override
  String get customerPayActionFailed =>
      'Impossible d’effectuer l’action. Veuillez réessayer.';

  @override
  String get customerPayTooLate =>
      'Plus de 15 minutes se sont écoulées. Veuillez commander à nouveau ou prévenir le restaurant.';

  @override
  String get customerPayExpired =>
      'Le délai de paiement de votre commande est dépassé. Souhaitez-vous payer en espèces ?';

  @override
  String get customerPayTransferUnavailable =>
      'Le virement bancaire est temporairement indisponible';

  @override
  String get customerNewQr => 'Créer un nouveau code QR';

  @override
  String get customerQrSemantics => 'Code QR de virement bancaire';

  @override
  String get menuAddTooltip => 'Ajouter un plat';

  @override
  String get menuAddTitle => 'Ajouter un nouveau plat';

  @override
  String get menuAddAction => 'Ajouter';

  @override
  String get menuAddNameLabel => 'Nom';

  @override
  String get menuAddDescriptionLabel => 'Description (facultatif)';

  @override
  String get menuAddCategoryLabel => 'Catégorie';

  @override
  String get menuAddCategoryRequired => 'Choisissez une catégorie';

  @override
  String get menuAddAllowToppingsLabel => 'Autoriser les suppléments';

  @override
  String get menuAddImageLabel => 'Nom du fichier image (facultatif)';

  @override
  String get menuAddImageHelp =>
      'Le fichier doit déjà se trouver dans le dossier des images du serveur.';

  @override
  String get menuAddNameError => 'Saisissez un nom, 100 caractères au maximum';

  @override
  String get menuAddDescriptionError =>
      'La description peut contenir 500 caractères au maximum';

  @override
  String get menuAddImageError =>
      'Nom de fichier non valide. Utilisez des minuscules, des chiffres et -, avec la fin .jpg, .jpeg, .png ou .webp';

  @override
  String get menuAddDuplicate =>
      'Un plat portant ce nom existe déjà dans cette catégorie';

  @override
  String get menuFull =>
      'Le menu est plein, impossible d’ajouter d’autres plats';

  @override
  String menuAddedSnack(String name) {
    return 'Ajouté : $name';
  }

  @override
  String get staffLoginButton => 'Se connecter';

  @override
  String get staffLoginBusy => 'Connexion en cours…';

  @override
  String get staffDeviceLabelLabel => 'Nom de l\'appareil (facultatif)';

  @override
  String get staffDeviceLabelHint => 'Par exemple : Tablette de cuisine';

  @override
  String get staffLoginDisabled =>
      'La connexion du personnel n\'est pas activée sur le serveur';

  @override
  String get staffLoginFailed => 'Connexion impossible. Veuillez réessayer.';

  @override
  String get staffLogout => 'Se déconnecter';

  @override
  String get staffSessionEnded =>
      'Votre session a expiré. Veuillez vous reconnecter.';

  @override
  String get exportPasswordNote =>
      'Saisissez à nouveau le mot de passe pour exporter le fichier';

  @override
  String get paymentBankTransferStatic => 'Virement bancaire';

  @override
  String get statusPaid => 'Payé';

  @override
  String paymentStaticMessage(String amount) {
    return 'Veuillez virer $amount sur le compte ci-dessous ou scanner le code affiché dans la boutique, puis prévenir le patron. Merci beaucoup !';
  }

  @override
  String get paymentStaticDownload => 'Télécharger le code QR';

  @override
  String get paymentStaticDownloadFailed =>
      'Impossible de télécharger le code QR';

  @override
  String get paymentStaticAwaitingStaff =>
      'Après le virement, prévenez le patron pour que le paiement soit confirmé.';

  @override
  String get paymentStaticQrSemantics => 'Code QR de virement de la boutique';

  @override
  String paymentStaticReference(String items) {
    return 'Libellé du virement : $items';
  }

  @override
  String get paymentStaticReferenceCopy => 'Copier le libellé';

  @override
  String get paymentStaticReferenceCopied => 'Copié';

  @override
  String get paymentStaticCopyFailed =>
      'Impossible de copier. Veuillez saisir le contenu ci-dessus dans votre virement.';

  @override
  String get customerOrderMenuChanged =>
      'Le menu vient de changer (un plat est épuisé ou un prix a changé). Veuillez vérifier votre panier et commander à nouveau.';

  @override
  String get customerOrderTooMany =>
      'Vous commandez un peu trop vite. Veuillez réessayer dans quelques minutes.';

  @override
  String get customerTransferBusy =>
      'Il y a actuellement beaucoup de commandes par virement non payées. Veuillez choisir espèces ou réessayer plus tard.';

  @override
  String get customerOrderNotFoundHere =>
      'Cette commande est introuvable sur cet appareil. Veuillez demander au restaurant.';

  @override
  String get customerOrderMenuChangedDetail =>
      'Le menu vient de changer. Veuillez vérifier votre panier et commander à nouveau :';

  @override
  String customerChangeSoldOut(String name) {
    return '$name est épuisé';
  }

  @override
  String customerChangePrice(String name, String from, String to) {
    return 'le prix de $name a changé de $from → $to';
  }

  @override
  String customerChangeToppingGone(String name) {
    return '$name n’est plus disponible';
  }

  @override
  String get customerPayMethodTitle => 'Mode de paiement';

  @override
  String get customerPayTransferVietQr => 'Virement bancaire (VietQR)';

  @override
  String get customerChooseMethodFirst =>
      'Veuillez choisir un mode de paiement';

  @override
  String get customerCheckoutButton => 'Payer';

  @override
  String get customerConfirmTitle => 'Confirmer la commande';

  @override
  String get customerConfirmPay => 'Payer';

  @override
  String get customerConfirmBack => 'Retour pour modifier la commande';

  @override
  String customerConfirmName(String name) {
    return 'Nom : $name';
  }

  @override
  String customerConfirmLine(int quantity, String name) {
    return '$quantity × $name';
  }

  @override
  String get customerConfirmChangedTitle =>
      'Les prix ou articles de votre commande ont changé depuis votre choix :';

  @override
  String customerConfirmChangedTotal(String total) {
    return 'Nouveau total : $total. Veuillez vérifier puis confirmer à nouveau.';
  }

  @override
  String customerOrderTotalDiffers(String total, String confirmed) {
    return 'Le menu vient de changer, le total final est donc $total et non les $confirmed que vous avez confirmés.';
  }

  @override
  String get paymentStaticQrTapToEnlarge =>
      'Touchez le code QR pour l’agrandir';

  @override
  String get paymentStaticQrZoomHint =>
      'Utilisez deux doigts pour zoomer ou dézoomer';

  @override
  String get commonClose => 'Fermer';

  @override
  String get paymentStaticSaveShareHint =>
      'Dans le menu de partage du téléphone, choisissez d’enregistrer l’image pour mettre le code QR dans vos photos.';

  @override
  String get paymentStaticSavedToDownloads =>
      'Le code QR a été enregistré dans les téléchargements du navigateur. Vous pouvez l’ouvrir là et l’enregistrer dans vos photos.';

  @override
  String get orderPaymentReceived => 'Paiement reçu';

  @override
  String get orderCancelThisOrder => 'Annuler cette commande';

  @override
  String get orderCancelQuestion =>
      'Voulez-vous vraiment annuler cette commande ? Veuillez vérifier de nouveau avec le client.';

  @override
  String get commonYes => 'Oui';

  @override
  String get commonNo => 'Non';

  @override
  String orderPaymentReceivedQuestion(
    String items,
    String total,
    String customer,
  ) {
    return 'Avez-vous reçu le paiement de la commande de $items d’un montant de $total du client $customer ? Choisissez le nouveau statut de la commande.';
  }

  @override
  String orderMoveToStatus(String status) {
    return 'Passer à : $status';
  }

  @override
  String get orderCustomerNameMissing => 'nom non indiqué';

  @override
  String orderStatusChangeQuestion(String from, String to) {
    return 'Voulez-vous vraiment changer le statut de la commande de « $from » à « $to » ?';
  }

  @override
  String get orderSwitchPaymentMethod => 'Changer le mode de paiement';

  @override
  String orderSwitchMethodQuestion(String current, String other) {
    return 'Voulez-vous changer le mode de paiement de « $current » à « $other » ?';
  }

  @override
  String get orderSwitchStaticNotSetUp =>
      'Le code QR de virement n’est pas configuré sur le serveur';

  @override
  String get customerUnpaidBlocksOrder =>
      'Vous avez une commande en attente de paiement. Vous pourrez en passer une nouvelle dès que le restaurant aura confirmé la réception de l\'argent. Si vous avez déjà payé ou souhaitez annuler cette commande, prévenez le restaurant.';

  @override
  String get customerUnpaidOpenPayment => 'Ouvrir la page de paiement';

  @override
  String customerIncreaseAmount(String name) {
    return 'Augmenter la quantité : $name';
  }

  @override
  String customerDecreaseAmount(String name) {
    return 'Diminuer la quantité : $name';
  }

  @override
  String customerToppingLimit(int max) {
    return '$max suppléments maximum par plat';
  }

  @override
  String get toppingAmountEach => 'par plat';

  @override
  String get customerChangeDish => 'Modifier le plat';
}
