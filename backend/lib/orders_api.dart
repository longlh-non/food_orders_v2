import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:shelf/shelf.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'client_address.dart';
import 'order_keys.dart';
import 'order_limits.dart';
import 'order_status_log.dart';
import 'orders_export.dart';
import 'orders_report.dart';
import 'report_detail.dart';
import 'report_summary.dart';
import 'shop_settings.dart';
import 'staff_gate.dart';
import 'vietqr.dart';

/// The orders API: routes plus the storage behind them.
///
/// Orders live in the SQLite [Database] passed in (see `database.dart`), so
/// they survive a restart. Tests pass an in-memory database per test.
/// `bin/server.dart` creates exactly one instance.
///
/// Serves the order routes (list, create, change status), the payment routes
/// (switch to cash, renew, confirm, QR, bank info), the staff month export
/// and the live `/orders/stream`. Every change to an order is also sent to
/// all stream clients. The customer's own view (`/my-orders`, its stream and
/// the per-order customer routes) is opened by the order's customer key
/// (`order_keys.dart`), of which only a hash is stored. Lifecycle: [startExpirySweep] opens a timer and
/// [close] stops it and closes the stream.
class OrdersApi {
  /// [maxStoredOrders] is for tests; the server uses the default. Without a
  /// [staffGate] the staff-only routes (month export, staff switch to cash,
  /// confirm payment, and the session-only order feed `GET /orders` and
  /// `GET /orders/stream`) answer 403 (fail closed).
  /// Without [shopSettings] bank transfer counts as not set up (fail closed).
  /// [now] is the server clock used for `paymentDueAt`; tests inject one.
  /// [orderStatusLogCap] is for tests (the ring buffer, AL5); the server
  /// uses the default, [maxOrderStatusLogRows].
  /// [customerStreamSlots] holds the caps on open customer streams; tests
  /// pass small ones, the server uses the defaults (PS-16).
  /// [ssePingInterval] is how often both streams send `: ping` (and the staff
  /// stream re-checks its session, PS-11); tests pass a short one, the server
  /// uses the default, [defaultSsePingInterval].
  /// [orderLimits] are the abuse limits on `POST /orders` (PS-13, PS-15,
  /// PS-23) and its body-read deadline; tests pass small or large ones, the
  /// server uses the defaults. [clientAddresses] works out the client
  /// address (PS-12, PS-14); without it only `127.0.0.1` and `::1` are
  /// trusted proxies. [log] receives the two runtime lines of the limits
  /// (the ceiling line and the untrusted `X-Forwarded-For` line); default
  /// stderr.
  OrdersApi(
    this._db, {
    this.maxStoredOrders = defaultMaxStoredOrders,
    StaffGate? staffGate,
    ShopSettings? shopSettings,
    DateTime Function()? now,
    this._imagesDir,
    this._bankTransferSuspended = bankTransferSuspendedForNewOrders,
    int? orderStatusLogCap,
    CustomerStreamSlots? customerStreamSlots,
    this._ssePingInterval = defaultSsePingInterval,
    OrderLimits orderLimits = const OrderLimits(),
    ClientAddressResolver? clientAddresses,
    void Function(String line)? log,
  }) : _limits = orderLimits,
       _addresses =
           clientAddresses ??
           ClientAddressResolver(TrustedProxies.parse(null), log: log),
       _ceiling = OrderCeiling(
         limit: orderLimits.globalCeiling,
         window: orderLimits.window,
         inFlightWait: orderLimits.bodyReadTimeout,
         log: log,
       ),
       _gate = staffGate ?? StaffGate(),
       _streamSlots = customerStreamSlots ?? CustomerStreamSlots(),
       _settings = shopSettings ?? ShopSettings({}),
       _now = now ?? DateTime.now,
       _statusLog = OrderStatusLog(_db, now: now, cap: orderStatusLogCap);

  /// Bank details; bank transfer orders need [ShopSettings.transferEnabled].
  final ShopSettings _settings;

  /// The folder `GET /images` serves, where the `STATIC_QR_IMAGE` file must
  /// be. Without it the static QR counts as not set up (fail closed).
  final Directory? _imagesDir;

  /// Whether a new `bank_transfer` order is refused. [bankTransferSuspended]
  /// in the constructor is the seam tests (and a future switch-on) use; the
  /// server takes the default, [bankTransferSuspendedForNewOrders].
  final bool _bankTransferSuspended;

  /// The static QR is usable right now: valid name and the file present in
  /// the images folder. Looked up on every call, so no restart is needed.
  bool get _staticQrReady {
    final dir = _imagesDir;
    return dir != null && _settings.staticQrEnabled(dir);
  }

  /// The server's own clock (never the client's).
  final DateTime Function() _now;

  /// Guards the staff-only routes (the month export, PATCH, both staff
  /// switches and `confirm-payment`).
  final StaffGate _gate;

  /// Records who/what changed an order's status, from what to what, and
  /// when (schema step 12, order-status-audit-log). Every write below that
  /// changes `orders.status` logs it in the same transaction (AL4).
  final OrderStatusLog _statusLog;

  /// New orders are refused (503) once this many are stored, so a flood of
  /// POSTs can't fill the disk. Old orders are never deleted automatically.
  final int maxStoredOrders;

  /// Shared with `MenuApi`. Whoever opened it closes it — not this class.
  final Database _db;

  /// The caps on open `GET /my-orders/stream` connections (PS-16).
  final CustomerStreamSlots _streamSlots;

  /// How often an open stream gets a `: ping` line.
  final Duration _ssePingInterval;

  /// The numbers of the abuse limits on `POST /orders`.
  final OrderLimits _limits;

  /// Works out the client address (never stored, logged or echoed).
  final ClientAddressResolver _addresses;

  /// The global ceiling on `POST /orders` (PS-23).
  final OrderCeiling _ceiling;

  /// The address table behind the per-client rate limit, the per-address
  /// unpaid static cap and the per-address stream backstop (PS-13).
  late final ClientTable _clients = ClientTable(
    maxEntries: _limits.maxTrackedClients,
    window: _limits.window,
    stillUnpaid: _isUnpaidStatic,
    now: _now,
  );

  /// Whether the order [id] is a `bank_transfer_static` order still in
  /// `awaiting_payment` (the per-address unpaid static count, PS-15).
  bool _isUnpaidStatic(String id) => _db.select(
    'SELECT 1 FROM orders WHERE id = ? AND status = ? AND payment_method = ?',
    [id, statusAwaitingPayment, paymentBankTransferStatic],
  ).isNotEmpty;

  /// Where customer order keys come from (never a seeded generator).
  final Random _random = Random.secure();

  /// Fan-out channel for live order updates. Every connected SSE client
  /// subscribes to this stream and gets a copy of each mutation.
  final StreamController<Map<String, dynamic>> _events =
      StreamController.broadcast();

  /// The shelf handler for the order and payment routes (`/orders...` and
  /// `/payment-info`), with CORS applied. Built on first use.
  /// Request logging is left to the caller (`bin/server.dart`).
  late final Handler handler = _buildHandler();

  /// The repeating expiry timer; null until [startExpirySweep] and after
  /// [close].
  Timer? _sweepTimer;

  /// Set by [close]; stops any sweep tick that is still pending.
  bool _closed = false;

  /// Starts the periodic expiry sweep (see [expireOverdue]). Safe to call
  /// twice. `bin/server.dart` calls it; [close] cancels it. It is not started
  /// by the constructor, so a test that never calls it leaves no timer behind.
  void startExpirySweep({Duration interval = expirySweepInterval}) {
    if (_closed || _sweepTimer != null) return;
    _sweepTimer = Timer.periodic(interval, (_) {
      if (_closed) return;
      try {
        expireOverdue();
      } on Object {
        // Never let one failed sweep kill the server; the next tick retries.
        stderr.writeln('expiry sweep failed');
      }
    });
  }

  /// Cancels the sweep timer and closes the event stream. Open SSE
  /// connections stop receiving events. The database stays open; its opener
  /// closes it.
  Future<void> close() {
    _closed = true;
    _sweepTimer?.cancel();
    _sweepTimer = null;
    return _events.close();
  }

