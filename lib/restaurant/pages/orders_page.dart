import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/api/order_repository.dart';
import '../../shared/chime.dart';
import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../../shared/localized_labels.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';
import '../../shared/widgets/language_picker.dart';
import '../state/staff_session_controller.dart';
import 'export_month_dialog.dart';
import 'menu_edit_page.dart';
import 'order_status_dialogs.dart';
import 'staff_action.dart';

/// The fixed message staff see for a failed staff action, in the language
/// of [l10n], or null when there is nothing to show (success, or a 401 that
/// already brought up the login screen). It is chosen only by [outcome], so
/// the server's own text is never shown. [conflictText] is the text for a
/// 409, [notSetUpText] for a 503 and [otherText] for any other failure; they
/// differ between the buttons.
String? _staffOutcomeText(
  StaffActionOutcome outcome,
  AppLocalizations l10n, {
  required String otherText,
  required String conflictText,
  required String notSetUpText,
}) => switch (outcome) {
  StaffActionOutcome.ok || StaffActionOutcome.sessionEnded => null,
  StaffActionOutcome.disabled => l10n.payDisabled,
  StaffActionOutcome.tooManyTries => l10n.payTryLater,
  StaffActionOutcome.conflict => conflictText,
  StaffActionOutcome.notSetUp => notSetUpText,
  StaffActionOutcome.other => otherText,
};

/// The transfer content staff look for in the bank app: `DH` + the last 6
/// digits of the order id (all of them when fewer; non-digits skipped; an id
/// with no digit gets 6 digits from a fixed hash). Mirrors
/// `transferReference` in `backend/lib/vietqr.dart` (the backend can't be
/// imported); keep them in sync by hand.
String transferReference(String orderId) {
  final digits = orderId.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isNotEmpty) {
    return 'DH${digits.length <= 6 ? digits : digits.substring(digits.length - 6)}';
  }
  var hash = 0x811C9DC5; // FNV-1a, 32 bit
  for (final unit in orderId.codeUnits) {
    // hash * 0x01000193 written as hash * 2^24 + hash * 403 so every step
    // stays below 2^53 and gives the same number on web as on the VM.
    final x = hash ^ unit;
    hash = ((x & 0xFF) * 16777216 + x * 403) % 4294967296;
  }
  return 'DH${(hash % 1000000).toString().padLeft(6, '0')}';
}

/// Home screen for the restaurant app.
///
/// Three jobs:
///   1. List the orders in two lists ([splitOrders]): those the shop has taken
///      on, and those whose payment staff still have to confirm. From
///      [kTwoColumnMinWidth] up they stand side by side, below it they are two
///      tabs. The second one has a red circle with its number of orders.
///   2. Fire a snackbar + play a two-note chime for new work: a new order id
///      that arrives `awaiting_payment` (cash or transfer), and an unpaid
///      order that was already on screen, never rang, and becomes
///      `preparing` or `paid` after payment. Each id rings at most once, so a
///      new order that rang on arrival doesn't ring again when it is paid.
///   3. Show a live count of orders that need attention (`awaiting_payment`,
///      `preparing` and `paid`) as an AppBar badge.
///   4. Let staff move orders on. An unpaid card has "Đã nhận thanh toán"
///      ([confirmPaymentReceived]), "Hủy đơn này" ([confirmCancel]) and "Đổi
///      phương thức thanh toán" ([confirmSwitchPaymentMethod]). The other
///      cards have "Đánh dấu đã phục vụ" (sent at once), a cancel button and
///      the "Đổi trạng thái" picker, which asks before every move.
///
/// The AppBar also has buttons for the month export, for the menu editing
/// screen (`MenuEditPage`, a plain `Navigator.push`) and to log out.
///
/// Every staff button sends the signed-in session through [runStaffAction];
/// a 401 ends the session and the app's login gate (`RestaurantApp`) replaces
/// this page, and everything pushed on top of it, with the login screen.
///
/// "New" is decided against [_seenIds], the ids already in the repository
/// when this screen last processed a change. On first mount it is seeded with
/// whatever is already there, so historical orders don't ring on page load.
/// The page is built right after sign-in, while the cache is still empty, so
/// it is seeded again from the first list the feed loads
/// ([OrderRepository.initialLoads] changed): signing in never rings for the
/// orders that were already there.
/// [_awaitingUnrung] holds the seeded ids (cash or transfer) that were
/// `awaiting_payment`: the only known ids that may still ring (once, when
/// they become `preparing` or `paid`).
/// An expired or revived order is never in it, so it never rings again.
///
/// The server can show an order as `awaiting_payment` up to 15 s after its
/// deadline, so the screen treats `paymentDueAt <= now` as expired itself
/// (see [_isExpired]); a one-shot timer re-checks at the next deadline.
class OrdersPage extends StatefulWidget {
  /// [now] is the clock used for deadlines and [chime] what rings for new
  /// work; tests pass their own.
  const OrdersPage({
    super.key,
    this.now = DateTime.now,
    this.chime = playChime,
  });

