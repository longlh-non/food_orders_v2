// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../../shared/models/menu_item.dart';
import '../../shared/money.dart';
import '../pages/add_food_dialog.dart';
import '../state/cart.dart';
import '../state/menu_state.dart';
import 'translated_name.dart';

/// The dishes in the [Cart], one card per line with minus and plus buttons;
/// a food that takes toppings says "Chỉnh sửa món ăn", and tapping it changes
/// them. Shared by the cart page
/// and the slide-up order panel on the menu.
///
/// It doesn't listen to the cart itself: both places already rebuild on every
/// cart change (they also show the total), and this with them.
class CartLines extends StatelessWidget {
  const CartLines({super.key, required this.menu});

  /// For the toppings the customer can choose from.
  final MenuState menu;

  /// Whether tapping [line] has anything to change: a food that takes
  /// toppings, while the menu has some.
  bool _canEdit(CartLine line) =>
      line.item.category == MenuCategory.food &&
      addFoodAsks(line.item, menu.toppings, const []);

  /// Opens the dialog with the line's topping amounts; saving applies the new
  /// ones to every dish of the line, cancelling changes nothing.
  Future<void> _editLine(BuildContext context, CartLine line) async {
    final choice = await showAddFoodDialog(
      context,
      dish: line.item,
      toppings: menu.toppings,
      drinks: const [],
      selected: line.toppings,
    );
    if (choice == null) return;
    Cart.instance.changeToppings(line, choice.toppings);
  }

  @override
  Widget build(BuildContext context) {
    final cart = Cart.instance;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: line, value: qty) in cart.lines.entries)
          Card(
            child: ListTile(
              onTap: _canEdit(line) ? () => _editLine(context, line) : null,
              title: Text(line.item.name),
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
                  Text(l10n.customerPricePerItem(formatVnd(line.unitPrice))),
                  // Looks like a link; the whole card reacts to a tap.
                  if (_canEdit(line))
                    Text(
                      l10n.customerChangeDish,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        decoration: TextDecoration.underline,
                      ),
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
      ],
    );
  }
}