  /// Cancels every `awaiting_payment` bank transfer order whose deadline is
  /// at or before the server clock, and publishes each on the stream.
  /// `paymentDueAt` is kept: it marks "cancelled by expiry" and starts the
  /// renew window. Returns how many orders were cancelled.
  int expireOverdue() {
    // Only the id and the deadline: the items are never decoded here, so one
    // malformed stored row can't stop the others from expiring.
    final rows = _db.select(
      'SELECT id, payment_due_at FROM orders WHERE status = ? '
      'AND payment_method = ?',
      [statusAwaitingPayment, paymentBankTransfer],
    );
    var count = 0;
    for (final row in rows) {
      final id = row['id'] as String;
      try {
        if (_cancelIfOverdue(id, row['payment_due_at'])) count++;
      } on Object {
        // Fixed message; the id is JSON-quoted so it can't forge a log line.
        stderr.writeln('expiry sweep: order ${jsonEncode(id)} failed');
      }
    }
    return count;
  }

  /// The conditional cancel behind both the sweep and the lazy check. [due]
  /// is the deadline as read; the write only matches that exact state. The
  /// write and its audit-log row (`via: expiry-sweep`, [Actor.system]) are
  /// one transaction (AL4); publishes the full order only when a row
  /// changed.
  bool _cancelIfOverdue(String id, Object? due) {
    final deadline = _parseDue(due);
    if (deadline == null || deadline.isAfter(_now())) return false;
    var changed = false;
    _atomically(() {
      _db.execute(
        'UPDATE orders SET status = ? WHERE id = ? AND status = ? '
        'AND payment_method = ? AND payment_due_at = ?',
        [statusCancelled, id, statusAwaitingPayment, paymentBankTransfer, due],
      );
      changed = _db.updatedRows > 0;
      if (!changed) return;
      _statusLog.record(
        orderId: id,
        fromStatus: statusAwaitingPayment,
        toStatus: statusCancelled,
        via: 'expiry-sweep',
        actor: Actor.system,
      );
    });
    if (!changed) return false;
    try {
      _events.add(_findOrder(id)!);
    } on Object {
      stderr.writeln('expiry sweep: order ${jsonEncode(id)} not published');
    }
    return true;
  }

  /// Lazy check at the start of a payment route: cancels this one order if
  /// it is an overdue `awaiting_payment` transfer order, like the sweep
  /// does. A failure here (most likely the audit log, AL4) never stops the
  /// route that called this — it is swallowed, the same way the periodic
  /// sweep already tolerates one order failing; the order is simply still
  /// `awaiting_payment` and will be tried again on the next tick or call.
  void _expireIfOverdue(String id) {
    final rows = _db.select(
      'SELECT payment_due_at FROM orders WHERE id = ? AND status = ? '
      'AND payment_method = ?',
      [id, statusAwaitingPayment, paymentBankTransfer],
    );
    if (rows.isEmpty) return;
    try {
      _cancelIfOverdue(id, rows.first['payment_due_at']);
    } on Object {
      stderr.writeln('expiry sweep: order ${jsonEncode(id)} failed');
    }
  }

  /// The deadline as an instant, or null when absent or unreadable.
  DateTime? _parseDue(Object? due) =>
      due is String ? DateTime.tryParse(due) : null;

  /// Cancelled by the expiry: a `bank_transfer` order that is `cancelled`
  /// and still has its deadline (a staff cancel clears it).
  bool _isExpired(Map<String, dynamic> o) =>
      o['status'] == statusCancelled &&
      o['paymentMethod'] == paymentBankTransfer &&
      o['paymentDueAt'] != null;

  /// Expired and still inside the customer's renew window.
  bool _inRenewWindow(Map<String, dynamic> o) {
    final due = _parseDue(o['paymentDueAt']);
    return _isExpired(o) &&
        due != null &&
        !_now().isAfter(due.add(renewWindow));
  }

  /// Either transfer method, old or no-amount.
  bool _isTransferMethod(Object? method) =>
      method == paymentBankTransfer || method == paymentBankTransferStatic;

  /// A transfer order (either method) still in `awaiting_payment`. The
  /// routes call [_expireIfOverdue] first, so an overdue old-style one is
  /// already cancelled; a `bank_transfer_static` order never expires (it has
  /// no `paymentDueAt`), so it is always "live" while in this status.
  bool _isLiveAwaiting(Map<String, dynamic> o) =>
      o['status'] == statusAwaitingPayment &&
      _isTransferMethod(o['paymentMethod']);

  /// Makes [order] a cash order in `awaiting_payment` (staff still have to
  /// confirm the cash, D13), conditional on the state it was read in. Null
  /// when no row matched (someone got there first) -- nothing is written, not
  /// even the log. The guard matches [order]'s own
  /// method (old or no-amount transfer), not a fixed one, so this one write
  /// serves both switch routes for either kind. `payment_finished_at` is not
  /// written: an unpaid or expired order has none, and only the later
  /// confirmation sets it. A live order keeps its status, but the switch is
  /// still logged (from and to both `awaiting_payment`). The write and its
  /// audit-log row ([via], [actor]) are one transaction (AL4); may throw (having
  /// rolled back) if the log insert itself fails.
  Map<String, dynamic>? _switchToCash(
    Map<String, dynamic> order, {
    required String via,
    required Actor actor,
  }) {
    final id = order['id'] as String;
    var changed = false;
    _atomically(() {
      _db.execute(
        'UPDATE orders SET payment_method = ?, payment_due_at = NULL, '
        'status = ? WHERE id = ? AND status = ? AND payment_method = ? '
        'AND payment_due_at IS ?',
        [
          paymentCash,
          statusAwaitingPayment,
          id,
          order['status'],
          order['paymentMethod'],
          order['paymentDueAt'],
        ],
      );
      changed = _db.updatedRows > 0;
      if (!changed) return;
      _statusLog.record(
        orderId: id,
        fromStatus: order['status'] as String,
        toStatus: statusAwaitingPayment,
        via: via,
        actor: actor,
      );
    });
    return changed ? _publish(id) : null;
  }

  /// Sends [id]'s current order to the stream and returns it. Call only
  /// right after a write already known to have changed a row.
  Map<String, dynamic> _publish(String id) {
    final updated = _findOrder(id)!;
    _events.add(updated);
    return updated;
  }

  /// Prices a validated `items` list from the menu (MENU-DB3, decisions
  /// PS-1 to PS-3): each line is looked up by `id` in `menu_items` and each
  /// topping by `id` in `toppings`. Returns the lines to store, with the
  /// menu's `name` and `price` in place of the client's (replaced silently)
  /// and `quantity`, line order and topping order as sent; or a 409 text for
  /// the first mismatch. The texts are fixed and never echo an id.
  ///
  /// Synchronous on purpose: the caller inserts right after, with no `await`
  /// in between, so one order never mixes two versions of the menu.
  ({List<Map<String, Object?>>? items, String? conflict}) _priceFromMenu(
    List items,
  ) {
    final menuRows = <String, Row?>{};
    final toppingRows = <String, Row?>{};
    final priced = <Map<String, Object?>>[];
    for (final item in items.cast<Map<String, dynamic>>()) {
      final id = item['id'] as String;
      final row = menuRows.putIfAbsent(
        id,
        () => _db.select(
          'SELECT name, price, category, allow_toppings, available '
          'FROM menu_items WHERE id = ?',
          [id],
        ).firstOrNull,
      );
      if (row == null) return (items: null, conflict: menuConflictUnknownItem);
      if (row['available'] != 1) {
        return (items: null, conflict: menuConflictSoldOut);
      }
      final sentToppings = item['toppings'] as List?;
      // The same rule as `allowToppings` in `GET /menu`: only a food whose
      // switch is on takes toppings.
      final takesToppings =
          row['category'] == 'food' && row['allow_toppings'] == 1;
      if (sentToppings != null && sentToppings.isNotEmpty && !takesToppings) {
        return (items: null, conflict: menuConflictNoToppings);
      }
      final line = <String, Object?>{
        'id': id,
        'name': row['name'],
        'quantity': item['quantity'],
        'price': _wholeIfPossible(row['price'] as num),
      };
      if (sentToppings != null) {
        final toppings = <Map<String, Object?>>[];
        for (final topping in sentToppings.cast<Map<String, dynamic>>()) {
          final toppingId = topping['id'] as String;
          final toppingRow = toppingRows.putIfAbsent(
            toppingId,
            () => _db.select('SELECT name, price FROM toppings WHERE id = ?', [
              toppingId,
            ]).firstOrNull,
          );
          if (toppingRow == null) {
            return (items: null, conflict: menuConflictUnknownTopping);
          }
          toppings.add({
            'id': toppingId,
            'name': toppingRow['name'],
            'price': _wholeIfPossible(toppingRow['price'] as num),
          });
        }
        line['toppings'] = toppings;
      }
      priced.add(line);
    }
    return (items: priced, conflict: null);
  }

