import 'dart:math' as math;

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/api/order_api_client.dart';
import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../../shared/models/menu_item.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';
import '../../shared/widgets/language_picker.dart';
import '../../shared/localized_labels.dart';
import '../state/cart.dart';
import '../state/menu_state.dart';
import '../state/my_orders.dart';
import '../widgets/order_panel.dart';
import '../widgets/translated_name.dart';
import '../widgets/unpaid_order_notice.dart' show shortOrderId;
import 'add_food_dialog.dart';
import 'cart_page.dart';
import 'payment_page_for.dart';
import 'payment_qr_page.dart' show safeRenewableUntil;

/// Home screen for the customer app.
///
/// Three jobs:
///   1. Show the menu (loaded from the backend by [MenuState]) as a grid and
///      let the user add items to [Cart].
///   2. Show an "Đơn của bạn" banner at the top for any orders this session
///      has placed (via [MyOrders]) that have not ended: not `finished`
///      ("Đã phục vụ") and not `cancelled`, plus expired unpaid transfer
///      orders that can still be renewed. A transfer order waiting for
///      payment (or expired and renewable) can be tapped to open the payment
///      page; any other row, including a cash order waiting for staff to
///      confirm the money (`awaiting_payment`), opens nothing.
///   3. Fire a snackbar when the status of one of this session's orders
///      changes (for example "Đơn #1234: Đang chuẩn bị", shown live), or
///      when the shop changes the payment method of one that is unpaid.
///
/// Stateful because it keeps a diff of statuses across [MyOrders] notifications
/// so it can detect transitions rather than just showing the current state.
class MenuPage extends StatefulWidget {
  /// [state] is for tests; the app uses [MenuState.instance].
  const MenuPage({super.key, this.state});

  final MenuState? state;

  @override
  State<MenuPage> createState() => _MenuPageState();
}

/// State for [MenuPage]: the last-seen order statuses, the menu being shown
/// and the listeners that keep the page and the cart up to date.
class _MenuPageState extends State<MenuPage> {
  /// Last-seen status and payment method per tracked order id. Used to
  /// detect transitions.
  final _lastSeen = <String, (OrderStatus, PaymentMethod)>{};

  late final MenuState _menu = widget.state ?? MenuState.instance;

  /// The menu list we last synced the cart against.
  List<MenuItem>? _syncedMenu;

  /// Starts listening to the order cache, [MyOrders] and the menu, and
  /// records the current statuses so the first pass shows no snackbar.
  @override
  void initState() {
    super.initState();
    MyOrders.instance.addListener(_onOrdersChanged);
    _menu.addListener(_onMenuChanged);
    // Seed the status map without firing snackbars for the initial state.
    _syncStatuses(initial: true);
    _syncedMenu = _menu.items;
  }

  /// Removes the two listeners added in [initState], so the singletons
  /// don't call into a page that is gone.
  @override
  void dispose() {
    MyOrders.instance.removeListener(_onOrdersChanged);
    _menu.removeListener(_onMenuChanged);
    super.dispose();
  }

