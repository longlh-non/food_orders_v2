import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/api/order_api_client.dart';
import '../../shared/l10n.dart';
import '../../shared/models/menu_item.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';
import '../api/payment_client.dart';
import '../state/cart.dart';
import '../state/menu_changes.dart';
import '../state/menu_state.dart';
import '../state/my_orders.dart';
import '../widgets/unpaid_order_notice.dart';
import 'add_food_dialog.dart';
import 'checkout_confirm_page.dart';
import 'payment_method_picker.dart';
import 'payment_page_for.dart';

/// Whether the cart offers the old QR-with-amount transfer (`bank_transfer`).
/// Suspended (owner decision QS12, 2026-11-26): the cart offers cash and the
/// no-amount transfer (`bank_transfer_static`) only. The old flow is kept,
/// not deleted: to bring it back, set this to true **and** lift the matching
/// suspension in the backend (`orders_api.dart`), which otherwise answers
/// 503 "Bank transfer is suspended". Both transfer tiles are then titled
/// "Chuyển khoản" in Vietnamese, so give the old one its own label first.
const offerAmountQrTransfer = false;

/// Review-and-checkout page for the customer's current [Cart].
///
/// Shows editable quantities for each line item (tapping a food changes its
/// toppings), takes the customer's name,
/// and submits via [MyOrders.placeOrder]. It waits for the server:
/// only when the order is accepted (and its key stored) is the cart emptied
/// and the page closed or replaced by the payment page. A failure keeps everything and says so.
///
/// While this browser has a transfer order staff haven't confirmed yet, no
/// new order can be sent ([MyOrders.unpaidTransferOrders]); the button is off
/// and a notice says why.
class CartPage extends StatefulWidget {
  const CartPage({
    super.key,
    this.paymentClient,
    this.menuState,
    @visibleForTesting this.offerAmountQr = offerAmountQrTransfer,
  });

  /// Asks the server which transfer options are set up. Tests pass a fake
  /// with a mock HTTP client; the app leaves it null and the page makes its
  /// own.
  final PaymentClient? paymentClient;

  /// The menu to reload after a 409. Tests pass their own; the app uses
  /// [MenuState.instance] (the menu page listens to it and refreshes the cart).
  final MenuState? menuState;

  /// Tests only: whether the suspended old transfer is offered (the app
  /// uses [offerAmountQrTransfer]).
  final bool offerAmountQr;

  @override
  State<CartPage> createState() => _CartPageState();
}

/// Why an order was refused, chosen from the HTTP status only.
enum _Failure { generic, menuChanged, tooMany, transferBusy }

/// State for [CartPage]: the name field, the chosen payment method, and the
/// sending / failed flags that drive the button and the error line.
class _CartPageState extends State<CartPage> {
  /// Holds the customer's name; released in [dispose].
  final _nameController = TextEditingController();

  /// True while an order is on its way to the server: the button is
  /// disabled and shows a spinner, which also stops a double tap.
  var _sending = false;

  /// True while the confirmation screen is open (a second tap on the button
  /// must not push another one).
  var _confirming = false;

  /// Why the last try failed (null: it didn't): shows the error under the
  /// total. Shown inline, not as a SnackBar, because a SnackBar would cover
  /// the button the customer needs to tap to try again.
  _Failure? _failure;

  /// After a 409, what differs between the cart and the reloaded menu, when
  /// the app can tell (see [menuChangesFor]); empty means the generic
  /// menu-changed text.
  List<MenuChange> _changes = const [];

  /// Bumped on every try, so a menu reload that finishes after a newer try
  /// doesn't write its answer under the newer failure.
  int _attempt = 0;

  /// What the customer picked; null until they tap a card (nothing is
  /// preselected, so the choice is always theirs).
  PaymentMethod? _method;

  /// True after an order tap with no usable method: shows the prompt under
  /// the picker until a method is tapped.
  var _chooseFirst = false;

  /// On the prompt line, so it can be scrolled into view.
  final _chooseKey = GlobalKey();

  /// Null while the "is transfer set up?" check runs; then true or false.
  /// A failed check counts as false. It never blocks cash.
  ///
  /// [_staticQrReady]: the no-amount transfer ("Chuyển khoản"), on when
  /// `GET /payment-info` names a static QR picture. [_transferEnabled]: the
  /// suspended old transfer, on when the `BANK_*` details are set up; only
  /// used when [CartPage.offerAmountQr] brings that choice back.
  bool? _staticQrReady;
  bool? _transferEnabled;

  PaymentClient? _ownClient;

  /// On the failure line, so it can be scrolled into view after a failure.
  final _failureKey = GlobalKey();

  /// On the unpaid-order notice, for the same reason.
  final _unpaidKey = GlobalKey();