  /// Runs [body] (an order's own `UPDATE`/`INSERT` and, on a match, its
  /// audit-log row) inside one transaction (AL4): either both happen or
  /// neither does. If [body] throws, the transaction is rolled back and the
  /// exception rethrown, for the caller to turn into [_logFailed].
  void _atomically(void Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// The fixed 500 for a transaction that failed (almost always the
  /// audit-log insert, AL4): nothing was changed, the order keeps its old
  /// state. No request or order data in the body.
  Response _logFailed() => Response.internalServerError(
    body: 'Could not record the change; nothing was changed',
  );

  /// The actor behind a staff-gated request already let through by
  /// [StaffGate.checkRequest]: a session (with its device label, for the
  /// audit log) or the password headers.
  Actor _staffActor(
    ({Response? denied, String? sessionId, String? label}) gated,
  ) => gated.sessionId != null
      ? Actor.staffSession(gated.sessionId!, gated.label)
      : Actor.staffPassword;

  /// Whether [req]'s `X-Order-Key` opens the order [id]: the SHA-256 of the
  /// sent key equals the stored hash, compared with [constantTimeEquals].
  /// False for a missing, repeated or malformed header, a wrong key, an
  /// unknown id, or an order stored without a key (before schema step 13).
  /// Reads only the hash column, so it can run before anything else about
  /// the order is looked at; the callers answer the same 404 as an unknown
  /// id (PS-7, PS-8).
  bool _keyOpens(Request req, String id) {
    final key = orderKeyOf(req);
    if (key == null) return false;
    final rows = _db.select(
      'SELECT customer_key_hash FROM orders WHERE id = ?',
      [id],
    );
    if (rows.isEmpty) return false;
    final stored = rows.first['customer_key_hash'];
    if (stored is! String) return false;
    return constantTimeEquals(hashOrderKey(key), stored);
  }

  /// The 404 of an unknown id, also used for a missing or wrong order key.
  Response _orderNotFound() => Response.notFound('Order not found');

  /// The shared 409 reply of the payment routes (fixed text, no request data).
  Response _conflict() =>
      Response(409, body: 'The order is not in a state that allows this');

  /// The 503 of a new no-amount transfer order, and of a staff switch to
  /// one, while the static QR isn't usable ([_staticQrReady]).
  Response _staticQrNotSetUp() =>
      Response(503, body: 'Static QR transfer is not set up');

  /// Whether the stored [order] has a total above 0, so it can be paid by
  /// transfer. False too for a malformed stored order.
  bool _hasPayableTotal(Map<String, dynamic> order) {
    try {
      return _orderTotal(order['items'] as List) > 0;
    } on Object {
      return false;
    }
  }

  /// Shared body of the two switch-to-cash routes: 200 the order now in cash and
  /// `awaiting_payment`, 404 unknown id, 409 not allowed, 500 if the audit-log
  /// write fails (AL4; the order keeps its old state). A live
  /// `awaiting_payment` order always qualifies; an expired one only for
  /// [staff] (no time limit) or, for the customer, inside the renew window.
  /// Nothing here awaits, so no other request runs between the read and the
  /// write.
  Response _switchRoute(
    String id, {
    required bool staff,
    required Actor actor,
  }) {
    _expireIfOverdue(id);
    final order = _findOrder(id);
    if (order == null) return Response.notFound('Order not found');
    final allowed =
        _isLiveAwaiting(order) ||
        (staff ? _isExpired(order) : _inRenewWindow(order));
    if (!allowed) return _conflict();
    final Map<String, dynamic>? updated;
    try {
      updated = _switchToCash(
        order,
        via: staff ? 'staff-switch-to-cash' : 'switch-to-cash',
        actor: actor,
      );
    } on Object {
      return _logFailed();
    }
    return updated == null ? _conflict() : _json(updated);
  }

  /// The rest of `POST /orders` after the limits let it through (see the
  /// route): the body read (the only `await`, with the deadline
  /// [OrderLimits.bodyReadTimeout]: 400 "Request body took too long", an
  /// invalid body as the contract allows; no new status code), then everything else in one
  /// synchronous step up to and including the `INSERT`, so the ceiling's
  /// second check, the menu lookup and the insert see the same state.
  /// [client] is the caller's address-table bucket (for the per-address
  /// unpaid static cap); [slot] is committed only when the order is stored.
  /// [countedAt] is when the attempt was counted on [client], so a 429 from
  /// the ceiling's second check can take it back.
  Future<Response> _createOrder(
    Request req,
    ClientBucket client,
    CeilingSlot slot,
    DateTime countedAt,
  ) async {
    final Map<String, dynamic>? read;
    try {
      read = await _readJsonObject(req).timeout(_limits.bodyReadTimeout);
    } on TimeoutException {
      return Response.badRequest(body: bodyTooSlowMessage);
    }
    final body = read;
    if (body == null) return _badRequest();

    final problem = _orderProblem(body);
    if (problem != null) return Response.badRequest(body: problem);
    final method = body['paymentMethod'] ?? paymentCash;
    // MENU-DB3: names and prices come from the menu, never the client.
    // Everything from here to the insert is synchronous (no `await`), so
    // a racing menu edit can't split one order between two prices: the
    // lookup and the insert see the same menu.
    final priced = _priceFromMenu(body['items'] as List);
    if (priced.conflict != null) return Response(409, body: priced.conflict);
    final items = priced.items!;
    // The total above 0 for a transfer order, from the menu prices.
    if ((method == paymentBankTransfer ||
            method == paymentBankTransferStatic) &&
        _orderTotal(items) <= 0) {
      return Response.badRequest(
        body: 'a transfer order must have a total above 0',
      );
    }
    // After the shape 400, the menu 409 and the total 400: first the
    // suspension (old transfer only), then the "not set up" answers. Fixed
    // texts; nothing from the request.
    if (method == paymentBankTransfer) {
      if (_bankTransferSuspended) {
        return Response(503, body: 'Bank transfer is suspended');
      }
      if (!_settings.transferEnabled) {
        return Response(503, body: 'Bank transfer is not set up');
      }
    }
    if (method == paymentBankTransferStatic && !_staticQrReady) {
      return _staticQrNotSetUp();
    }
    // The unpaid static cap (PS-15), after "not set up" and before the
    // duplicate id: in total (the database) and per client address (the ids
    // this bucket placed that are still unpaid). Cash is never refused here.
    if (method == paymentBankTransferStatic && _unpaidStaticFull(client)) {
      return Response(503, body: tooManyUnpaidStaticMessage);
    }
    if (_findOrder(body['id'] as String) != null) {
      return Response(409, body: 'An order with this id already exists');
    }
    final count = _db.select('SELECT COUNT(*) AS n FROM orders').first['n'];
    if ((count as int) >= maxStoredOrders) {
      return Response(503, body: 'Order storage is full');
    }
    // Always `?` placeholders: request data is never pasted into SQL text.
    // The server sets the deadline from its own clock; a client can't.
    // The no-amount transfer has no deadline: `paymentDueAt` stays null.
    final dueAt = method == paymentBankTransfer ? _deadline() : null;
    final id = body['id'] as String;
    final status = body['status'] as String;
    // The customer order key: returned once, in this reply; only its hash
    // is stored (PS-4, PS-5).
    final key = newOrderKey(_random);
    // The global ceiling again (PS-23), in the same synchronous step as the
    // INSERT: no `await` between this check and the write.
    final storedAt = _now();
    final wait = slot.recheck(storedAt);
    if (wait != null) {
      // A 429 is never counted: take back this request's attempt.
      client.uncountAttempt(countedAt);
      return _tooManyOrders(wait);
    }
    try {
      _atomically(() {
        _db.execute(
          'INSERT INTO orders (id, customer_name, status, placed_at, '
          'items_json, payment_method, payment_due_at, customer_key_hash) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            id,
            body['customerName'],
            status,
            body['placedAt'],
            jsonEncode(items),
            method,
            dueAt,
            hashOrderKey(key),
          ],
        );
        _statusLog.record(
          orderId: id,
          fromStatus: null,
          toStatus: status,
          via: 'create',
          actor: Actor.customer,
        );
      });
    } on Object {
      // Tell a genuine log-insert failure (rolled back; nothing exists at
      // [id]) apart from the rare race this guarded-then-insert shape
      // always had: two near-simultaneous POSTs with the same id can both
      // pass the 409 check above and both reach this INSERT. The loser's
      // insert also rolls back on the id's UNIQUE violation, but [id] now
      // exists (the winner's row), so re-reading tells them apart without
      // parsing the exception.
      return _findOrder(id) != null
          ? Response(409, body: 'An order with this id already exists')
          : _logFailed();
    }
    // Stored: the reservation becomes this order's slot for the window, and
    // a static order counts toward its address's unpaid static cap.
    slot.commit(storedAt);
    if (method == paymentBankTransferStatic) client.addStaticOrder(id);
    // The reply is a copy of the published order plus the key: the map
    // sent to the streams never holds it. Never cached (it holds a secret).
    return _noStoreJson({..._publish(id), 'customerKey': key});
  }