  /// After a (re)load, swap cart items for the fresh ones so the cart shows
  /// current prices, and tell the customer if something left the menu.
  void _onMenuChanged() {
    if (!mounted || !_menu.hasLoaded) return;
    if (identical(_menu.items, _syncedMenu)) return;
    _syncedMenu = _menu.items;
    final (:removed, :repriced) = Cart.instance.refreshItems(
      _menu.items,
      _menu.toppings,
    );
    // Each note is a whole sentence with its own full stop (plural-aware),
    // so the language decides the punctuation.
    final l10n = AppLocalizations.of(context)!;
    final notes = [
      if (repriced > 0) l10n.customerCartPriceChanged(repriced),
      if (removed > 0) l10n.customerCartRemoved(removed),
    ];
    if (notes.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(notes.join(' '))));
    }
  }

  /// Runs when [MyOrders] changes: checks for status changes (snackbar) and
  /// rebuilds so the banner is current.
  void _onOrdersChanged() {
    if (!mounted) return;
    _syncStatuses();
    setState(() {});
  }

  /// Walks the current orders, compares them with [_lastSeen], and fires a
  /// snackbar for each one [_changeText] has something to say about.
  /// `initial: true` suppresses the snackbar on the first pass so page loads
  /// don't spam notifications.
  void _syncStatuses({bool initial = false}) {
    for (final order in MyOrders.instance.orders) {
      final prev = _lastSeen[order.id];
      _lastSeen[order.id] = (order.status, order.paymentMethod);
      if (initial || prev == null) continue;
      // Looked up here, not earlier: initState (initial pass) can't read it.
      final text = _changeText(AppLocalizations.of(context)!, prev, order);
      if (text == null) continue;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  /// What to tell the customer about [order], last seen as [prev]: its new
  /// status, or, for an order still waiting for payment, that the shop
  /// changed how it is paid. Null when nothing changed, and for a switch to
  /// cash the customer made on this device.
  String? _changeText(
    AppLocalizations l10n,
    (OrderStatus, PaymentMethod) prev,
    Order order,
  ) {
    final (prevStatus, prevMethod) = prev;
    final id = shortOrderId(order.id);
    if (prevStatus != order.status) {
      return order.expiredUnpaid
          ? l10n.customerOrderExpiredSnack(id)
          : l10n.customerOrderStatusSnack(id, order.status.localized(l10n));
    }
    if (prevMethod == order.paymentMethod ||
        order.status != OrderStatus.awaiting_payment) {
      return null;
    }
    if (order.paymentMethod != PaymentMethod.cash) {
      return l10n.customerOrderNowTransferSnack(id);
    }
    return MyOrders.instance.switchedToCashHere(order.id)
        ? null
        : l10n.customerOrderNowCashSnack(id);
  }

  /// Orders placed in this session that haven't ended (`finished` or
  /// `cancelled`), plus those cancelled by the payment expiry that can still
  /// be renewed or switched to cash (15 minutes, by the phone's clock).
  List<Order> get _myActiveOrders {
    final now = DateTime.now();
    return MyOrders.instance.orders.where((o) {
      if (o.expiredUnpaid) {
        final until = safeRenewableUntil(o);
        return until != null && !now.isAfter(until);
      }
      return o.status != OrderStatus.finished &&
          o.status != OrderStatus.cancelled;
    }).toList();
  }

  /// The whole screen: app bar with the cart button, category tiles, the menu
  /// tabs and, while the cart isn't empty, the order summary at the bottom.
  /// The page rebuilds when orders change ([_onOrdersChanged]); the tabs also
  /// rebuild when the menu loads (`ListenableBuilder` on [_menu]).
  @override
  Widget build(BuildContext context) {
    final myActive = _myActiveOrders;
    // The controller lives in this page's state, so the chosen tab is kept
    // while the customer visits the cart and comes back.
    return DefaultTabController(
      length: _tabs.length,
      child: ListenableBuilder(
        listenable: Cart.instance,
        builder: (context, body) => Scaffold(
          appBar: AppBar(
            title: Text(AppLocalizations.of(context)!.customerMenuTitle),
            actions: const [
              LanguagePicker(),
              _CartButton(),
              // Room for a three-digit count, which grows to the right.
              SizedBox(width: 16),
            ],
          ),
          // Null, not an empty widget, while the cart is empty: the page then
          // keeps the space for the iPhone home bar itself.
          bottomNavigationBar: Cart.instance.isEmpty
              ? null
              : OrderSummaryBar(menu: _menu),
          body: body,
        ),
        // Built once, so a cart change doesn't rebuild the whole menu.
        child: Column(
          children: [
            const _CategoryBar(),
            Expanded(
              child: ListenableBuilder(
                listenable: _menu,
                builder: (context, _) =>
                    _menuStatus() ??
                    TabBarView(
                      children: [
                        for (final (category, _) in _tabs)
                          _TabContent(
                            // Keeps each tab's scroll position when switching
                            // tabs and coming back (owner, 2026-11-12).
                            key: PageStorageKey('menu-tab-${category.name}'),
                            items: [
                              for (final item in _menu.items)
                                if (item.category == category) item,
                            ],
                            myActive: myActive,
                            menu: _menu,
                          ),
                      ],
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The error or loading view, which replaces all tabs; null once the menu
  /// has loaded. An error wins over stale items so a failed Retry is visible.
  Widget? _menuStatus() {
    if (_menu.error != null) {
      return _MenuMessage(
        // Generic on purpose: never show the raw error to customers.
        text: AppLocalizations.of(context)!.customerMenuLoadFailed,
        action: FilledButton(
          onPressed: _menu.isLoading ? null : _menu.load,
          child: Text(AppLocalizations.of(context)!.commonRetry),
        ),
      );
    }
    if (!_menu.hasLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return null;
  }
}

/// The round red cart button at the right end of the app bar, with a live
/// count of items in the cart (hidden while it is empty). Opens the cart page.
class _CartButton extends StatelessWidget {
  const _CartButton();

  @override
  Widget build(BuildContext context) {
    final cart = Cart.instance;
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filled(
      tooltip: AppLocalizations.of(context)!.customerCartTooltip,
      // Colours set here, because an app bar may pass its own icon colour to
      // its buttons. The circle is 40 px, the tap area 48, also on desktop.
      style: IconButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        fixedSize: const Size.square(40),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      onPressed: () {
        if (!isOnTop(context)) return;
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const CartPage()));
      },
      // Limited like the app bar's title, so a big count stays on screen.
      icon: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.34,
        child: ListenableBuilder(
          listenable: cart,
          builder: (context, icon) => Badge(
            label: Text('${cart.itemCount}'),
            isLabelVisible: !cart.isEmpty,
            // White: the default red would hardly show on the red button.
            backgroundColor: scheme.onPrimary,
            textColor: scheme.primary,
            child: icon,
          ),
          child: const Icon(Icons.shopping_cart),
        ),
      ),
    );
  }
}

/// The tabs, in the owner's order, with their icons. The label is looked up
/// per language by [_tabLabel].
const _tabs = <(MenuCategory, IconData)>[
  (MenuCategory.food, Icons.rice_bowl),
  (MenuCategory.drink, Icons.local_drink),
  (MenuCategory.snack, Icons.bakery_dining),
  (MenuCategory.nibble, Icons.cookie),
];

/// The tab label for [category] in the current language.
String _tabLabel(AppLocalizations l10n, MenuCategory category) =>
    switch (category) {
      MenuCategory.food => l10n.customerCategoryFood,
      MenuCategory.drink => l10n.customerCategoryDrink,
      MenuCategory.snack => l10n.customerCategorySnack,
      MenuCategory.nibble => l10n.customerCategoryNibble,
    };

/// The row of category tiles under the app bar, on the cream page.
///
/// Still a `TabBar` (decision TABS1), so tapping, swiping the menu, keeping
/// the chosen tab while visiting the cart and each tab's scroll position all
/// work as before; only the look changes. Scrollable, so a tile grows with
/// its label and nothing is cut off on a small phone or with large text.
class _CategoryBar extends StatelessWidget {
  const _CategoryBar();

  /// A scrollable `TabBar` with one [_CategoryTile] per entry in [_tabs],
  /// tall enough for the icon and label at the user's text size.
  @override
  Widget build(BuildContext context) {
    // Room for the icon and one line of label at the user's text size,
    // plus the tile's padding and a little space for its shadow.
    final height = MediaQuery.textScalerOf(context).scale(16) + 64;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TabBar(
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        dividerColor: Colors.transparent,
        // The tiles draw the selection themselves, and the highlight moving
        // is the tap feedback: a ripple would be hidden under the opaque
        // tiles anyway.
        indicator: const BoxDecoration(),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        tabs: [
          for (final (index, (category, icon)) in _tabs.indexed)
            Tab(
              height: height,
              child: _CategoryTile(
                index: index,
                label: _tabLabel(AppLocalizations.of(context)!, category),
                icon: icon,
              ),
            ),
        ],
      ),
    );
  }
}

/// One category tile: an icon over its label. The selected tile is tinted
/// with a red icon and a bold red label; the others are white with a soft
/// shadow and a grey icon.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.index,
    required this.label,
    required this.icon,
  });

  final int index;
  final String label;
  final IconData icon;

  /// Draws the tile, selected or not. It listens to the tab controller's
  /// animation (`AnimatedBuilder`), so it restyles as the tab changes.
  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // Follows a swipe: the highlight moves as soon as a page is mostly in
    // view. After a tap it jumps straight to the tapped tile, instead of
    // stepping through the tiles in between.
    return AnimatedBuilder(
      animation: controller.animation!,
      builder: (context, _) {
        final current = controller.indexIsChanging
            ? controller.index
            : controller.animation!.value.round();
        final selected = current == index;
        final colour = selected ? scheme.primary : scheme.onSurfaceVariant;
        return Container(
          constraints: const BoxConstraints(minWidth: 76),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: selected
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Decoration only: the label is what screen readers say.
              ExcludeSemantics(child: Icon(icon, color: colour, size: 26)),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                // Unselected: the theme's weight (bold); selected: heavier.
                style: text.labelMedium?.copyWith(
                  color: colour,
                  fontWeight: selected ? FontWeight.w900 : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One tab: the "Đơn của bạn" banner (scrolls away with the grid), then the
/// tab's items, or a short message when the category has none yet.
class _TabContent extends StatelessWidget {
  const _TabContent({
    super.key,
    required this.items,
    required this.myActive,
    required this.menu,
  });

  final List<MenuItem> items;
  final List<Order> myActive;

  /// For the add dialog's toppings and drinks.
  final MenuState menu;

  /// The space under the last row. The "Added" message covers about 56 px
  /// there, and the last "+" must stay free for a second tap.
  ///
  /// With an empty cart: also the height the summary bar is about to take
  /// (one dish, about 70 px), so the last row isn't covered when the first
  /// dish brings it up, and the iPhone home bar. With the bar shown, it keeps
  /// clear of the home bar itself.
  double _roomBelow(BuildContext context) =>
      16 +
      56 +
      (Cart.instance.isEmpty
          ? 24 +
                MediaQuery.textScalerOf(context).scale(46) +
                MediaQuery.paddingOf(context).bottom
          : 0);

  /// A scrolling list: the banner (if any orders are active), then a grid of
  /// [_MenuTile]s or an empty-category message. Gets its data from the parent.
  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        if (myActive.isNotEmpty)
          SliverToBoxAdapter(child: _MyOrdersBanner(orders: myActive)),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _MenuMessage(
              text: AppLocalizations.of(context)!.customerCategoryEmpty,
            ),
          )
        else
          ListenableBuilder(
            listenable: Cart.instance,
            builder: (context, grid) => SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, _roomBelow(context)),
              sliver: grid,
            ),
            child: SliverGrid(
              // Columns follow the width: tiles are at most 220 px wide, so a
              // 360 px phone gets 2 columns and a laptop gets 4-6. All tiles
              // are equally high: see [_MenuTile.heightFor].
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisExtent: _MenuTile.heightFor(context),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _MenuTile(item: items[index], menu: menu),
                childCount: items.length,
              ),
            ),
          ),
      ],
    );
  }
}

/// Centered text with an optional button, for the error and empty states.
class _MenuMessage extends StatelessWidget {
  const _MenuMessage({required this.text, this.action});

  final String text;
  final Widget? action;

  /// Centers [text] with the optional [action] button under it.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

/// A banner at the top of the menu listing this session's active orders.
/// Rendered only when there's at least one; hidden otherwise.
class _MyOrdersBanner extends StatelessWidget {
  final List<Order> orders;
  const _MyOrdersBanner({required this.orders});

  /// A tinted box with the "Đơn của bạn" title and one [_BannerRow] per
  /// order: short id, status (or "Hết hạn thanh toán") and total in VND.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long, color: scheme.onPrimaryContainer),
                const SizedBox(width: 8),
                // Expanded: a long translation wraps instead of overflowing.
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.customerYourOrders,
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...orders.map(
              (o) => _BannerRow(
                order: o,
                child: Row(
                  children: [
                    Text(
                      '#${shortOrderId(o.id)}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        o.expiredUnpaid
                            ? AppLocalizations.of(context)!.customerOrderExpired
                            : o.status.localized(AppLocalizations.of(context)!),
                        style: TextStyle(color: scheme.onPrimaryContainer),
                      ),
                    ),
                    // Shrinks instead of overflowing at large text sizes.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatVnd(o.total),
                          style: TextStyle(color: scheme.onPrimaryContainer),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One banner line. An old transfer order that is waiting for payment, or
/// expired and still renewable, opens the payment page when tapped; a
/// no-amount (`bank_transfer_static`) order waiting for payment opens
/// `StaticQrPaymentPage`. A cash order is
/// never tappable, even in `awaiting_payment`, where it starts (it has no QR
/// and nothing to pay online).
class _BannerRow extends StatelessWidget {
  const _BannerRow({required this.order, required this.child});

  final Order order;
  final Widget child;

  /// Shows [child] as a plain padded row, or wrapped in a tappable area (at
  /// least 48 px tall) that opens the payment page when [order] needs it.
  @override
  Widget build(BuildContext context) {
    final opensPayment =
        order.paymentMethod == PaymentMethod.bank_transfer &&
        (order.status == OrderStatus.awaiting_payment || order.expiredUnpaid);
    final opensStaticPayment =
        order.paymentMethod == PaymentMethod.bank_transfer_static &&
        order.status == OrderStatus.awaiting_payment;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: child,
    );
    if (!opensPayment && !opensStaticPayment) return row;
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => paymentPageFor(order.id, order.paymentMethod),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(alignment: Alignment.centerLeft, child: row),
      ),
    );
  }
}

/// One menu item in the grid: picture, name, price and a round "+".
///
/// A sold-out item (`available == false`) is dimmed, carries a "Hết hàng"
/// label over its picture and has a disabled "+"; the tile keeps its size.
class _MenuTile extends StatelessWidget {
  final MenuItem item;
  final MenuState menu;
  const _MenuTile({required this.item, required this.menu});

  /// The picture's height, the same in every tile (owner, 2027-01-01).
  static const _picture = 96.0;
  static const _textPadding = EdgeInsets.fromLTRB(12, 10, 6, 4);
  static const _nameToPrice = 4.0;

  /// The most lines of the translation under the name; the rest is cut.
  static const _translationLines = 3;

  /// The height of one line in [style] at the phone's text size.
  static double _lineHeight(BuildContext context, TextStyle? style) {
    final oneLine = TextPainter(
      text: TextSpan(text: 'X', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final height = oneLine.height;
    oneLine.dispose();
    return height;
  }

  /// The height of every tile: the picture, two lines of the name, the price
  /// row and, in the other languages, three lines of translation. Shorter
  /// texts leave room above the price. Measured at text x1.0 and x2.0: 216
  /// and 262 px in Vietnamese, 272 and 374 px in the others.
  static double heightFor(BuildContext context) {
    final line = _lineHeight(context, Theme.of(context).textTheme.titleSmall);
    final translation = AppLocalizations.of(context)!.localeName == 'vi'
        ? 0.0
        : _translationLines *
              _lineHeight(context, TranslatedName.style(context));
    final margin = CardTheme.of(context).margin ?? const EdgeInsets.all(4);
    // The "+" needs 48 px to tap; a very large price is higher than that.
    final priceRow = math.max(kMinInteractiveDimension, line);
    return (margin.vertical +
            _picture +
            _textPadding.vertical +
            2 * line +
            translation +
            _nameToPrice +
            priceRow)
        .ceilToDouble();
  }

  /// A card with the picture, the Vietnamese name (two lines at most), in
  /// other languages the translation under it, the price and
  /// the "+" button, which calls [_add] (null when sold out). A sold-out card
  /// is drawn at half opacity with the [_SoldOutLabel] on top, undimmed.
  @override
  Widget build(BuildContext context) {
    final card = _card(context);
    if (item.available) return card;
    return Stack(
      children: [
        Positioned.fill(child: Opacity(opacity: 0.5, child: card)),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: _picture,
          // Shrinks instead of being cut off: long in some languages.
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: _SoldOutLabel()),
            ),
          ),
        ),
      ],
    );
  }

  /// The card itself: picture on top, then the name, then price and "+".
  Widget _card(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    // White rounded card with a soft shadow (from the customer theme's
    // cardTheme).
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _picture,
            child: _TileImage(item: item),
          ),
          Expanded(
            child: Padding(
              padding: _textPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The menu's own description isn't shown (owner decision TILE1).
                  Text(
                    item.name,
                    style: text.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  TranslatedName(
                    item.nameFor(l10n.localeName),
                    vietnamese: item.name,
                    maxLines: _translationLines,
                  ),
                  const Spacer(),
                  const SizedBox(height: _nameToPrice),
                  Row(
                    children: [
                      Expanded(
                        // One line always; shrinks instead of wrapping.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatVnd(item.price),
                            style: text.titleSmall,
                            maxLines: 1,
                          ),
                        ),
                      ),
                      AddItemButton(
                        tooltip: l10n.customerAddItem(item.name),
                        onPressed: item.available ? () => _add(context) : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Does nothing for a sold-out item (the "+" is disabled anyway).
  /// Drinks, snacks and Ăn vặt items go straight into the cart. A food asks
  /// for toppings and drinks first (when there is anything to offer), and
  /// the cart changes only once the customer confirms; a cancel adds nothing.
  Future<void> _add(BuildContext context) async {
    if (!item.available) return;
    final drinks = [
      for (final i in menu.items)
        if (i.category == MenuCategory.drink) i,
    ];
    AddFoodChoice choice = const AddFoodChoice();
    if (item.category == MenuCategory.food &&
        addFoodAsks(item, menu.toppings, drinks)) {
      final picked = await showAddFoodDialog(
        context,
        dish: item,
        toppings: menu.toppings,
        drinks: drinks,
      );
      if (picked == null) return;
      choice = picked;
    }
    // The customer confirmed, so the cart changes even if this tile was
    // rebuilt away meanwhile (menu reload); only the SnackBar needs it.
    Cart.instance.add(item, toppings: choice.toppings);
    for (final drink in choice.drinks) {
      Cart.instance.add(drink);
    }
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final added = [
      item.name,
      ...countedNames(choice.drinks.map((d) => d.name)),
    ].join(' + ');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.customerAdded(added)),
          duration: const Duration(milliseconds: 800),
        ),
      );
  }
}

/// The "Hết hàng" (sold out) pill shown over a sold-out tile's picture. Dark
/// with white text, so it stays readable on any photo.
class _SoldOutLabel extends StatelessWidget {
  const _SoldOutLabel();

  /// A small rounded dark box with the label, one line.
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          AppLocalizations.of(context)!.customerSoldOut,
          maxLines: 1,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

/// The item's picture from `/api/images/<name>`, cropped to fill the
/// space it gets. With no picture, while it loads, or when it fails (missing
/// file, offline), the placeholder shows instead, so the tile always looks
/// complete.
class _TileImage extends StatelessWidget {
  const _TileImage({required this.item});

  final MenuItem item;

  /// Tiles are at most 220 px wide (about 170 px on a phone); decoding at
  /// 480 px keeps photos sharp on phone screens up to 3x pixel density,
  /// without decoding a big photo at full size.
  static const _decodeWidth = 480;

  /// Loads the picture over the network, or shows the placeholder when the
  /// item has no picture, while it loads, or if the load fails.
  @override
  Widget build(BuildContext context) {
    final url = OrderApiClient.imageUrlFor(item);
    const placeholder = _TileImagePlaceholder();
    if (url == null) return placeholder;
    return SizedBox.expand(
      child: Image.network(
        url,
        fit: BoxFit.cover,
        cacheWidth: _decodeWidth,
        semanticLabel: item.nameFor(AppLocalizations.of(context)!.localeName),
        // The placeholder until the first frame is ready (a cached picture
        // arrives synchronously and shows at once), so a tile is never blank.
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
            wasSynchronouslyLoaded || frame != null ? child : placeholder,
        errorBuilder: (context, error, stackTrace) => placeholder,
      ),
    );
  }
}

/// Coloured block with an icon, shown when there is no picture to show.
class _TileImagePlaceholder extends StatelessWidget {
  const _TileImagePlaceholder();

  /// The whole space filled with a theme colour and a restaurant icon.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.expand(
      child: ColoredBox(
        color: scheme.secondaryContainer,
        child: Icon(
          Icons.restaurant,
          size: 40,
          color: scheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

/// The small round dark-red "+" on a menu tile. The circle is 36 px, but the
/// tap area stays at least 48 x 48 so it is easy to hit with a thumb. With
/// [onPressed] null it shows Flutter's disabled (greyed) colours and keeps
/// its tooltip (the menu tile does this for a sold-out item).
@visibleForTesting
class AddItemButton extends StatelessWidget {
  const AddItemButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  /// Also the screen reader label, e.g. "Thêm Xôi thịt".
  final String tooltip;
  final VoidCallback? onPressed;

  /// A small filled icon button with a "+" icon, [tooltip] and [onPressed].
  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: 20,
      icon: const Icon(Icons.add),
      style: IconButton.styleFrom(
        fixedSize: const Size(36, 36),
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}