  /// The cart lines and the customer's orders: either can change what the
  /// page shows (staff confirming an order switches the button back on).
  final _shown = Listenable.merge([Cart.instance, MyOrders.instance]);

  /// Starts the "is bank transfer set up?" check as soon as the page opens.
  @override
  void initState() {
    super.initState();
    _checkTransfer();
  }

  /// Asks the server (network call) which transfer options are set up, then
  /// redraws. Any failure counts as "not set up", which falls back to cash.
  Future<void> _checkTransfer() async {
    var staticReady = false;
    var enabled = false;
    try {
      final client = widget.paymentClient ?? (_ownClient = PaymentClient());
      final info = await client.fetchInfo();
      staticReady = info.staticQrImage?.isNotEmpty ?? false;
      enabled = info.transferEnabled;
    } catch (_) {
      // Any failure (no answer, wrong shape) just leaves transfer off.
    }
    if (!mounted) return;
    setState(() {
      _staticQrReady = staticReady;
      _transferEnabled = enabled;
      final chosen = _method;
      if (chosen != null && !_isOffered(chosen)) _method = null;
    });
  }

  /// Whether [method] can be picked right now.
  bool _isOffered(PaymentMethod method) => switch (method) {
    PaymentMethod.cash => true,
    PaymentMethod.bank_transfer_static => _staticQrReady == true,
    PaymentMethod.bank_transfer =>
      widget.offerAmountQr && _transferEnabled == true,
  };

  /// Releases the name controller and, if the page made its own
  /// [PaymentClient], closes it so no HTTP client is left open.
  @override
  void dispose() {
    _ownClient?.close();
    _nameController.dispose();
    super.dispose();
  }

  MenuState get _menu => widget.menuState ?? MenuState.instance;

  /// Whether tapping [line] has anything to change: a food that takes
  /// toppings, while the menu has some.
  bool _canEdit(CartLine line) =>
      line.item.category == MenuCategory.food &&
      addFoodAsks(line.item, _menu.toppings, const []);

  /// Opens the dialog with the line's toppings ticked; saving applies the new
  /// set to the whole line, cancelling changes nothing.
  Future<void> _editLine(CartLine line) async {
    final choice = await showAddFoodDialog(
      context,
      dish: line.item,
      toppings: _menu.toppings,
      drinks: const [],
      selected: line.toppings,
    );
    if (choice == null) return;
    Cart.instance.changeToppings(line, choice.toppings);
  }

  /// Shows the "choose a payment method" prompt and clears the choice.
  void _promptForMethod() {
    setState(() {
      _chooseFirst = true;
      _method = null;
    });
    _scrollTo(_chooseKey);
  }