  /// Whether a new `bank_transfer_static` order from [client] is over the
  /// unpaid static cap (PS-15): [OrderLimits.unpaidStaticTotal] stored in
  /// total, or [OrderLimits.unpaidStaticPerClient] for this address.
  bool _unpaidStaticFull(ClientBucket client) {
    final total =
        _db.select(
              'SELECT COUNT(*) AS n FROM orders WHERE status = ? AND payment_method = ?',
              [statusAwaitingPayment, paymentBankTransferStatic],
            ).first['n']
            as int;
    return total >= _limits.unpaidStaticTotal ||
        client.unpaidStatic(_isUnpaidStatic) >= _limits.unpaidStaticPerClient;
  }

  /// The 429 of the rate limit and the ceiling: fixed text, `Retry-After`
  /// in whole seconds (at least 1). Nothing about the caller.
  Response _tooManyOrders(Duration wait) => Response(
    429,
    body: tooManyOrdersMessage,
    headers: {'Retry-After': retryAfterSeconds(wait)},
  );

  /// Creates the router with every route below and wraps it with CORS.
  /// Routes are registered here, in the order they are matched.
  Handler _buildHandler() {
    final router = Router();

    // GET /orders/export (staff only): one month of orders as a CSV file for
    // Excel, or with `report=summary|detail` an xlsx report of the finished
    // orders. Checked in this order: staff ID and password (403 staff routes
    // disabled, 401 wrong, 429 locked), `month` = YYYY-MM (400), `report`
    // (400 for anything but absent, `summary` or `detail`; the old `format`
    // parameter is refused too), the summary report being set up (503), and
    // only then is anything read. A stored order that can't be read gives 500
    // with a fixed message. 200 = the file. Reads only; the file holds
    // customer names, so it is never cached and its content never logged.
    router.get('/orders/export', (Request req) {
      // Password headers only: a session is never enough here.
      final denied = _gate.checkPassword(req);
      if (denied != null) return denied;

      final String? month;
      try {
        month = req.url.queryParameters['month'];
      } on ArgumentError {
        // A broken `%` escape in the query.
        return Response.badRequest(body: 'month must be YYYY-MM');
      } on FormatException {
        return Response.badRequest(body: 'month must be YYYY-MM');
      }
      if (month == null || !isValidMonth(month)) {
        return Response.badRequest(body: 'month must be YYYY-MM');
      }

      // `report`: absent = the CSV; `summary` / `detail` = an xlsx report.
      // Anything else (empty, repeated, other names) is refused.
      final String? report;
      try {
        // The first draft of this route used `format=xlsx`; it is refused,
        // not silently answered with a CSV.
        if (req.url.queryParametersAll.containsKey('format')) {
          return Response.badRequest(body: 'report must be summary or detail');
        }
        final all = req.url.queryParametersAll['report'];
        if (all == null) {
          report = null;
        } else if (all.length == 1 &&
            (all.first == 'summary' || all.first == 'detail')) {
          report = all.first;
        } else {
          return Response.badRequest(body: 'report must be summary or detail');
        }
      } on ArgumentError {
        return Response.badRequest(body: 'report must be summary or detail');
      } on FormatException {
        return Response.badRequest(body: 'report must be summary or detail');
      }
      if (report == 'summary' && !_settings.reportEnabled) {
        return Response(503, body: 'The summary report is not set up');
      }

      // Only this month's rows; `placed_at` starts with "YYYY-MM-".
      final rows = _db.select(
        'SELECT * FROM orders WHERE substr(placed_at, 1, 8) = ? '
        'ORDER BY rowid',
        ['$month-'],
      );
      final lines = <List<Object>>[];
      final orders = <Map<String, dynamic>>[];
      for (final row in rows) {
        try {
          orders.add(_orderFromRow(row));
        } on FormatException {
          return _exportFailed(row['id']);
        } on TypeError {
          return _exportFailed(row['id']);
        }
      }
      if (report != null) {
        final finished = <ReportOrder>[];
        for (final order in ordersInMonth(orders, month)) {
          try {
            finished.addAll(finishedOrders([order], month));
          } on TypeError {
            return _exportFailed(order['id']);
          }
        }
        final List<int> bytes;
        final String fileName;
        if (report == 'summary') {
          bytes = buildSummaryReport(
            shop: _settings,
            month: month,
            days: dailyTotals(finished, month),
          );
          fileName = 'bao-cao-tong-hop-$month.xlsx';
        } else {
          bytes = buildDetailReport(
            month: month,
            days: daysWithOrders(finished, month),
          );
          fileName = 'chi-tiet-$month.xlsx';
        }
        return Response.ok(
          bytes,
          headers: {
            'content-type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            // Fixed prefix plus the validated month: plain ASCII.
            'content-disposition': 'attachment; filename="$fileName"',
            'cache-control': 'no-store',
          },
        );
      }
      for (final order in ordersInMonth(orders, month)) {
        try {
          lines.addAll(exportRows([order]));
        } on TypeError {
          return _exportFailed(order['id']);
        }
      }
      return Response.ok(
        csvBytes(lines),
        headers: {
          'content-type': 'text/csv; charset=utf-8',
          // Built only from the validated month.
          'content-disposition': 'attachment; filename="orders-$month.csv"',
          'cache-control': 'no-store',
        },
      );
    });

    // GET /orders (staff session only, PS-10): 401 / 403 from
    // [StaffGate.checkSessionOnly] first, never 429; the password headers are
    // ignored. Then 200 with the newest orders first. Newest first = most
    // recently inserted first. `rowid` grows with every insert; `placed_at` is client-supplied, so it isn't used for ordering.
    // Only the newest [maxOrdersReturned]: the response stays small however
    // many orders pile up.
    router.get('/orders', (Request req) {
      final denied = _gate.checkSessionOnly(req);
      if (denied != null) return denied;
      final rows = _db.select(
        'SELECT * FROM orders ORDER BY rowid DESC LIMIT ?',
        [maxOrdersReturned],
      );
      return _json(rows.map(_orderFromRow).toList());
    });

    // POST /orders: place a new order. Answers 200 with the stored order
    // (menu names and prices, `paymentMethod`, `paymentDueAt` and a null
    // `paymentFinishedAt`) plus its `customerKey`, `Cache-Control: no-store`, 400 for a
    // body that is not a JSON object or breaks the rules in [_orderProblem],
    // 409 for a menu mismatch (see [_priceFromMenu]), 400 for a transfer
    // order whose menu total is 0, 503 for a bank transfer that is suspended
    // or not set up, 503 "Too many unpaid transfer orders" (the unpaid
    // static cap), 409 for a duplicate id, 503 when [maxStoredOrders] are
    // stored, 429 when the ceiling's second check refuses (its attempt is
    // taken back), 400 "Request body took too long" when the body doesn't
    // arrive within the deadline. The stored order is sent to the
    // stream.
    // The client still assigns the id (a millisecond timestamp). We only
    // refuse duplicates; generating ids server-side is a later contract change.
    //
    // Before the body is read: the per-client rate limit and the global
    // ceiling (429 with `Retry-After`, not counted). A request that passes
    // counts toward its address's limit and reserves a ceiling slot, which
    // is given back exactly once (the `finally`) unless the order is stored.
    router.post('/orders', (Request req) async {
      final now = _now();
      final client = _clients.bucketFor(_addresses.bucketKeyOf(req), now);
      final wait =
          client.waitFor(_limits.ordersPerClient, _limits.window, now) ??
          _ceiling.refusal(now);
      if (wait != null) return _tooManyOrders(wait);
      client.countAttempt(now);
      final slot = _ceiling.reserve();
      try {
        return await _createOrder(req, client, slot, now);
      } finally {
        slot.release();
      }
    });

    // PATCH /orders/{id} (staff only): change the status. The staff check
    // comes first, before the body is read and before the lookup (401 / 403 /
    // 429). Then 400 when `status` is missing or not a known status (or the
    // body is not a JSON object), 404 unknown id, 409 by the rules below, 200
    // the updated order. A changed order is sent to the stream.
    // Only `status` can change (a change also clears `paymentDueAt` and sets
    // or clears `paymentFinishedAt`, see [_finishedAtSql]); any other field in
    // the body is ignored, and the payment method is never touched.
    router.patch('/orders/<id>', (Request req, String id) async {
      final gated = _gate.checkRequest(req);
      if (gated.denied != null) return gated.denied!;
      final body = await _readJsonObject(req);
      if (body == null) return _badRequest();
      final status = body['status'];
      if (status is! String || !orderStatuses.contains(status)) {
        return Response.badRequest(body: 'status must be a known order status');
      }
      final current = _findOrder(id);
      if (current == null) return Response.notFound('Order not found');
      final from = current['status'] as String;
      final method = current['paymentMethod'];
      final isOldTransfer = method == paymentBankTransfer;
      final isAnyTransfer = _isTransferMethod(method);

      // Same status: nothing changes (and nothing is logged, AL3), and this
      // wins over the rules below. One exception: cancelled -> cancelled on
      // an order that still has its deadline (cancelled by the expiry) is a
      // real staff cancel that ends the customer's renew / switch-to-cash
      // window by clearing it -- that write is not a status change either,
      // so it is not logged.
      if (status == from) {
        if (from == statusCancelled && current['paymentDueAt'] != null) {
          _db.execute(
            'UPDATE orders SET payment_due_at = NULL '
            'WHERE id = ? AND status = ?',
            [id, statusCancelled],
          );
          if (_db.updatedRows == 0) return _conflict();
          return _json(_publish(id));
        }
        return _json(current);
      }
      // A cancelled order of any kind is final.
      if (from == statusCancelled) {
        return Response(
          409,
          body: isAnyTransfer
              ? 'Use the payment routes'
              : "A cancelled order can't be changed",
        );
      }
      // `paid` is a legal target for every payment method, cash included
      // (owner decision D14), from any non-cancelled status.
      // `awaiting_payment`: the old bank_transfer method is reached only
      // through POST or the payment routes, never by PATCH. A cash order
      // may be put there by staff (stays cash); `bank_transfer_static` may
      // too, from any non-cancelled status (including back from `paid`,
      // `preparing` or `finished` — owner decided staff are trusted here).
      if (status == statusAwaitingPayment && isOldTransfer) {
        return Response(409, body: 'Use the payment routes');
      }
      // One guarded write: only if the status is still the one just read. A
      // change always clears the deadline; the method is never written. The
      // write and its audit-log row (`via: patch`) are one transaction
      // (AL4).
      var changed = false;
      try {
        _atomically(() {
          _db.execute(
            'UPDATE orders SET status = ?, payment_due_at = NULL, '
            '$_finishedAtSql WHERE id = ? AND status = ?',
            [status, ..._finishedAtArgs(status), id, from],
          );
          changed = _db.updatedRows > 0;
          if (!changed) return;
          _statusLog.record(
            orderId: id,
            fromStatus: from,
            toStatus: status,
            via: 'patch',
            actor: _staffActor(gated),
          );
        });
      } on Object {
        return _logFailed();
      }
      if (!changed) return _conflict();
      return _json(_publish(id));
    });

    // POST /orders/{id}/switch-to-cash (customer, the order's key in
    // `X-Order-Key`): switch an unpaid, or expired within 15 minutes of its
    // deadline, transfer order to cash. 200 the order, 404 unknown id or a
    // missing or wrong key (checked first, before the lazy expiry check),
    // 409 any other state.
    router.post('/orders/<id>/switch-to-cash', (Request req, String id) {
      if (!_keyOpens(req, id)) return _orderNotFound();
      return _switchRoute(id, staff: false, actor: Actor.customer);
    });

    // POST /orders/{id}/staff-switch-to-cash (staff only): like the customer
    // switch but an expired order has no time limit. 200, 401 / 403 / 429
    // from the staff check (made before any lookup), 404, 409.
    router.post('/orders/<id>/staff-switch-to-cash', (Request req, String id) {
      final gated = _gate.checkRequest(req);
      if (gated.denied != null) return gated.denied!;
      return _switchRoute(id, staff: true, actor: _staffActor(gated));
    });

    // POST /orders/{id}/staff-switch-to-static-transfer (staff only, no
    // body): an unpaid cash order becomes a no-amount transfer order (owner
    // decision D15). Only the method changes: the status stays
    // `awaiting_payment` and both times stay null. 200 the order, 401 / 403 /
    // 429 from the staff check (made before any lookup), 404, 409 any other
    // state or a total that isn't above 0, 503 static QR not set up, 500 if
    // the audit-log write fails (AL4; the order stays cash). The unpaid static
    // cap is not checked: staff are trusted (D16). Nothing here awaits, so no
    // other request runs between the read and the write.
    router.post('/orders/<id>/staff-switch-to-static-transfer', (
      Request req,
      String id,
    ) {
      final gated = _gate.checkRequest(req);
      if (gated.denied != null) return gated.denied!;
      final order = _findOrder(id);
      if (order == null) return _orderNotFound();
      if (order['paymentMethod'] != paymentCash ||
          order['status'] != statusAwaitingPayment ||
          order['paymentDueAt'] != null ||
          !_hasPayableTotal(order)) {
        return _conflict();
      }
      if (!_staticQrReady) return _staticQrNotSetUp();
      var changed = false;
      try {
        _atomically(() {
          _db.execute(
            'UPDATE orders SET payment_method = ? WHERE id = ? '
            'AND status = ? AND payment_method = ? AND payment_due_at IS NULL',
            [paymentBankTransferStatic, id, statusAwaitingPayment, paymentCash],
          );
          changed = _db.updatedRows > 0;
          if (!changed) return;
          _statusLog.record(
            orderId: id,
            fromStatus: statusAwaitingPayment,
            toStatus: statusAwaitingPayment,
            via: 'staff-switch-to-static-transfer',
            actor: _staffActor(gated),
          );
        });
      } on Object {
        return _logFailed();
      }
      if (!changed) return _conflict();
      return _json(_publish(id));
    });

    // POST /orders/{id}/renew-payment (customer, the order's key in
    // `X-Order-Key`, checked first): a fresh
    // 5-minute deadline for an order that expired within the last 15 minutes;
    // it goes back to `awaiting_payment` and stays a transfer order. 200 the
    // order, 404 (unknown id, missing or wrong key), 409 not renewable (or someone else changed it first; a
    // `bank_transfer_static` order is always "not renewable" since it has no
    // deadline to renew and `_isExpired` never matches it), 503 bank
    // transfer not set up, 500 if the audit-log write fails (AL4; the order
    // keeps its old state).
    router.post('/orders/<id>/renew-payment', (Request req, String id) {
      if (!_keyOpens(req, id)) return _orderNotFound();
      _expireIfOverdue(id);
      final order = _findOrder(id);
      if (order == null) return Response.notFound('Order not found');
      if (!_inRenewWindow(order)) return _conflict();
      if (!_settings.transferEnabled) {
        return Response(503, body: 'Bank transfer is not set up');
      }
      var changed = false;
      try {
        _atomically(() {
          _db.execute(
            'UPDATE orders SET status = ?, payment_due_at = ? WHERE id = ? '
            'AND status = ? AND payment_method = ? AND payment_due_at = ?',
            [
              statusAwaitingPayment,
              _deadline(),
              id,
              statusCancelled,
              paymentBankTransfer,
              order['paymentDueAt'],
            ],
          );
          changed = _db.updatedRows > 0;
          if (!changed) return;
          _statusLog.record(
            orderId: id,
            fromStatus: statusCancelled,
            toStatus: statusAwaitingPayment,
            via: 'renew-payment',
            actor: Actor.customer,
          );
        });
      } on Object {
        return _logFailed();
      }
      if (!changed) return _conflict();
      return _json(_publish(id));
    });

    // POST /orders/{id}/confirm-payment (staff only): the money arrived, so a
    // live `awaiting_payment` transfer order is confirmed: the old
    // `bank_transfer` becomes `preparing`, `bank_transfer_static` becomes
    // `paid`, both with `paymentFinishedAt` set (no deadline to lose either
    // way; it never depends on `STATIC_QR_IMAGE` being set up). 200 the order, 401 / 403 / 429 from
    // the staff check, 404, 409 otherwise, 500 if the audit-log write fails
    // (AL4; the order keeps its old state). A cancelled (expired) order is
    // refused.
    router.post('/orders/<id>/confirm-payment', (Request req, String id) {
      final gated = _gate.checkRequest(req);
      if (gated.denied != null) return gated.denied!;
      _expireIfOverdue(id);
      final order = _findOrder(id);
      if (order == null) return Response.notFound('Order not found');
      if (!_isLiveAwaiting(order)) return _conflict();
      final method = order['paymentMethod'];
      final newStatus = method == paymentBankTransferStatic
          ? statusPaid
          : 'preparing';
      var changed = false;
      try {
        _atomically(() {
          _db.execute(
            'UPDATE orders SET status = ?, payment_due_at = NULL, '
            '$_finishedAtSql WHERE id = ? AND status = ? '
            'AND payment_method = ? AND payment_due_at IS ?',
            [
              newStatus,
              ..._finishedAtArgs(newStatus),
              id,
              statusAwaitingPayment,
              method,
              order['paymentDueAt'],
            ],
          );
          changed = _db.updatedRows > 0;
          if (!changed) return;
          _statusLog.record(
            orderId: id,
            fromStatus: statusAwaitingPayment,
            toStatus: newStatus,
            via: 'confirm-payment',
            actor: _staffActor(gated),
          );
        });
      } on Object {
        return _logFailed();
      }
      if (!changed) return _conflict();
      return _json(_publish(id));
    });

    // GET /payment-info (public): 200 with whether bank transfer is set up
    // and, when it is, which account to show next to the QR. Never cached.
    // Values come from ShopSettings only; nothing from the request.
    router.get('/payment-info', (Request req) {
      final s = _settings;
      return _noStoreJson({
        'transferEnabled': s.transferEnabled,
        if (s.transferEnabled) ...{
          'bankName': s.bankName,
          'accountNumber': s.bankAccount,
          'accountName': s.bankAccountName,
        },
        // The picture's file name, only while it is set up (file checked now).
        // Independent of the BANK_* values.
        if (_staticQrReady) 'staticQrImage': s.staticQrImage,
      });
    });

    // GET /orders/{id}/payment-qr (customer, the order's key in
    // `X-Order-Key`, checked first): the QR text for a live old-style
    // `bank_transfer` order. 200 `{payload, amount, reference, dueAt, bank
    // details}` (never cached), 404 unknown id or a missing or wrong key,
    // 409 not payable (not a live
    // `awaiting_payment` transfer order, past its deadline, or a total that
    // isn't whole VND above 0 — this also covers every `bank_transfer_static`
    // order, which has no `paymentDueAt` so `due == null` always, and whose
    // QR is the picture named by `staticQrImage` instead), 503 bank transfer
    // not set up, 500 a stored order is malformed. The amount is computed
    // from the stored items only, so it equals what the restaurant sees (also
    // after a renewal); the request carries nothing else but the key.
    router.get('/orders/<id>/payment-qr', (Request req, String id) {
      if (!_keyOpens(req, id)) return _orderNotFound();
      // This GET can write: the lazy expiry cancels an already-overdue order,
      // the same as the sweep does.
      _expireIfOverdue(id);
      final Map<String, dynamic>? order;
      try {
        order = _findOrder(id);
      } on FormatException {
        return _qrFailed(id);
      } on TypeError {
        return _qrFailed(id);
      }
      if (order == null) return Response.notFound('Order not found');
      final due = _parseDue(order['paymentDueAt']);
      if (!_isLiveAwaiting(order) || due == null || !due.isAfter(_now())) {
        return _conflict();
      }
      if (!_settings.transferEnabled) {
        return Response(503, body: 'Bank transfer is not set up');
      }
      final num total;
      try {
        total = _orderTotal(order['items'] as List);
      } on Object {
        // Any corrupt stored item (not a map, text price ...): fixed 500.
        return _qrFailed(id);
      }
      // A QR needs whole VND above 0 (POST only checks above 0).
      if (!total.isFinite || total <= 0 || total != total.truncate()) {
        return _conflict();
      }
      final amount = total.toInt();
      final reference = transferReference(id);
      return _noStoreJson({
        'payload': vietQrPayload(
          bin: _settings.bankBin!,
          account: _settings.bankAccount!,
          amount: amount,
          reference: reference,
        ),
        'amount': amount,
        'reference': reference,
        'dueAt': order['paymentDueAt'],
        'bankName': _settings.bankName,
        'accountNumber': _settings.bankAccount,
        'accountName': _settings.bankAccountName,
      });
    });

    // GET /orders/stream (staff session only, PS-10): the session is checked
    // before the hijack, so a refusal is a normal 401 / 403 (never 429; the
    // password headers are ignored). Then 200 `text/event-stream`, one
    // `data:` line with an Order JSON per change (never a customer key),
    // first a `: connected` line, then a ping line every 30 seconds. The
    // session is checked again at each event and each ping; once it is no
    // longer live (logged out, expired) the server closes the connection
    // (PS-11). The token stays in this closure; it is never written out.
    // See [_serveSse] for why the socket is hijacked. There is no GET
    // `/orders/<id>` route, so `stream` can never be read as an order id.
    router.get('/orders/stream', (Request req) {
      final denied = _gate.checkSessionOnly(req);
      if (denied != null) return denied;
      final token = req.headers[staffSessionHeader];
      return _serveSse(
        req,
        _events.stream,
        stillAllowed: () => _gate.isLiveSession(token),
      );
    });

    // GET /my-orders (customer, `X-Order-Keys`): the orders whose customer
    // key is listed, newest first, never cached. Unknown keys are skipped; no
    // match at all is a 200 with an empty list (the app needs it to drop dead
    // keys). 400 for a bad header (fixed text). The replies never carry a key
    // or its hash ([_orderFromRow] doesn't read the column). Writes nothing.
    router.get('/my-orders', (Request req) {
      final keys = orderKeysOf(req);
      if (keys == null) return Response.badRequest(body: badOrderKeysMessage);
      final rows = _rowsForKeys(keys);
      return _noStoreJson(rows.map(_orderFromRow).toList());
    });

    // GET /my-orders/stream (customer, `X-Order-Keys`): SSE like
    // `/orders/stream`, but only the events of the matched orders (resolved
    // once, at connect). Checked before the hijack, each refusal a normal
    // response: the header (400), then whether any key matches a stored
    // order (404, the same text as the per-order routes), then the caps
    // (503, see [CustomerStreamSlots]). The slot is given back exactly once
    // when the stream closes, however it closes.
    router.get('/my-orders/stream', (Request req) {
      final keys = orderKeysOf(req);
      if (keys == null) return Response.badRequest(body: badOrderKeysMessage);
      final ids = {
        for (final row in _rowsForKeys(keys, idsOnly: true))
          row['id'] as String,
      };
      if (ids.isEmpty) return _orderNotFound();
      // The per-address backstop counts on the address table's bucket (or
      // the shared overflow bucket), next to the per-order and total caps.
      final client = _clients.bucketFor(_addresses.bucketKeyOf(req), _now());
      final slot = _streamSlots.tryOpen(ids, client: client);
      if (slot == null) return Response(503, body: 'Too many open streams');
      try {
        return _serveSse(
          req,
          _events.stream.where((event) => ids.contains(event['id'])),
          onClose: slot.release,
        );
      } on HijackException {
        rethrow;
      } catch (_) {
        // The request could not be hijacked: no stream, so no slot.
        slot.release();
        rethrow;
      }
    });

    return const Pipeline()
        .addMiddleware(corsHeaders())
        .addHandler(router.call);
  }