  final DateTime Function() now;
  final void Function() chime;

  /// Creates the state object that holds the bookkeeping for this page.
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

/// An unpaid transfer order whose deadline has passed, even if the server
/// hasn't cancelled it yet.
bool _isLapsed(Order o, DateTime now) =>
    o.status == OrderStatus.awaiting_payment &&
    o.paymentDueAt != null &&
    !o.paymentDueAt!.isAfter(now);

/// Shown as expired: cancelled by the server for an unpaid transfer, or
/// lapsed by the clock but not yet swept.
bool _isExpired(Order o, DateTime now) => o.expiredUnpaid || _isLapsed(o, now);

/// From this width (logical pixels) up the orders screen shows two columns,
/// below it two tabs. Only the width decides, not the kind of device.
const kTwoColumnMinWidth = 720.0;

/// Splits [orders] into the two lists of the orders screen at time [now].
///
/// `waiting` holds the orders whose payment staff still have to confirm
/// (`awaiting_payment` and not lapsed), newest placed first. `handled` holds
/// everything else, grouped by status: preparing, paid, finished, cancelled.
/// Inside a group the earliest payment ([Order.sortTime]) is on top: first
/// come, first served. A lapsed order is shown as cancelled, so it is in
/// `handled` and ranks as cancelled. The id decides last, so the order never
/// changes between two rebuilds.
({List<Order> handled, List<Order> waiting}) splitOrders(
  List<Order> orders,
  DateTime now,
) {
  int rank(Order o) => switch (o.status) {
    OrderStatus.preparing => 0,
    OrderStatus.paid => 1,
    OrderStatus.finished => 2,
    // `awaiting_payment` is only here when lapsed.
    OrderStatus.cancelled || OrderStatus.awaiting_payment => 3,
  };

  final handled = <Order>[];
  final waiting = <Order>[];
  for (final o in orders) {
    final waits =
        o.status == OrderStatus.awaiting_payment && !_isLapsed(o, now);
    (waits ? waiting : handled).add(o);
  }
  // compareTo, not ==: a payment time is UTC and a placed time local, and
  // DateTime's == also compares that.
  handled.sort((a, b) {
    final byStatus = rank(a).compareTo(rank(b));
    if (byStatus != 0) return byStatus;
    final byTime = a.sortTime.compareTo(b.sortTime);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  waiting.sort((a, b) {
    final byTime = b.placedAt.compareTo(a.placedAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  });
  return (handled: handled, waiting: waiting);
}

/// State behind [OrdersPage]: remembers which orders it has already seen so
/// only new work rings, tracks payment actions in flight, and keeps one timer
/// for the next payment deadline. It listens to [OrderRepository] and calls
/// `setState` on every change, so the whole list rebuilds.
class _OrdersPageState extends State<OrdersPage> {
  /// Ids of every order already in the repository when the last change was
  /// processed. An id not in here is "new".
  final _seenIds = <String>{};

  /// Known orders seeded at start as `awaiting_payment` that have not rung
  /// yet; each rings once if it becomes `preparing` or `paid`.
  final _awaitingUnrung = <String>{};

  /// Ids with a staff action running (payment or status), so every action
  /// button of that card disables: a double tap sends one request.
  final _busyIds = <String>{};

  /// Fires at the next payment deadline so the card flips to "expired" on
  /// time; null when no awaiting order has a future deadline.
  Timer? _expiryTimer;

  /// [OrderRepository.initialLoads] as last seen. When it changes, the
  /// change being processed is the first load of a (re)started feed.
  int _seenLoads = 0;

  /// Seeds [_seenIds] and [_awaitingUnrung] from the orders already loaded (so
  /// old orders don't ring), subscribes to the repository, and starts the
  /// expiry timer. [dispose] undoes the listener and the timer.
  @override
  void initState() {
    super.initState();
    final repo = OrderRepository.instance;
    _seed(repo);
    repo.addListener(_onRepoChanged);
    _scheduleExpiry();
  }

  /// Marks every order in the repository as seen (so none rings) and notes
  /// the orders still waiting for money, the only known ids that
  /// may ring later, once.
  void _seed(OrderRepository repo) {
    final now = widget.now();
    _seenLoads = repo.initialLoads;
    _seenIds.clear();
    _awaitingUnrung.clear();
    for (final o in repo.orders) {
      _seenIds.add(o.id);
      if (o.status == OrderStatus.awaiting_payment && !_isLapsed(o, now)) {
        _awaitingUnrung.add(o.id);
      }
    }
  }

  /// Removes the repository listener and cancels the expiry timer, so nothing
  /// calls back into a page that no longer exists.
  @override
  void dispose() {
    OrderRepository.instance.removeListener(_onRepoChanged);
    _expiryTimer?.cancel();
    super.dispose();
  }

  /// One-shot timer for the nearest future deadline of an awaiting order, so
  /// the card flips to "expired" without waiting for the server.
  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final now = widget.now();
    DateTime? next;
    for (final o in OrderRepository.instance.orders) {
      final due = o.paymentDueAt;
      if (o.status != OrderStatus.awaiting_payment || due == null) continue;
      if (due.isAfter(now) && (next == null || due.isBefore(next))) next = due;
    }
    if (next == null) return;
    _expiryTimer = Timer(
      next.difference(now) + const Duration(milliseconds: 50),
      () {
        if (!mounted) return;
        setState(() {});
        _scheduleExpiry();
      },
    );
  }

  /// Compare the latest repository state against what we've seen and ring
  /// (one chime per tick) for new work, with a plain snackbar per order.
  /// Then update the bookkeeping so nothing rings twice. Only the last
  /// snackbar stays visible, because each one replaces the one before.
  /// Runs on every repository notification, then rebuilds the page.
  void _onRepoChanged() {
    if (!mounted) return;
    final repo = OrderRepository.instance;
    if (repo.initialLoads != _seenLoads) {
      // The first list of a (re)started feed: old orders, not news. Seed
      // from it and ring for nothing; later changes ring as usual.
      _seed(repo);
      _scheduleExpiry();
      setState(() {});
      return;
    }
    final now = widget.now();
    final toAnnounce = <Order>[];
    for (final o in repo.orders) {
      if (!_seenIds.contains(o.id)) {
        // A new id rings when it is work for staff right now: an unpaid
        // order, or one another device confirmed before this page saw it.
        if (o.status == OrderStatus.preparing ||
            (o.status == OrderStatus.awaiting_payment && !_isLapsed(o, now))) {
          toAnnounce.add(o);
        }
      } else if (_awaitingUnrung.contains(o.id)) {
        // Known unpaid order that never rang: paid -> rings once.
        if (o.status == OrderStatus.preparing || o.status == OrderStatus.paid) {
          toAnnounce.add(o);
          _awaitingUnrung.remove(o.id);
        } else if (o.status != OrderStatus.awaiting_payment) {
          _awaitingUnrung.remove(o.id);
        }
      }
    }
    if (toAnnounce.isNotEmpty) widget.chime();
    final l10n = AppLocalizations.of(context)!;
    for (final order in toAnnounce) {
      final waitingTransfer =
          order.status == OrderStatus.awaiting_payment &&
          order.paymentMethod != PaymentMethod.cash;
      final text = waitingTransfer
          ? l10n.orderNewFromWaitingTransfer(order.customerName)
          : l10n.orderNewFrom(order.customerName);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(text), duration: const Duration(seconds: 5)),
        );
    }
    _seenIds.addAll(repo.orders.map((o) => o.id));
    _scheduleExpiry();
    setState(() {});
  }

  /// The main button and the cancel buttons: a cancel asks first
  /// ([confirmCancel]), "Đánh dấu đã phục vụ" is sent at once.
  Future<void> _changeStatus(Order order, OrderStatus target) => _askAndSend(
    order.id,
    ask: (shown) async =>
        target != OrderStatus.cancelled || await confirmCancel(context, shown)
        ? target
        : null,
    send: (target, headers) => OrderRepository.instance.updateStatus(
      order.id,
      target,
      staffHeaders: headers,
    ),
    conflictText: (l10n) =>
        _statusConflictText(l10n, order.id, l10n.orderChangeStatusNotAllowed),
  );

  /// "Đổi trạng thái" with [targets]; every pick asks once more
  /// ([confirmCancel] or [confirmStatusChange]).
  Future<void> _pickStatus(Order order, List<OrderStatus> targets) =>
      _askAndSend(
        order.id,
        ask: (shown) async {
          final shownExpired = _isExpired(shown, widget.now());
          final target = await pickStatus(context, targets);
          if (target == null || !mounted) return null;
          // Changed while the list was open: don't ask about an old status,
          // [_askAndSend] refuses the pick.
          if (_hasChanged(shown, shownExpired)) return target;
          final yes = target == OrderStatus.cancelled
              ? await confirmCancel(context, shown)
              : await confirmStatusChange(context, shown, target);
          return yes ? target : null;
        },
        send: (target, headers) => OrderRepository.instance.updateStatus(
          order.id,
          target,
          staffHeaders: headers,
        ),
        conflictText: (l10n) => _statusConflictText(
          l10n,
          order.id,
          l10n.orderChangeStatusNotAllowed,
        ),
      );

  /// "Đã nhận thanh toán": staff choose the new status in
  /// [confirmPaymentReceived]. A plain status change for every payment method
  /// (owner decision B); the server records the payment time.
  Future<void> _paymentReceived(Order order) => _askAndSend(
    order.id,
    ask: (shown) => confirmPaymentReceived(context, shown),
    send: (target, headers) => OrderRepository.instance.updateStatus(
      order.id,
      target,
      staffHeaders: headers,
    ),
    conflictText: (l10n) =>
        _statusConflictText(l10n, order.id, l10n.payConflict),
  );

  /// "Đổi phương thức thanh toán": cash to the no-amount transfer, or a
  /// transfer to cash. The order stays unpaid.
  Future<void> _switchPaymentMethod(Order order) => _askAndSend(
    order.id,
    ask: (shown) async => await confirmSwitchPaymentMethod(context, shown)
        ? otherPaymentMethod(shown)
        : null,
    send: (method, headers) => method == PaymentMethod.cash
        ? OrderRepository.instance.staffSwitchToCash(
            order.id,
            staffHeaders: headers,
          )
        : OrderRepository.instance.staffSwitchToStaticTransfer(
            order.id,
            staffHeaders: headers,
          ),
    // Only the switch to transfer needs the server's QR picture.
    notSetUpText: (l10n) => order.paymentMethod == PaymentMethod.cash
        ? l10n.orderSwitchStaticNotSetUp
        : l10n.orderUpdateFailed,
  );

  /// "Chuyển sang tiền mặt" on an expired transfer: sent at once. No time
  /// limit for staff (PAY13).
  Future<void> _reviveAsCash(Order order) => _askAndSend(
    order.id,
    ask: (_) async => true,
    send: (_, headers) => OrderRepository.instance.staffSwitchToCash(
      order.id,
      staffHeaders: headers,
    ),
    otherText: (l10n) => l10n.payFailed,
  );

  /// The one path of every staff button on a card: [ask] (a dialog, or
  /// nothing) and then [send] with its answer. A null answer sends nothing.
  ///
  /// The card counts as busy from the first tap, dialog included, so a second
  /// tap can't open a second dialog or send twice.
  ///
  /// The dialog is built from the order as it is now in the repository, and
  /// after the answer the order is read again: if it changed meanwhile (see
  /// [_hasChanged]), nothing is sent and staff see that the order was already
  /// handled, so an answer never acts on a state staff didn't see.
  ///
  /// On success the repository (and the live stream) update the card. On
  /// failure staff see a short fixed message and the order stays as it was,
  /// because the cache only changes after the server says yes. A 409 re-reads
  /// the repository. A 401 ends the session (the login screen appears) and
  /// the action is not retried.
  Future<void> _askAndSend<T extends Object>(
    String id, {
    required Future<T?> Function(Order shown) ask,
    required Future<void> Function(T answer, Map<String, String> staffHeaders)
    send,
    String Function(AppLocalizations l10n) conflictText = _payConflict,
    String Function(AppLocalizations l10n) otherText = _updateFailed,
    String Function(AppLocalizations l10n)? notSetUpText,
  }) async {
    if (_busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      final shown = _current(id);
      if (shown == null) return;
      // Taken now, before the dialog, so a payment window that runs out while
      // it is open counts as a change.
      final shownExpired = _isExpired(shown, widget.now());
      final answer = await ask(shown);
      if (answer == null || !mounted) return;
      if (_hasChanged(shown, shownExpired)) {
        _showSnack(AppLocalizations.of(context)!.payConflict);
        return;
      }
      final outcome = await runStaffAction((headers) => send(answer, headers));
      await _report(
        outcome,
        otherText: otherText,
        conflictText: conflictText,
        notSetUpText: notSetUpText ?? otherText,
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  static String _payConflict(AppLocalizations l10n) => l10n.payConflict;
  static String _updateFailed(AppLocalizations l10n) => l10n.orderUpdateFailed;

  /// Whether the order staff were shown is no longer the one in the
  /// repository: gone, another status or payment method, another deadline, or
  /// its payment window ran out since ([shownExpired] is how it was shown).
  bool _hasChanged(Order shown, bool shownExpired) {
    final latest = _current(shown.id);
    return latest == null ||
        latest.status != shown.status ||
        latest.paymentMethod != shown.paymentMethod ||
        latest.paymentDueAt != shown.paymentDueAt ||
        _isExpired(latest, widget.now()) != shownExpired;
  }

  /// The 409 text of a status change: that the order was cancelled, if the
  /// re-read says so, otherwise [text].
  String _statusConflictText(AppLocalizations l10n, String id, String text) =>
      _current(id)?.status == OrderStatus.cancelled
      ? l10n.orderChangeStatusCancelled
      : text;

  /// The order with [id] as it is now in the repository, or null.
  Order? _current(String id) =>
      OrderRepository.instance.orders.where((o) => o.id == id).firstOrNull;

  /// Replaces the current snackbar with [text].
  void _showSnack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Shows the snackbar for a finished staff action, if it needs one. A 409
  /// first re-reads the repository, awaited, not fire-and-forget: the
  /// refresh's own merge can ring the new-work chime and show its own
  /// snackbar (e.g. the order really did move on, paid by someone else)
  /// *before* this one, so ours — the direct answer to the tap — is the one
  /// staff see last, not silently replaced by it.
  Future<void> _report(
    StaffActionOutcome outcome, {
    required String Function(AppLocalizations l10n) otherText,
    required String Function(AppLocalizations l10n) conflictText,
    required String Function(AppLocalizations l10n) notSetUpText,
  }) async {
    if (outcome == StaffActionOutcome.conflict) {
      await OrderRepository.instance.refresh();
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final text = _staffOutcomeText(
      outcome,
      l10n,
      otherText: otherText(l10n),
      conflictText: outcome == StaffActionOutcome.conflict
          ? conflictText(l10n)
          : '',
      notSetUpText: notSetUpText(l10n),
    );
    if (text == null) return;
    _showSnack(text);
  }

  /// One of the two lists, or [emptyText] when it has no orders. [name] is the
  /// key its scroll position is stored under, so that the position survives a
  /// tab change and a change between tabs and columns.
  Widget _orderList(
    List<Order> orders, {
    required String name,
    required String emptyText,
    required DateTime now,
  }) {
    if (orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(emptyText, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.separated(
      key: PageStorageKey<String>(name),
      // Two lists can be on screen at once: neither may claim the page's one
      // primary scroll controller.
      primary: false,
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) => _OrderCard(
        order: orders[i],
        now: now,
        onChangeStatus: (next) => _changeStatus(orders[i], next),
        onPickStatus: (targets) => _pickStatus(orders[i], targets),
        onPaymentReceived: () => _paymentReceived(orders[i]),
        onSwitchPaymentMethod: () => _switchPaymentMethod(orders[i]),
        onReviveAsCash: () => _reviveAsCash(orders[i]),
        busy: _busyIds.contains(orders[i].id),
      ),
    );
  }

  /// Builds the app bar (menu editing button, month export button, language
  /// picker, logout button and a bell [Badge] counting `preparing`, `paid` and
  /// not-yet-lapsed `awaiting_payment` orders) and the two order lists, as
  /// columns or tabs by the available width, or an empty-state message. It
  /// rebuilds through `setState` from [_onRepoChanged], the expiry timer and
  /// staff actions.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final repo = OrderRepository.instance;
    final orders = repo.orders;
    final now = widget.now();
    // PAY10: unpaid transfers, paid ones and orders being prepared need
    // attention. A no-amount transfer has no deadline, so it never lapses.
    final activeCount = orders
        .where(
          (o) =>
              o.status == OrderStatus.preparing ||
              o.status == OrderStatus.paid ||
              (o.status == OrderStatus.awaiting_payment && !_isLapsed(o, now)),
        )
        .length;
    final (:handled, :waiting) = splitOrders(orders, now);
    final handledList = _orderList(
      handled,
      name: 'orders-handled',
      emptyText: l10n.ordersHandledEmpty,
      now: now,
    );
    final waitingList = _orderList(
      waiting,
      name: 'orders-waiting',
      emptyText: l10n.ordersWaitingEmpty,
      now: now,
    );

    // The tab controller sits above both layouts, so the chosen tab is kept
    // when the width changes (a rotated tablet) or the lists are empty.
    return DefaultTabController(
      length: 2,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoColumns = constraints.maxWidth >= kTwoColumnMinWidth;
          return Scaffold(
            appBar: AppBar(
              title: Text(l10n.ordersTitle),
              bottom: twoColumns || orders.isEmpty
                  ? null
                  : TabBar(
                      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                      tabs: [
                        _tab(context, l10n.ordersColumnHandled),
                        _tab(
                          context,
                          l10n.ordersColumnWaiting,
                          count: waiting.length,
                        ),
                      ],
                    ),
              actions: [
                IconButton(
                  tooltip: l10n.ordersEditMenuTooltip,
                  icon: const Icon(Icons.restaurant_menu),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MenuEditPage(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.ordersExportTooltip,
                  icon: const Icon(Icons.download),
                  onPressed: () => showExportMonthDialog(context),
                ),
                const LanguagePicker(),
                // One tap, no dialog: ends this device's session only. The login
                // gate then shows the login screen.
                IconButton(
                  tooltip: l10n.staffLogout,
                  icon: const Icon(Icons.logout),
                  onPressed: () => StaffSessionController.instance.signOut(),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(
                    child: Badge(
                      label: Text('$activeCount'),
                      isLabelVisible: activeCount > 0,
                      child: Icon(
                        activeCount > 0
                            ? Icons.notifications_active
                            : Icons.notifications_none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            body: orders.isEmpty
                ? Center(child: Text(l10n.ordersEmpty))
                : twoColumns
                ? Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: _column(
                          context,
                          l10n.ordersColumnHandled,
                          handledList,
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        flex: 2,
                        child: _column(
                          context,
                          l10n.ordersColumnWaiting,
                          waitingList,
                          count: waiting.length,
                        ),
                      ),
                    ],
                  )
                : TabBarView(children: [handledList, waitingList]),
          );
        },
      ),
    );
  }

  /// One tab of the narrow layout. Two lines, because the names don't fit a
  /// phone's half width on one; the height follows the phone's text size.
  Tab _tab(BuildContext context, String name, {int count = 0}) => Tab(
    height: MediaQuery.textScalerOf(context).scale(46) + 8,
    child: _TitleWithCount(name, count: count, centered: true),
  );

  /// One column of the wide layout: its name (fixed) above its own list.
  Widget _column(
    BuildContext context,
    String name,
    Widget list, {
    int count = 0,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Semantics(
          header: true,
          child: DefaultTextStyle.merge(
            style: Theme.of(context).textTheme.titleMedium,
            child: _TitleWithCount(name, count: count),
          ),
        ),
      ),
      Expanded(child: list),
    ],
  );
}

/// The name of a list, with the red circle for [count] orders waiting for
/// payment confirmation after it (none at 0). Used by the tabs and the column
/// headers.
class _TitleWithCount extends StatelessWidget {
  const _TitleWithCount(
    this.title, {
    required this.count,
    this.centered = false,
  });

  final String title;
  final int count;

  /// Centred in a tab, at the start in a column header.
  final bool centered;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: centered
        ? MainAxisAlignment.center
        : MainAxisAlignment.start,
    children: [
      Flexible(
        child: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: centered ? TextAlign.center : null,
        ),
      ),
      if (count > 0) ...[const SizedBox(width: 8), WaitingCountCircle(count)],
    ],
  );
}

/// The number of orders waiting for payment confirmation, in a red circle
/// ("99+" above 99). Screen readers hear the full sentence instead.
class WaitingCountCircle extends StatelessWidget {
  const WaitingCountCircle(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Grows with the phone's text size, so the number always fits.
    final size = MediaQuery.textScalerOf(context).scale(24);
    return Semantics(
      label: AppLocalizations.of(context)!.ordersWaitingCountSemantics(count),
      excludeSemantics: true,
      child: Container(
        height: size,
        constraints: BoxConstraints(minWidth: size),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        // A circle for one or two digits; "99+" stretches it a little.
        decoration: const ShapeDecoration(
          color: Colors.red,
          shape: StadiumBorder(),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            count > 99 ? '99+' : '$count',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.scaffoldBackgroundColor,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Single order row with the status chip, the payment method, the main
/// button, the payment buttons for an unpaid transfer, and the "Đổi trạng
/// thái" picker and cancel button.
///
/// The main button is "Đánh dấu đã phục vụ" (`finished`, after the
/// check-payment question) for `preparing` and `paid`, and "Đã nhận tiền mặt"
/// (`preparing`, sent at once) for a cash order in `awaiting_payment`. There
/// is no "ready" step. A `paid` order shows the localized "Đã thanh toán"
/// status chip.
///
/// A no-amount transfer (`bank_transfer_static`) reads "Chuyển khoản" like
/// the old one but has no deadline, so it is never shown as expired, and no
/// `DH...` line: the customer typed the order's items, which the card lists,
/// and staff match by those and the total.
///
/// Payment buttons follow the order's current status: a live waiting
/// transfer gets "Đã nhận chuyển khoản" and "Chuyển sang tiền mặt"; an
/// expired one (cancelled by the 5-minute window) gets only "Chuyển sang tiền
/// mặt", with no time limit for staff — a late transfer is checked and
/// refunded by hand. A cash order, also while it is unpaid ("Chưa thanh
/// toán"), gets neither and shows no transfer content.
///
/// The picker lists [allowedTargets] and is absent on a `cancelled` or
/// expired card (cancelled is final). The cancel button is on every card that
/// is not `cancelled`, not `finished` and not expired, last in the row.
class _OrderCard extends StatelessWidget {
  final Order order;

  /// Called with the target status from the main button or a cancel button;
  /// the page asks for confirmation where needed, sends it and reports a
  /// failure.
  final void Function(OrderStatus next) onChangeStatus;

  /// Called by "Đổi trạng thái" with the statuses it may offer.
  final void Function(List<OrderStatus> targets) onPickStatus;

  /// "Đã nhận thanh toán" on an unpaid card.
  final VoidCallback onPaymentReceived;

  /// "Đổi phương thức thanh toán" on an unpaid card.
  final VoidCallback onSwitchPaymentMethod;

  /// "Chuyển sang tiền mặt" on an expired transfer.
  final VoidCallback onReviveAsCash;

  /// True while any staff action for this order is in flight, so every
  /// action button disables instead of allowing a second tap.
  final bool busy;

  /// The clock, to treat a lapsed deadline as expired.
  final DateTime now;

  /// All the data and callbacks come from the page; the card keeps no state.
  const _OrderCard({
    required this.order,
    required this.onChangeStatus,
    required this.onPickStatus,
    required this.onPaymentReceived,
    required this.onSwitchPaymentMethod,
    required this.onReviveAsCash,
    required this.busy,
    required this.now,
  });

  /// Builds one card: title, status and payment chips, the item lines with
  /// toppings and prices, the total and the buttons. An unpaid order has its
  /// own three ([_unpaidButtons]); an expired one only the switch to cash. It
  /// reads only its fields.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final expired = _isExpired(order, now);
    final awaiting = order.status == OrderStatus.awaiting_payment && !expired;
    final inKitchen =
        order.status == OrderStatus.preparing ||
        order.status == OrderStatus.paid;
    final targets = awaiting
        ? const <OrderStatus>[]
        : allowedTargets(order, expired: expired);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.orderCardTitle(
                order.id.length > 4
                    ? order.id.substring(order.id.length - 4)
                    : order.id,
                order.customerName,
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            // Status and payment: status chip, method chip, and for an unpaid transfer the content
            // to look for in the bank app. Wraps on narrow screens.
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  label: Text(
                    (expired ? OrderStatus.cancelled : order.status).localized(
                      l10n,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                Chip(
                  label: Text(order.paymentMethod.localized(l10n)),
                  visualDensity: VisualDensity.compact,
                ),
                if (awaiting) Text(l10n.orderUnpaid),
                // Only the old flow has a `DH...` reference to look for.
                if (awaiting &&
                    order.paymentMethod == PaymentMethod.bank_transfer)
                  Text(l10n.orderTransferContent(transferReference(order.id))),
                if (expired)
                  Text(
                    l10n.orderPaymentExpired,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ...order.items.map(
              (item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Long names and topping lists wrap instead of pushing
                      // the price off a narrow screen; the kitchen needs the
                      // whole text, so nothing is cut. The name gets all the
                      // room the price doesn't need.
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${item.quantity}× ${item.name}'),
                            if (item.toppings.isNotEmpty)
                              Text(
                                countedNames(
                                  item.toppings.map((t) => t.name),
                                  each: item.quantity > 1
                                      ? AppLocalizations.of(context)!
                                            .toppingAmountEach
                                      : null,
                                ).map((name) => '+ $name').join(', '),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Already includes the toppings (OrderItem.subtotal).
                      // Its own width, up to a third of the line: at a large
                      // text size on a narrow phone it wraps ("25.000 / VNĐ")
                      // instead of overflowing; never cut.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth / 3,
                        ),
                        child: Text(
                          formatVnd(item.subtotal),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(),
            // Wrap, not Row: the Vietnamese action label ("Đánh dấu đã phục
            // vụ") is long enough that at a narrow
            // width and a large text scale, the button no longer fits next
            // to the total — it drops to its own line instead of
            // overflowing.
            // The gaps keep the button clear of the total, side by side
            // (spacing) or on its own line (runSpacing).
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 24,
              runSpacing: 12,
              children: [
                Text(
                  l10n.orderTotal(formatVnd(order.total)),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (inKitchen)
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => onChangeStatus(OrderStatus.finished),
                    child: Text(l10n.orderMarkFinished),
                  ),
              ],
            ),
            if (awaiting) ..._unpaidButtons(context, l10n),
            // Not "payment received" for an expired order: a late transfer is
            // checked and refunded by hand, outside the app (PAY5).
            if (expired) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: busy ? null : onReviveAsCash,
                  child: Text(l10n.orderSwitchToCash),
                ),
              ),
            ],
            if (targets.isNotEmpty) ...[
              const SizedBox(height: 8),
              // Cancel always last (SF5).
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => onPickStatus(targets),
                    child: Text(l10n.orderChangeStatus),
                  ),
                  if (inKitchen)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: busy
                          ? null
                          : () => onChangeStatus(OrderStatus.cancelled),
                      child: Text(l10n.orderCancel),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The buttons of an unpaid order, full width under the total: two big ones
  /// ("Đã nhận thanh toán", "Hủy đơn này") and the weaker payment method
  /// switch. The heights are minimums, so a long label or a large text size
  /// wraps and grows the button.
  List<Widget> _unpaidButtons(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    const bigSize = Size.fromHeight(56);
    // Flutter makes buttons 8 dp lower on a computer; keep them big there too.
    const density = VisualDensity.standard;
    return [
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: bigSize,
          visualDensity: density,
          textStyle: theme.textTheme.titleMedium,
        ),
        onPressed: busy ? null : onPaymentReceived,
        child: Text(l10n.orderPaymentReceived, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: bigSize,
          visualDensity: density,
          textStyle: theme.textTheme.titleMedium,
          foregroundColor: error,
          side: BorderSide(color: busy ? theme.disabledColor : error),
        ),
        onPressed: busy ? null : () => onChangeStatus(OrderStatus.cancelled),
        child: Text(l10n.orderCancelThisOrder, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 12),
      TextButton.icon(
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          visualDensity: density,
        ),
        onPressed: busy ? null : onSwitchPaymentMethod,
        icon: const Icon(Icons.swap_horiz),
        label: Text(l10n.orderSwitchPaymentMethod, textAlign: TextAlign.center),
      ),
    ];
  }
}
