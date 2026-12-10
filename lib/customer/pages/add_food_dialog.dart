// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/l10n.dart';
import '../../shared/models/menu_item.dart';
import '../../shared/models/topping.dart';
import '../../shared/money.dart';

/// What the customer chose in [showAddFoodDialog]: the toppings for the dish
/// and the drinks to add as their own lines. Both in menu order, maybe empty.
class AddFoodChoice {
  const AddFoodChoice({this.toppings = const [], this.drinks = const []});

  /// The ticked toppings, in menu order; empty for none.
  final List<Topping> toppings;

  /// The ticked drinks, in menu order; each becomes its own cart line.
  final List<MenuItem> drinks;
}

/// Whether adding [dish] asks anything at all: true when it can take
/// [toppings] or there is at least one *available* drink to offer (a list of
/// only sold-out drinks offers nothing). When false, add it directly.
bool addFoodAsks(
  MenuItem dish,
  List<Topping> toppings,
  List<MenuItem> drinks,
) => _offersToppings(dish, toppings) || _offersDrinks(drinks);

/// Whether any of [drinks] can be picked, i.e. is not sold out.
bool _offersDrinks(List<MenuItem> drinks) => drinks.any((d) => d.available);

/// Whether [dish] can take toppings and there are any toppings to pick from.
bool _offersToppings(MenuItem dish, List<Topping> toppings) =>
    dish.allowToppings && toppings.isNotEmpty;

/// Asks "Thêm {dish name}" with a "Toppings" list and a "Drinks" list on one
/// screen. The customer may tick any number in each, or nothing at all.
///
/// With [selected] the dialog edits a cart line instead: those toppings start
/// ticked, the title reads "Sửa {dish name}" and the button "Lưu". Pass no
/// [drinks] then; drinks are their own cart lines.
///
/// Returns the choice, or null when the customer cancels or dismisses: then
/// nothing must be added. The caller changes the cart, once.
Future<AddFoodChoice?> showAddFoodDialog(
  BuildContext context, {
  required MenuItem dish,
  required List<Topping> toppings,
  required List<MenuItem> drinks,
  List<Topping>? selected,
}) {
  return showDialog<AddFoodChoice>(
    context: context,
    builder: (_) => _AddFoodDialog(
      dish: dish,
      toppings: _offersToppings(dish, toppings) ? toppings : const [],
      drinks: _offersDrinks(drinks) ? drinks : const [],
      selected: selected,
    ),
  );
}

/// The dialog shown by [showAddFoodDialog]. Stateful because it remembers what
/// has been ticked.
class _AddFoodDialog extends StatefulWidget {
  const _AddFoodDialog({
    required this.dish,
    required this.toppings,
    required this.drinks,
    this.selected,
  });

  final MenuItem dish;

  /// The toppings of the line being edited; null when adding.
  final List<Topping>? selected;

  /// Empty when this dish takes no toppings: the list is then hidden.
  final List<Topping> toppings;

  /// Sold-out drinks are shown but cannot be ticked. Empty (list hidden) when
  /// no drink is available.
  final List<MenuItem> drinks;

  @override
  State<_AddFoodDialog> createState() => _AddFoodDialogState();
}

/// State for [_AddFoodDialog]: the ticked topping and drink ids.
class _AddFoodDialogState extends State<_AddFoodDialog> {
  late final _toppingIds = <String>{
    for (final t in widget.selected ?? const <Topping>[]) t.id,
  };
  final _drinkIds = <String>{};

  List<Topping> get _chosenToppings => [
    for (final t in widget.toppings)
      if (_toppingIds.contains(t.id)) t,
  ];

  /// Closes the dialog and returns the [AddFoodChoice].
  void _confirm() {
    Navigator.of(context).pop(
      AddFoodChoice(
        toppings: _chosenToppings,
        drinks: [
          for (final d in widget.drinks)
            if (_drinkIds.contains(d.id)) d,
        ],
      ),
    );
  }

  /// An `AlertDialog` with both lists; redraws through `setState` on a tick.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // One unit of the dish with the ticked toppings; drinks are separate lines.
    final unit = _chosenToppings.fold(
      widget.dish.price,
      (sum, t) => sum + t.price,
    );
    return AlertDialog(
      title: Text(
        widget.selected == null
            ? l10n.customerAddItem(widget.dish.name)
            : l10n.customerEditItem(widget.dish.name),
      ),
      // Scrolls when tall (big text, long lists); the buttons stay visible.
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.toppings.isNotEmpty) ...[
            _heading(l10n.customerToppingsTitle),
            for (final t in widget.toppings)
              _tickRow(
                ids: _toppingIds,
                id: t.id,
                name: t.name,
                detail: '+${formatVnd(t.price)}',
              ),
            Text(l10n.customerDishPrice(widget.dish.name, formatVnd(unit))),
          ],
          if (widget.drinks.isNotEmpty) ...[
            if (widget.toppings.isNotEmpty) const Divider(height: 24),
            _heading(l10n.customerCategoryDrink),
            for (final d in widget.drinks)
              _tickRow(
                ids: _drinkIds,
                id: d.id,
                name: d.name,
                detail: d.available ? formatVnd(d.price) : l10n.customerSoldOut,
                enabled: d.available,
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _confirm,
          child: Text(
            widget.selected == null ? l10n.customerAddButton : l10n.commonSave,
          ),
        ),
      ],
    );
  }

  Widget _heading(String text) =>
      Text(text, style: Theme.of(context).textTheme.titleMedium);

  /// A tick-box row that adds [id] to, or removes it from, [ids].
  Widget _tickRow({
    required Set<String> ids,
    required String id,
    required String name,
    required String detail,
    bool enabled = true,
  }) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(name),
    subtitle: Text(detail),
    value: ids.contains(id),
    onChanged: enabled
        ? (v) => setState(() => v == true ? ids.add(id) : ids.remove(id))
        : null,
  );
}