  /// The stored orders whose `customer_key_hash` is the hash of one of
  /// [keys], newest first (`rowid` DESC). Always `?` placeholders. With
  /// [idsOnly] only the `id` column is read.
  ResultSet _rowsForKeys(List<String> keys, {bool idsOnly = false}) =>
      _db.select(
        'SELECT ${idsOnly ? 'id' : '*'} FROM orders WHERE customer_key_hash '
        'IN (${List.filled(keys.length, '?').join(', ')}) ORDER BY rowid DESC',
        [for (final key in keys) hashOrderKey(key)],
      );

  /// Serves [events] as Server-Sent Events on [req]'s hijacked socket: the
  /// response head, a `: connected` line, one `data:` line per event and a
  /// `: ping` line every [_ssePingInterval] (30 seconds in the server).
  /// [onClose] runs once when the stream ends: the socket closes from either
  /// side, or [stillAllowed] says no.
  ///
  /// [stillAllowed] (the staff stream's session check, PS-11) is asked
  /// before each event and each ping is written; when it returns false (or
  /// throws: fail closed) nothing more is written and the server closes the
  /// connection. Without it the stream runs until the client leaves.
  ///
  /// SSE via request.hijack:
  ///
  /// The obvious approach — `Response.ok(controller.stream, headers: ...)` —
  /// flushed headers but silently swallowed the body in our shelf setup. No
  /// bytes ever reached the client, with or without Caddy in front.
  ///
  /// Hijacking gives us the raw socket. We write the HTTP response ourselves
  /// and push `data: ...\n\n` chunks straight to the sink. Downside: hijacked
  /// responses skip shelf middleware (CORS, logging), so we embed the CORS
  /// header inline. Logging just records the GET and a trivial duration;
  /// open-connection time is not tracked.
  Never _serveSse(
    Request req,
    Stream<Map<String, dynamic>> events, {
    void Function()? onClose,
    bool Function()? stillAllowed,
  }) {
    req.hijack((channel) {
      final sink = channel.sink;

      sink.add(
        utf8.encode(
          'HTTP/1.1 200 OK\r\n'
          'Content-Type: text/event-stream\r\n'
          'Cache-Control: no-cache\r\n'
          'Connection: keep-alive\r\n'
          'X-Accel-Buffering: no\r\n'
          'Access-Control-Allow-Origin: *\r\n'
          '\r\n',
        ),
      );
      // Initial comment line so the client knows the stream is open even
      // when no orders exist yet.
      sink.add(utf8.encode(': connected\n\n'));

      StreamSubscription<Map<String, dynamic>>? sub;
      Timer? pingTimer;
      var ended = false;

      // Ends the stream once, whoever ends it: cancels the listener and the
      // ping, closes the socket and runs [onClose].
      void end() {
        if (ended) return;
        ended = true;
        sub?.cancel();
        pingTimer?.cancel();
        sink.close();
        onClose?.call();
      }

      // Whether the stream may still write; ends it when not.
      bool allowed() {
        if (ended) return false;
        if (stillAllowed == null) return true;
        bool ok;
        try {
          ok = stillAllowed();
        } on Object {
          ok = false;
        }
        if (!ok) end();
        return ok;
      }

      sub = events.listen((event) {
        if (!allowed()) return;
        sink.add(utf8.encode('data: ${jsonEncode(event)}\n\n'));
      });

      // Keep intermediaries (Caddy, nginx, corporate proxies) from closing
      // idle connections — a SSE "comment" line every ping interval
      // (30 s in the server, `defaultSsePingInterval`) is enough.
      pingTimer = Timer.periodic(_ssePingInterval, (_) {
        if (!allowed()) return;
        sink.add(utf8.encode(': ping\n\n'));
      });

      // Cleanup when the client disconnects. channel.stream completes when
      // the socket closes from either side.
      channel.stream.drain<void>().whenComplete(end);
    });
  }

