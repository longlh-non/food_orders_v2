// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../../shared/money.dart';
import '../pages/cart_page.dart';
import '../state/cart.dart';
import '../state/menu_state.dart';
import 'cart_lines.dart';

/// Whether the page holding [context] is on top. False right after it opened
/// or closed something, so a double activation (keys, a screen reader; Flutter
/// already ignores a second touch) acts only once.
bool isOnTop(BuildContext context) =>
    ModalRoute.of(context)?.isCurrent ?? false;

/// The bar at the bottom of the menu: what is in the cart (at most two lines,
/// then "...") and the total. Tapping it slides up [_OrderPanel]. The menu
/// shows it only while the cart isn't empty and rebuilds it on every change.
class OrderSummaryBar extends StatelessWidget {
  const OrderSummaryBar({super.key, required this.menu});

  final MenuState menu;

  /// For example "2× Xôi thịt (Thêm chả), 1× Trà đá".
  static String _dishes(AppLocalizations l10n) => [
    for (final MapEntry(key: line, value: quantity)
        in Cart.instance.lines.entries)
      [
        '$quantity× ${line.item.name}',
        if (line.toppings.isNotEmpty)
          '(${countedNames(line.toppings.map((t) => t.name), each: quantity > 1 ? l10n.toppingAmountEach : null).join(', ')})',
      ].join(' '),
  ].join(', ');

  /// Slides up the panel. When the customer taps "Thanh toán" there, it
  /// closes and the cart page opens, so back from the cart shows the menu.
  Future<void> _open(BuildContext context) async {
    if (!isOnTop(context)) return;
    final navigator = Navigator.of(context);
    final pay = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      // The page's cream, so the white cards look as on the cart page.
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _OrderPanel(menu: menu),
    );
    if (pay != true || !navigator.mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => const CartPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    // One button for screen readers. A shortened text is still read in full.
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: Colors.white,
          elevation: 8,
          child: InkWell(
            onTap: () => _open(context),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _dishes(l10n),
                            style: text.bodyMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          // Shrinks at large text instead of being cut off.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.customerCartTotal(
                                formatVnd(Cart.instance.total),
                              ),
                              style: text.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.keyboard_arrow_up),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The current order, slid up over the menu: the same dish cards as the cart
/// page, the total and "Thanh toán", which hands over to the cart page (name,
/// payment method, confirmation). Nothing is sent from here.
class _OrderPanel extends StatelessWidget {
  const _OrderPanel({required this.menu});

  final MenuState menu;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    // Normally only the dishes scroll. When the screen is low for the text
    // size, the title, total and button would leave them no room, so then
    // everything scrolls together (480: room for those and about two dishes).
    final dishesScroll =
        height / MediaQuery.textScalerOf(context).scale(1) >= 480;
    return ConstrainedBox(
      // About 90% of the screen together with the 48 px drag handle.
      constraints: BoxConstraints(maxHeight: height * 0.9 - 48),
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Cart.instance,
          builder: (context, _) {
            final cart = Cart.instance;
            // Emptied here or by a menu reload: say so and stay open. Closing
            // by itself could close a topping dialog on top of it instead.
            final dishes = cart.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      l10n.customerCartEmpty,
                      textAlign: TextAlign.center,
                    ),
                  )
                : CartLines(menu: menu);
            final panel = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Semantics(
                    header: true,
                    child: Text(l10n.customerCartTitle, style: text.titleLarge),
                  ),
                ),
                if (dishesScroll)
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: dishes,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: dishes,
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!cart.isEmpty) ...[
                        Text(
                          l10n.customerCartTotal(formatVnd(cart.total)),
                          style: text.titleLarge,
                        ),
                        const SizedBox(height: 12),
                      ],
                      FilledButton(
                        onPressed: cart.isEmpty
                            ? null
                            : () {
                                if (isOnTop(context)) {
                                  Navigator.of(context).pop(true);
                                }
                              },
                        child: Text(l10n.customerCheckoutButton),
                      ),
                    ],
                  ),
                ),
              ],
            );
            return dishesScroll ? panel : SingleChildScrollView(child: panel);
          },
        ),
      ),
    );
  }
}
