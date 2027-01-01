// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/l10n.dart';
import '../../shared/models/menu_item.dart';
import '../../shared/models/topping.dart';
import '../../shared/money.dart';
import '../widgets/translated_name.dart';

/// The most toppings one dish can carry, repeats counted: the server refuses
/// more (`backend/lib/orders_api.dart`).
const maxToppingsPerDish = 10;

/// The most of one drink the dialog adds at a time; the cart takes more.
const maxDrinksPerAdd = 10;

/// What the customer chose in [showAddFoodDialog]: the toppings for the dish
/// and the drinks to add as their own lines. Both in menu order, maybe empty;
/// two of something means it is listed twice.
class AddFoodChoice {
  const AddFoodChoice({this.toppings = const [], this.drinks = const []});

  /// The toppings, in menu order, repeated by amount; empty for none.
  final List<Topping> toppings;

  /// The drinks, in menu order, repeated by amount; each drink becomes its own
  /// cart line.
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
/// screen, each row with minus and plus. Leaving everything at 0 is fine.
///
/// With [selected] the dialog edits a cart line instead: it starts at those
/// amounts, the title reads "Sửa {dish name}" and the button "Lưu". Pass no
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

/// The dialog shown by [showAddFoodDialog]. Stateful because it remembers the
/// amounts.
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

  /// Sold-out drinks are shown but cannot be chosen. Empty (list hidden) when
  /// no drink is available.
  final List<MenuItem> drinks;

  @override
  State<_AddFoodDialog> createState() => _AddFoodDialogState();
}

/// State for [_AddFoodDialog]: how many of each topping and drink, by id.
class _AddFoodDialogState extends State<_AddFoodDialog> {
  late final _toppings = <String, int>{
    for (final t in widget.toppings)
      t.id: (widget.selected ?? const <Topping>[])
          .where((s) => s.id == t.id)
          .length,
  };
  late final _drinks = <String, int>{for (final d in widget.drinks) d.id: 0};

  /// The row changed last: only its amount is announced to screen readers.
  String? _changed;

  bool get _toppingsFull =>
      _toppings.values.fold(0, (sum, n) => sum + n) >= maxToppingsPerDish;

  /// Closes the dialog with [choice], or with nothing (cancel). A second
  /// activation (keys, a screen reader) while it closes is ignored: it would
  /// close the page below too.
  void _close([AddFoodChoice? choice]) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    Navigator.of(context).pop(choice);
  }

  /// Closes the dialog and returns the [AddFoodChoice].
  void _confirm() {
    _close(
      AddFoodChoice(
        toppings: [
          for (final t in widget.toppings)
            for (var i = 0; i < _toppings[t.id]!; i++) t,
        ],
        drinks: [
          for (final d in widget.drinks)
            for (var i = 0; i < _drinks[d.id]!; i++) d,
        ],
      ),
    );
  }

  /// An `AlertDialog` with both lists; redraws through `setState` on a change.
  /// Each row has its own price; there is no total (owner, 2026-12-31).
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dish = widget.dish;
    return AlertDialog(
      // Narrower margins than the default 40 px: the rows need the width.
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.selected == null
                ? l10n.customerAddItem(dish.name)
                : l10n.customerEditItem(dish.name),
          ),
          TranslatedName(dish.nameFor(l10n.localeName), vietnamese: dish.name),
        ],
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
              _amountRow(
                amounts: _toppings,
                id: t.id,
                name: t.name,
                translated: t.nameFor(l10n.localeName),
                detail: '+${formatVnd(t.price)}',
                canAdd: () => !_toppingsFull,
              ),
            if (_toppingsFull)
              Semantics(
                liveRegion: true,
                child: Text(l10n.customerToppingLimit(maxToppingsPerDish)),
              ),
          ],
          if (widget.drinks.isNotEmpty) ...[
            if (widget.toppings.isNotEmpty) const Divider(height: 24),
            _heading(l10n.customerCategoryDrink),
            for (final d in widget.drinks)
              _amountRow(
                amounts: _drinks,
                id: d.id,
                name: d.name,
                translated: d.nameFor(l10n.localeName),
                detail: d.available ? formatVnd(d.price) : l10n.customerSoldOut,
                canAdd: () => d.available && _drinks[d.id]! < maxDrinksPerAdd,
              ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _close, child: Text(l10n.commonCancel)),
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

  /// Name and [detail], then minus, the amount and plus. With large text the
  /// buttons go below the name instead of squeezing it.
  Widget _amountRow({
    required Map<String, int> amounts,
    required String id,
    required String name,
    required String translated,
    required String detail,
    required bool Function() canAdd,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final amount = amounts[id]!;
    // Looks at the amounts again, not at what this build saw: two very fast
    // presses may both come before the next build.
    void change(int by) {
      final now = amounts[id]!;
      if (by > 0 ? !canAdd() : now == 0) return;
      setState(() {
        amounts[id] = now + by;
        _changed = id;
      });
    }

    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: text.bodyLarge),
        TranslatedName(translated, vietnamese: name),
        Text(detail, style: text.bodyMedium),
      ],
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepButton(
          Icons.remove,
          l10n.customerDecreaseAmount(name),
          amount > 0 ? () => change(-1) : null,
        ),
        Semantics(
          liveRegion: _changed == id,
          label: '$name: $amount',
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28),
            child: Text(
              '$amount',
              textAlign: TextAlign.center,
              style: text.titleMedium,
            ),
          ),
        ),
        _stepButton(
          Icons.add,
          l10n.customerIncreaseAmount(name),
          canAdd() ? () => change(1) : null,
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: MediaQuery.textScalerOf(context).scale(1) > 1.3
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                label,
                Align(alignment: Alignment.centerRight, child: buttons),
              ],
            )
          : Row(
              children: [
                Expanded(child: label),
                const SizedBox(width: 8),
                buttons,
              ],
            ),
    );
  }

  /// A minus or plus with a 48 px tap area, also on desktop.
  Widget _stepButton(IconData icon, String tooltip, VoidCallback? onPressed) =>
      IconButton(
        icon: Icon(icon),
        tooltip: tooltip,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        onPressed: onPressed,
      );
}