  /// Server clock + [paymentWindow].
  String _deadline() => _utcText(_now().add(paymentWindow));

  /// The `SET` part that keeps `payment_finished_at` right in the same
  /// `UPDATE` as a status change (`paymentFinishedAt` in CLAUDE.md, "Order
  /// rules"). `status` here is still the old one (SQLite reads the row as it
  /// was before the `UPDATE`):
  /// - back to `awaiting_payment`: cleared;
  /// - out of `awaiting_payment`, except to `cancelled`: the server clock;
  /// - anything else keeps the value (also a cancel of a paid order).
  ///
  /// Its three `?` are [_finishedAtArgs].
  static const _finishedAtSql =
      'payment_finished_at = CASE '
      "WHEN ? = '$statusAwaitingPayment' THEN NULL "
      "WHEN status = '$statusAwaitingPayment' AND ? <> '$statusCancelled' "
      'THEN ? ELSE payment_finished_at END';

  /// The values for [_finishedAtSql] when the order becomes [newStatus].
  List<String> _finishedAtArgs(String newStatus) => [
    newStatus,
    newStatus,
    _utcText(_now()),
  ];

  /// [time] as ISO-8601 UTC, cut to whole milliseconds so the text always has
  /// 3 fractional digits and a `Z`.
  static String _utcText(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
    time.millisecondsSinceEpoch,
    isUtc: true,
  ).toIso8601String();

