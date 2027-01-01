// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';
import '../state/cart.dart';
import '../state/menu_changes.dart';
import '../state/menu_state.dart';
import '../widgets/translated_name.dart';
import 'payment_method_picker.dart';

/// The order confirmation screen, pushed on top of the cart.
///
/// It only shows the order and asks: "Thanh toán" closes it with `true`, and
/// "Quay lại để chỉnh sửa đơn", the app-bar back arrow and the system back
/// close it without `true`. The cart page, still alive underneath, sends the
/// order.
///
/// Before it closes with `true`, the page compares the cart with the current
/// menu (owner decision PAYUI14). If a price changed or an item or topping is
/// gone, it shows what changed and the new total, updates the cart to the
/// menu, and waits for the customer to confirm again; nothing leaves this
/// page until they do.
class CheckoutConfirmPage extends StatefulWidget {
  const CheckoutConfirmPage({
    super.key,
    required this.customerName,
    required this.method,
    this.menuState,
  });

  final String customerName;
  final PaymentMethod method;

  /// The menu to compare with. Tests pass their own; the app uses
  /// [MenuState.instance].
  final MenuState? menuState;

  @override
  State<CheckoutConfirmPage> createState() => _CheckoutConfirmPageState();
}

class _CheckoutConfirmPageState extends State<CheckoutConfirmPage> {
  /// True once "Thanh toán" has popped this page: later taps do nothing, so
  /// the page can never be popped twice (which would also pop the cart).
  var _leaving = false;

  /// True while the menu is being compared (a second tap waits).
  var _checking = false;

  /// What differed at the last tap, shown above the buttons; empty: nothing.
  List<MenuChange> _changes = const [];

  Future<void> _pay() async {
    if (_leaving || _checking) return;
    final cart = Cart.instance;
    final menu = widget.menuState ?? MenuState.instance;
    // The cart as the customer saw it, before the load lets the menu page
    // swap its lines for the fresh ones.
    final seen = cart.lines.keys.toList();
    setState(() => _checking = true);
    // A load that is already running is waited for, not skipped.
    await menu.load();
    if (!mounted) return;
    // If the menu can't be read, the customer is not blocked: the server
    // prices from its own menu either way, and the cart then explains a 409.
    final changes = menu.error == null && menu.hasLoaded
        ? menuChangesFor(seen, menu.items, menu.toppings)
        : const <MenuChange>[];
    if (changes.isEmpty) {
      setState(() {
        _checking = false;
        _leaving = true;
      });
      Navigator.of(context).pop(true);
      return;
    }
    // Bring the cart to the current menu (idempotent when the menu page
    // already did), so what is shown now is what the server will charge. A
    // sold-out dish is treated like a gone one: the server refuses it, so it
    // must not count in the new total.
    // The menu page's own "prices changed" note would say the same thing
    // twice; this page's list replaces it.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    cart.refreshItems([
      for (final item in menu.items)
        if (item.available) item,
    ], menu.toppings);
    setState(() {
      _checking = false;
      _changes = changes;
    });
  }

  void _back() {
    if (_leaving) return;
    _leaving = true;
    Navigator.of(context).pop(false);
  }

  Widget _changesBlock(BuildContext context, AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: scheme.onErrorContainer);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.customerConfirmChangedTitle, style: style),
                for (final change in _changes)
                  Text('• ${change.text(l10n)}', style: style),
                const SizedBox(height: 4),
                Text(
                  l10n.customerConfirmChangedTotal(
                    formatVnd(Cart.instance.total),
                  ),
                  style: style,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cart = Cart.instance;
    return PopScope(
      canPop: !_leaving,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.customerConfirmTitle)),
        body: ListenableBuilder(
          listenable: cart,
          builder: (context, _) {
            final backButton = OutlinedButton(
              onPressed: _back,
              child: Text(
                l10n.customerConfirmBack,
                textAlign: TextAlign.center,
              ),
            );
            if (cart.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_changes.isNotEmpty) _changesBlock(context, l10n),
                  Text(l10n.customerCartEmpty),
                  const SizedBox(height: 16),
                  backButton,
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(l10n.customerConfirmName(widget.customerName)),
                const SizedBox(height: 12),
                for (final MapEntry(key: line, value: qty)
                    in cart.lines.entries)
                  Card(
                    child: ListTile(
                      title: Text(
                        l10n.customerConfirmLine(qty, line.item.name),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (line.toppings.isNotEmpty)
                            Text(
                              countedNames(
                                line.toppings.map((t) => t.name),
                                each: qty > 1 ? l10n.toppingAmountEach : null,
                              ).map((name) => '+ $name').join('   '),
                            ),
                          TranslatedName.ofLine(line, qty, l10n),
                          Text(
                            l10n.customerPricePerItem(
                              formatVnd(line.unitPrice),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  l10n.customerCartTotal(formatVnd(cart.total)),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.customerPayMethodTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(paymentMethodIcon(widget.method)),
                    Text(paymentMethodLabel(l10n, widget.method)),
                  ],
                ),
                const SizedBox(height: 16),
                if (_changes.isNotEmpty) _changesBlock(context, l10n),
                FilledButton(
                  onPressed: _checking ? null : _pay,
                  child: _checking
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          l10n.customerConfirmPay,
                          textAlign: TextAlign.center,
                        ),
                ),
                const SizedBox(height: 8),
                backButton,
              ],
            );
          },
        ),
      ),
    );
  }
}
