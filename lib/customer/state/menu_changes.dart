import '../../shared/l10n.dart';
import '../../shared/models/menu_item.dart';
import '../../shared/models/topping.dart';
import '../../shared/money.dart';
import 'cart.dart';

/// What kind of difference [MenuChange] describes.
enum MenuChangeKind { soldOut, priceChanged, toppingGone }

/// One thing that differs between the cart and a freshly loaded menu: what
/// the customer should be told after the server refused an order with 409.
///
/// [name] is the Vietnamese name from the cart, the main name in every
/// language. [from] and [to] are set for a price change only.
class MenuChange {
  const MenuChange(this.kind, this.name, {this.from, this.to});

  final MenuChangeKind kind;
  final String name;
  final double? from;
  final double? to;

  /// The line to show, in the app language. Prices go through `formatVnd`.
  String text(AppLocalizations l10n) => switch (kind) {
    MenuChangeKind.soldOut => l10n.customerChangeSoldOut(name),
    MenuChangeKind.toppingGone => l10n.customerChangeToppingGone(name),
    MenuChangeKind.priceChanged => l10n.customerChangePrice(
      name,
      formatVnd(from!),
      formatVnd(to!),
    ),
  };

  @override
  bool operator ==(Object other) =>
      other is MenuChange &&
      other.kind == kind &&
      other.name == name &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(kind, name, from, to);
}

/// Compares the cart [lines] (as the customer saw them) with the freshly
/// loaded [menu] and [toppings], and lists what the server would refuse or
/// reprice: an item sold out or gone, a topping gone or no longer allowed on
/// its item, a changed price. A change seen on several lines is listed once.
/// Empty when nothing differs (the app can't tell what the server minded).
///
/// Call it **before** `Cart.refreshItems` swaps the lines for the fresh
/// ones; `refreshItems` only counts what it changed, so it can't be reused
/// for names and prices.
List<MenuChange> menuChangesFor(
  Iterable<CartLine> lines,
  List<MenuItem> menu,
  List<Topping> toppings,
) {
  final freshItems = {for (final item in menu) item.id: item};
  final freshToppings = {for (final t in toppings) t.id: t};
  final changes = <MenuChange>[];
  void add(MenuChange change) {
    if (!changes.contains(change)) changes.add(change);
  }

  for (final line in lines) {
    final item = freshItems[line.item.id];
    if (item == null || !item.available) {
      add(MenuChange(MenuChangeKind.soldOut, line.item.name));
      continue;
    }
    if (item.price != line.item.price) {
      add(
        MenuChange(
          MenuChangeKind.priceChanged,
          line.item.name,
          from: line.item.price,
          to: item.price,
        ),
      );
    }
    for (final t in line.toppings) {
      final fresh = freshToppings[t.id];
      if (fresh == null || !item.allowToppings) {
        add(MenuChange(MenuChangeKind.toppingGone, t.name));
      } else if (fresh.price != t.price) {
        add(
          MenuChange(
            MenuChangeKind.priceChanged,
            t.name,
            from: t.price,
            to: fresh.price,
          ),
        );
      }
    }
  }
  return changes;
}