  /// Brings the widget with [key] into view once it has been laid out.
  void _scrollTo(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (mounted && target != null) Scrollable.ensureVisible(target);
    });
  }

  /// The checkout button: checks the method and the name, then opens the
  /// confirmation screen. Nothing is sent until the customer confirms there;
  /// going back leaves the cart, the name and the method as they were.
  Future<void> _checkout() async {
    // A fast double tap must not push two confirmation screens.
    if (_confirming) return;
    final name = _nameController.text.trim();
    final chosen = _method;
    final method = chosen != null && _isOffered(chosen) ? chosen : null;
    // Both checks run on one tap, so a missing name and a missing method are
    // both shown.
    if (method == null) _promptForMethod();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.customerNameRequired),
        ),
      );
      return;
    }
    if (method == null || Cart.instance.isEmpty) return;
    _confirming = true;
    final bool? confirmed;
    try {
      confirmed = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CheckoutConfirmPage(
            customerName: name,
            method: method,
            menuState: widget.menuState,
          ),
        ),
      );
    } finally {
      _confirming = false;
    }
    if (confirmed != true || !mounted || _sending) return;
    await _placeOrder(name, method);
  }

  /// Builds the order and sends it to the server, then waits for the answer.
  /// On failure it keeps the cart and shows an error line. On success it
  /// tracks the id in [MyOrders] and empties the cart. A transfer order then
  /// replaces this page with its payment page ([paymentPageFor]); a cash order shows a thank-you SnackBar, which says
  /// the shop will confirm the payment, and closes the page. If the server's
  /// total differs from the one the customer confirmed, a SnackBar says so
  /// (owner decision PAYUI14).
  Future<void> _placeOrder(String name, PaymentMethod method) async {
    final cart = Cart.instance;
    // The method may have been switched off while the confirmation was open:
    // ask again rather than fall back to cash silently.
    if (!_isOffered(method)) {
      _promptForMethod();
      return;
    }
    if (cart.isEmpty) return;
    final confirmedTotal = cart.total;

    // A new order (and id) per tap: a failed one never reached the server or
    // was rejected, so a retry starts fresh.
    final transfer = method != PaymentMethod.cash;
    final order = Order(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      customerName: name,
      items: cart.toOrderItems(),
      // Cash too: it waits until staff confirm they have the money.
      status: OrderStatus.awaiting_payment,
      paymentMethod: method,
      placedAt: DateTime.now(),
    );
    final attempt = ++_attempt;
    setState(() {
      _sending = true;
      _failure = null;
      _changes = const [];
    });
    // This screen may be old, or another tab may have ordered: ask once more.
    // [order] is already built, so later cart changes don't alter it.
    await MyOrders.instance.checkForUnpaid();
    if (MyOrders.instance.unpaidTransferOrders.isNotEmpty) {
      if (!mounted) return;
      setState(() => _sending = false);
      _scrollTo(_unpaidKey);
      return;
    }
    try {
      await MyOrders.instance.placeOrder(order);
    } on OrderRequestException catch (e) {
      // Keep the cart and the name so the customer can just try again.
      // Never show the exception text or the server's body: the status code
      // alone decides the text.
      if (!mounted) return;
      // The cart as the customer saw it, before the reload below lets the
      // menu page swap its lines for the fresh ones.
      final seen = cart.lines.keys.toList();
      final _Failure failure;
      if (e.statusCode == 409) {
        failure = _Failure.menuChanged;
      } else if (e.statusCode == 429) {
        failure = _Failure.tooMany;
      } else if (e.statusCode == 503 && transfer) {
        failure = _Failure.transferBusy;
      } else {
        failure = _Failure.generic;
      }
      setState(() {
        _sending = false;
        _failure = failure;
        // A busy transfer: cash still works, so offer it.
        if (failure == _Failure.transferBusy) _method = PaymentMethod.cash;
      });
      if (failure == _Failure.menuChanged) {
        unawaited(_explainMenuChange(seen, attempt));
      }
      // At large text the new line can land just below the fold: bring it
      // into view once it has been laid out.
      _scrollTo(_failureKey);
      return;
    }

    // Accepted, and its key is stored (so a failed order never shows up in
    // the "Đơn của bạn" banner). This happens even if the customer left the
    // page meanwhile: the order exists either way. Emptied before the next
    // frame, so the unpaid-order notice never shows for the order just placed.
    cart.clear();
    if (!mounted) return;
    _nameController.clear();
    setState(() => _sending = false);
    // The server priced the order from its own menu; say so if that is not
    // the total the customer confirmed. The SnackBar lives in the app's
    // messenger, so it stays over the next screen.
    final placed = MyOrders.instance.orders.where((o) => o.id == order.id);
    final differs = placed.isNotEmpty && placed.first.total != confirmedTotal;
    void explainTotal({bool replaceCurrent = false}) {
      if (!differs) return;
      final messenger = ScaffoldMessenger.of(context);
      // Over the transfer page nothing else is worth keeping on screen; on
      // the cash path the thank-you comes first and this one queues behind.
      if (replaceCurrent) messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          showCloseIcon: true,
          duration: const Duration(seconds: 10),
          content: Text(
            AppLocalizations.of(context)!.customerOrderTotalDiffers(
              formatVnd(placed.first.total),
              formatVnd(confirmedTotal),
            ),
          ),
        ),
      );
    }

    if (transfer) {
      explainTotal(replaceCurrent: true);
      // Hand over to the payment page, replacing the cart (it is empty now).
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => paymentPageFor(order.id, method),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!
              .customerCashOrderPlaced(order.customerName),
        ),
      ),
    );
    explainTotal();
    Navigator.of(context).pop();
  }

  /// After a 409: reloads the menu once (the menu page's listener then
  /// refreshes the cart lines), compares the cart as it was ([seen]) with the
  /// fresh menu, and shows what changed. If the reload failed or nothing
  /// differs, the generic menu-changed text stays.
  Future<void> _explainMenuChange(List<CartLine> seen, int attempt) async {
    final menu = _menu;
    // A load that is already running is waited for (not skipped), so the
    // comparison below never reads a menu that is about to be replaced.
    await menu.load();
    if (!mounted || attempt != _attempt || menu.error != null) return;
    if (!menu.hasLoaded) return;
    final changes = menuChangesFor(seen, menu.items, menu.toppings);
    if (changes.isEmpty) return;
    setState(() => _changes = changes);
  }

  /// The failure text, with the list of changes after a 409.
  Widget _failureText(AppLocalizations l10n, TextStyle style) {
    final failure = _failure!;
    if (failure == _Failure.menuChanged && _changes.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.customerOrderMenuChangedDetail, style: style),
          for (final change in _changes)
            Text('• ${change.text(l10n)}', style: style),
        ],
      );
    }
    return Text(switch (failure) {
      _Failure.menuChanged => l10n.customerOrderMenuChanged,
      _Failure.tooMany => l10n.customerOrderTooMany,
      _Failure.transferBusy => l10n.customerTransferBusy,
      _Failure.generic => l10n.customerOrderFailed,
    }, style: style);
  }

  /// The failure text in its padded live region (keyed for scrolling).
  Widget _failureBlock(BuildContext context, AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    // A live region, so screen readers announce it like they would a
    // SnackBar.
    child: Semantics(
      key: _failureKey,
      liveRegion: true,
      child: _failureText(
        l10n,
        TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  /// The cart screen: one card per line with minus and plus buttons, then the
  /// name field, payment choice, total and order button. The list rebuilds
  /// when the cart or the customer's orders change (`ListenableBuilder`); an empty cart shows a note.
  @override
  Widget build(BuildContext context) {
    final cart = Cart.instance;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.customerCartTitle)),
      body: ListenableBuilder(
        listenable: _shown,
        builder: (context, _) {
          if (cart.isEmpty) {
            // After a 409 the menu reload can remove every line (the dish is
            // gone from the menu), which empties the cart. The list of what
            // changed must not vanish with it: show it above the plain
            // "cart is empty" note, so the customer sees why.
            if (_failure == _Failure.menuChanged) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _failureBlock(context, l10n),
                  Text(l10n.customerCartEmpty),
                ],
              );
            }
            return Center(child: Text(l10n.customerCartEmpty));
          }
          final unpaid = MyOrders.instance.unpaidTransferOrders;
          // One scrollable list for everything (lines, name, total, button,
          // failure text), so nothing can overflow at large text sizes. The
          // button is not pinned: with many lines the customer scrolls to it.
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final MapEntry(key: line, value: qty) in cart.lines.entries)
                Card(
                  child: ListTile(
                    onTap: _canEdit(line) ? () => _editLine(line) : null,
                    title: _canEdit(line)
                        ? Text.rich(
                            TextSpan(
                              text: '${line.item.name} ',
                              children: [
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Icon(
                                    Icons.edit,
                                    size: 18,
                                    semanticLabel: l10n.customerEditItem(
                                      line.item.name,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Text(line.item.name),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (line.toppings.isNotEmpty)
                          Text(
                            line.toppings.map((t) => '+ ${t.name}').join('   '),
                          ),
                        Text(
                          l10n.customerPricePerItem(formatVnd(line.unitPrice)),
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove),
                          onPressed: () => cart.remove(line),
                        ),
                        Text('$qty'),
                        IconButton(
                          icon: const Icon(Icons.add),
                          onPressed: () =>
                              cart.add(line.item, toppings: line.toppings),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: l10n.customerNameLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              _paymentChoice(l10n),
              const SizedBox(height: 12),
              // Total above a full-width button (not side by side): at large
              // text "Thanh toán" alone is wider than a phone.
              Text(
                l10n.customerCartTotal(formatVnd(cart.total)),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (_failure != null) _failureBlock(context, l10n),
              if (unpaid.isNotEmpty)
                UnpaidOrderNotice(key: _unpaidKey, orders: unpaid),
              FilledButton(
                onPressed: _sending || unpaid.isNotEmpty ? null : _checkout,
                child: _sending
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.customerCheckoutButton),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The heading, the picker (cash and the no-amount transfer; the
  /// suspended old transfer only when [CartPage.offerAmountQr] is on) and,
  /// after an order tap with no method, the prompt. A transfer card is
  /// disabled, with the reason, until the server says it is set up.
  Widget _paymentChoice(AppLocalizations l10n) {
    final methods = [
      PaymentMethod.cash,
      PaymentMethod.bank_transfer_static,
      if (widget.offerAmountQr) PaymentMethod.bank_transfer,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.customerPayMethodTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        PaymentMethodPicker(
          methods: methods,
          selected: _method,
          enabled: {
            for (final m in methods)
              if (_isOffered(m)) m,
          },
          showOffReason: {
            if (_staticQrReady == false) PaymentMethod.bank_transfer_static,
            if (_transferEnabled == false) PaymentMethod.bank_transfer,
          },
          onSelected: (value) {
            if (_sending) return;
            setState(() {
              _method = value;
              _chooseFirst = false;
            });
          },
        ),
        if (_chooseFirst)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            // A live region, so screen readers announce it.
            child: Semantics(
              key: _chooseKey,
              liveRegion: true,
              child: Text(
                l10n.customerChooseMethodFirst,
                // A theme role, so the prompt follows the app's text size.
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
      ],
    );
  }
}