  /// One order in the `Order.toJson()` shape, or null for an unknown id.
  /// Throws if the stored row is malformed (e.g. broken `items_json`).
  Map<String, dynamic>? _findOrder(String id) {
    final rows = _db.select('SELECT * FROM orders WHERE id = ?', [id]);
    return rows.isEmpty ? null : _orderFromRow(rows.first);
  }
}

/// A stored order the export can't read (e.g. a price saved as text). The
/// export stops instead of silently leaving it out; only the order's id is
/// logged, never its content, and the reply is a fixed message. The id comes
/// from whoever placed the order, so it is JSON-quoted: a newline or a
/// terminal escape in it can't forge or garble a log line.
Response _exportFailed(Object? orderId) {
  stderr.writeln(
    'month export: stored order ${jsonEncode(orderId.toString())} is malformed',
  );
  return Response.internalServerError(
    body: 'Export failed: a stored order is malformed',
  );
}

/// A stored order the QR can't be built from. Fixed reply; the id (placed by
/// a client) is JSON-quoted in the log so it can't forge a line.
Response _qrFailed(String id) {
  stderr.writeln('payment qr: stored order ${jsonEncode(id)} is malformed');
  return Response.internalServerError(body: 'The payment QR could not be made');
}

/// Turns a database row back into the `Order.toJson()` shape.
Map<String, dynamic> _orderFromRow(Row row) => {
  'id': row['id'],
  'customerName': row['customer_name'],
  'items': jsonDecode(row['items_json'] as String),
  'status': row['status'],
  'placedAt': row['placed_at'],
  // NULL in the database = an order from before payment methods: cash.
  'paymentMethod': row['payment_method'] ?? paymentCash,
  'paymentDueAt': row['payment_due_at'],
  // NULL = not paid yet, or paid before schema step 14.
  'paymentFinishedAt': row['payment_finished_at'],
};

/// Reads the request body as a JSON object. Returns null when the body is
/// not valid JSON or is valid JSON but not an object (e.g. a list or a
/// string), so the route can answer 400 instead of crashing.
Future<Map<String, dynamic>?> _readJsonObject(Request req) async {
  try {
    final decoded = jsonDecode(await req.readAsString());
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Valid order status names. `backend/` can't import the Flutter code, so
/// this is a copy of `OrderStatus` in lib/shared/models/order.dart — keep
/// the two lists in sync. (`ready` and `delivered` no longer exist: schema
/// step 9 turned them into `preparing` and `finished`.)
const orderStatuses = {
  statusAwaitingPayment,
  'preparing',
  statusPaid,
  statusFinished,
  statusCancelled,
};

/// The money was received and the order is in the kitchen queue. Never
/// accepted by POST; reached by `confirm-payment` (static only) or a staff
/// PATCH (any payment method). Keep in sync by hand with
/// `OrderStatus` in lib/shared/models/order.dart.
const statusPaid = 'paid';

/// The status of a served order; the Excel reports count only these.
const statusFinished = 'finished';

/// The status of an unpaid order: every new order, cash or transfer, starts
/// here. Staff may also put a cash or `bank_transfer_static` order back.
const statusAwaitingPayment = 'awaiting_payment';

/// The status staff cancel to, and the expiry sweep sets.
const statusCancelled = 'cancelled';

/// The fixed 409 texts of `POST /orders` for a menu mismatch (MENU-DB3,
/// decision PS-3). They never echo an id or any other request data.
const menuConflictUnknownItem = 'Unknown menu item';
const menuConflictSoldOut = 'Menu item is sold out';
const menuConflictUnknownTopping = 'Unknown topping';
const menuConflictNoToppings = 'This item takes no toppings';

/// Valid `paymentMethod` values.
const paymentCash = 'cash';
const paymentBankTransfer = 'bank_transfer';
const paymentBankTransferStatic = 'bank_transfer_static';
const paymentMethods = {
  paymentCash,
  paymentBankTransfer,
  paymentBankTransferStatic,
};

/// The one switch for the owner's decision of 2026-11-26: while true, a new
/// order with `paymentMethod: bank_transfer` is refused (503 "Bank transfer is
/// suspended"). Orders already stored keep working through their routes.
/// Flip it (and the cart constant in the app) to offer the old flow again.
const bankTransferSuspendedForNewOrders = true;

/// How long a new (or renewed) bank transfer order may wait for payment.
const paymentWindow = Duration(minutes: 5);

/// After the deadline passes, the customer may still renew or switch to cash
/// for this long (staff have no limit).
const renewWindow = Duration(minutes: 15);

/// How often the server cancels overdue transfer orders.
const expirySweepInterval = Duration(seconds: 15);

/// How often an open order stream (staff or customer) gets a `: ping` line;
/// the staff stream also re-checks its session then (PS-11).
const defaultSsePingInterval = Duration(seconds: 30);

// The exact keys allowed in a POSTed order, order line and topping. Any other
// key is refused by [_hasKeys], so a client can never send `paymentDueAt` or
// `paymentFinishedAt`.
// The line and topping `id` are listed as optional only so a missing one gets
// its own 400 text in [_orderProblem]; they are required (MENU-DB3).
const _orderRequired = {'id', 'customerName', 'items', 'status', 'placedAt'};
const _orderOptional = {'paymentMethod'};
const _itemRequired = {'name', 'quantity', 'price'};
const _itemOptional = {'id', 'toppings'};
const _toppingRequired = {'name', 'price'};
const _toppingOptional = {'id'};

/// The most toppings one order line may carry. Public so the tests can
/// check the exact boundary.
const maxToppingsPerItem = 10;

/// `GET /orders` returns at most this many orders, newest first.
const maxOrdersReturned = 500;

/// Default for [OrdersApi.maxStoredOrders].
const defaultMaxStoredOrders = 10000;

/// Longest customer, item or topping name accepted, in characters (UTF-16
/// units: a Vietnamese letter is 1, an emoji 2).
const maxNameLength = 200;

/// Longest order, item or topping id accepted. App ids are 13-digit
/// timestamps and short menu ids.
const maxIdLength = 64;

/// Most lines on one order.
const maxItemsPerOrder = 50;

/// Most of one item on one order line.
const maxQuantity = 100;

/// Highest item or topping price accepted, in VND (the same cap as menu
/// prices). Keeps `quantity × price` far from overflow.
const maxPrice = 1000000;

/// Checks that [order] has exactly the shape of `Order.toJson()` (plus the
/// optional `paymentMethod`) and obeys the limits above: id, name, status,
/// payment method, `placedAt`, line count, quantity and prices, and an `id`
/// on every line and topping. Also that the method and status agree (every
/// method needs `awaiting_payment`). The client's names and prices are only
/// shape-checked here; [_priceFromMenu] replaces them, and the transfer total above 0 is
/// checked on the menu prices after that.
/// Returns a short message naming the first problem, or null if valid.
/// Messages are fixed strings — request data is never echoed back.
String? _orderProblem(Map<String, dynamic> order) {
  if (!_hasKeys(order, _orderRequired, _orderOptional)) {
    return 'order must have: ${_orderRequired.join(', ')}, '
        'and optionally paymentMethod';
  }
  final id = order['id'];
  if (id is! String || id.isEmpty) return 'id must be a non-empty string';
  if (id.length > maxIdLength) {
    return 'id must be at most $maxIdLength characters';
  }
  final customerName = order['customerName'];
  if (customerName is! String) return 'customerName must be a string';
  if (customerName.length > maxNameLength) {
    return 'customerName must be at most $maxNameLength characters';
  }
  final status = order['status'];
  if (status is! String || !orderStatuses.contains(status)) {
    return 'status must be a known order status';
  }
  // Absent means cash. `null` or any other value is refused.
  final Object? method = order.containsKey('paymentMethod')
      ? order['paymentMethod']
      : paymentCash;
  if (method is! String || !paymentMethods.contains(method)) {
    return 'paymentMethod must be cash, bank_transfer or bank_transfer_static';
  }
  final placedAt = order['placedAt'];
  if (placedAt is! String ||
      !_isoDateTimeStart.hasMatch(placedAt) ||
      DateTime.tryParse(placedAt) == null) {
    return 'placedAt must be an ISO-8601 date-time string';
  }
  final items = order['items'];
  if (items is! List || items.isEmpty) return 'items must be a non-empty list';
  if (items.length > maxItemsPerOrder) {
    return 'an order can have at most $maxItemsPerOrder items';
  }
  for (final item in items) {
    if (item is! Map<String, dynamic> ||
        !_hasKeys(item, _itemRequired, _itemOptional) ||
        item['name'] is! String) {
      return 'each item must be {id: string, name: string, quantity: int, '
          'price: number} with optional toppings';
    }
    if ((item['name'] as String).length > maxNameLength) {
      return 'item name must be at most $maxNameLength characters';
    }
    // The menu item's id: required (MENU-DB3); it is looked up in the menu
    // after the shape checks.
    if (!item.containsKey('id')) return 'each item must have an id';
    if (!_isNonEmptyString(item['id'])) {
      return 'item id must be a non-empty string of at most $maxIdLength characters';
    }
    final quantity = item['quantity'];
    if (quantity is! int || quantity < 1 || quantity > maxQuantity) {
      return 'quantity must be a whole number from 1 to $maxQuantity';
    }
    final price = item['price'];
    if (!_isValidPrice(price)) {
      return 'price must be a number from 0 to $maxPrice';
    }
    if (item.containsKey('toppings')) {
      final problem = _toppingsProblem(item['toppings']);
      if (problem != null) return problem;
    }
  }
  // Method and status must agree (the client still sends the status). The
  // total above 0 for a transfer order is checked later, from the menu
  // prices (MENU-DB3), after the menu checks.
  if (method == paymentCash && status != statusAwaitingPayment) {
    return 'a cash order must have status awaiting_payment';
  }
  if (method == paymentBankTransfer && status != statusAwaitingPayment) {
    return 'a bank_transfer order must have status awaiting_payment';
  }
  if (method == paymentBankTransferStatic && status != statusAwaitingPayment) {
    return 'a bank_transfer_static order must have status awaiting_payment';
  }
  return null;
}

/// Checks an item's `toppings`: a list of at most [maxToppingsPerItem]
/// objects, each `{id: string, name: string, price: number}`.
/// `price` here is the topping's own price; the item's `price` stays the
/// base price of the dish.
String? _toppingsProblem(Object? toppings) {
  if (toppings is! List) return 'toppings must be a list';
  if (toppings.length > maxToppingsPerItem) {
    return 'an item can have at most $maxToppingsPerItem toppings';
  }
  for (final topping in toppings) {
    if (topping is! Map<String, dynamic> ||
        !_hasKeys(topping, _toppingRequired, _toppingOptional) ||
        topping['name'] is! String) {
      return 'each topping must be {id: string, name: string, price: number}';
    }
    if ((topping['name'] as String).length > maxNameLength) {
      return 'topping name must be at most $maxNameLength characters';
    }
    if (!topping.containsKey('id')) return 'each topping must have an id';
    if (!_isNonEmptyString(topping['id'])) {
      return 'topping id must be a non-empty string of at most $maxIdLength characters';
    }
    if (!_isValidPrice(topping['price'])) {
      return 'topping price must be a number from 0 to $maxPrice';
    }
  }
  return null;
}

/// The order total in VND: sum of quantity x (price + toppings). Call only
/// after the items are validated.
num _orderTotal(List items) {
  num total = 0;
  for (final item in items) {
    num unit = item['price'] as num;
    for (final topping in (item['toppings'] as List?) ?? const []) {
      unit += topping['price'] as num;
    }
    total += (item['quantity'] as int) * unit;
  }
  return total;
}

/// A menu price as stored in an order. The menu's `price` column is REAL,
/// so SQLite hands back `25000.0`; a whole price is stored as `25000`, like
/// the prices clients always sent, so `items_json` and the replies keep
/// whole numbers.
num _wholeIfPossible(num price) =>
    price is double && price.isFinite && price == price.truncateToDouble()
    ? price.toInt()
    : price;

/// Finite, not negative and at most [maxPrice]. `1e999` in JSON decodes to
/// infinity, which is still a `num` but can't be encoded back to JSON.
bool _isValidPrice(Object? price) =>
    price is num && price.isFinite && price >= 0 && price <= maxPrice;

/// A non-empty id of at most [maxIdLength] characters.
bool _isNonEmptyString(Object? value) =>
    value is String && value.isNotEmpty && value.length <= maxIdLength;

/// True when [map] has every key in [required], and no keys outside
/// [required] and [optional].
bool _hasKeys(
  Map<String, dynamic> map,
  Set<String> required,
  Set<String> optional,
) =>
    required.every(map.containsKey) &&
    map.keys.every((k) => required.contains(k) || optional.contains(k));

/// `DateTime.tryParse` also accepts bare forms like `2026` or `20261030`;
/// require the `YYYY-MM-DDT` start that `DateTime.toIso8601String()` emits.
final _isoDateTimeStart = RegExp(r'^\d{4}-\d{2}-\d{2}T');

/// The 400 reply when the body is not a JSON object.
Response _badRequest() =>
    Response.badRequest(body: 'Request body must be a JSON object');

/// Like [_json], but never cached (payment data).
Response _noStoreJson(Object? body) => Response.ok(
  jsonEncode(body),
  headers: {'Content-Type': 'application/json', 'Cache-Control': 'no-store'},
);

/// Helper: wrap any JSON-serialisable value as a 200 response.
Response _json(Object? body) => Response.ok(
  jsonEncode(body),
  headers: {'Content-Type': 'application/json'},
);
