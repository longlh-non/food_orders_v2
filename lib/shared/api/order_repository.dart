import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/order.dart';
import 'order_api_client.dart';

/// Single source of truth for Orders across the app.
///
/// Design:
/// - Singleton — both customer and restaurant screens read from the same
///   instance. In the split-view [DemoApp] this is why one in-process repo
///   gives real cross-pane updates.
/// - `ChangeNotifier` — any widget using `ListenableBuilder` or
///   `addListener` rebuilds when the list mutates.
/// - Backed by HTTP for CRUD and a long-lived SSE stream for live updates.
///   The in-memory `_orders` list is a cache of the backend's state.
/// - It never starts itself: the full order list and stream are staff
///   session only, so the restaurant calls [start] with its session headers
///   and [stop] when signed out.
///
/// Swap target: if the backend ever moves (Firebase, Supabase, websocket),
/// only [OrderApiClient] needs to change — UI code is untouched.
class OrderRepository extends ChangeNotifier {
  OrderRepository._();
  static final OrderRepository instance = OrderRepository._();

  OrderApiClient _api = OrderApiClient();
  final List<Order> _orders = [];
  StreamSubscription<Order>? _subscription;

  /// The staff headers of the running feed, or null when no feed runs.
  Map<String, String>? _staffHeaders;

  /// Called on the first 401 of the running feed.
  void Function()? _onUnauthorized;

  /// Bumped by every [start] and [stop], so a fetch that answers after the
  /// feed changed is ignored.
  int _generation = 0;

  int _initialLoads = 0;

  /// Customer keys of the orders placed through [placeOrder] in this
  /// process, by order id. Memory only (gone on reload), never logged. A
  /// stopgap so [switchToCash] and [renewPayment] keep working until the
  /// customer app moves to its own store (`order-privacy-customer-pages`).
  final Map<String, String> _customerKeys = {};

  List<Order> get orders => List.unmodifiable(_orders);

  /// Orders that haven't reached a terminal state. Used by banners and
  /// badges that only care about in-progress work.
  List<Order> get activeOrders => _orders
      .where(
        (o) =>
            o.status != OrderStatus.finished &&
            o.status != OrderStatus.cancelled,
      )
      .toList();

  /// How many times the first list of a feed ([start]) has been loaded into
  /// the cache. A screen that rings for new orders compares it with the
  /// value it saw: when it changed, the change it is looking at is that
  /// first load (old orders, not news) and must not ring. A fetch that
  /// failed doesn't count, so orders that arrive on the stream after it
  /// are news.
  int get initialLoads => _initialLoads;

  /// Whether a staff feed is running (started and not stopped or ended by
  /// a 401).
  bool get running => _staffHeaders != null;

  /// Starts the staff feed: fetches `GET /orders` with [staffHeaders] (the
  /// `X-Staff-Session` header), then follows the live stream with the same
  /// headers. The headers are kept only to make these calls and [refresh];
  /// they are never logged.
  ///
  /// Idempotent for the same headers. With other headers the old stream
  /// subscription is cancelled first, then the feed restarts.
  ///
  /// A 401 (from the fetch, the stream or [refresh]) calls
  /// [onUnauthorized] once and ends the feed; the cache is kept until
  /// [stop] (the caller stops it when it signs out). A stream 403 (staff
  /// routes are off) ends the feed quietly, without [onUnauthorized]. Other
  /// failures are quiet: a failed fetch still opens the stream, which
  /// reconnects by itself.
  Future<void> start({
    required Map<String, String> staffHeaders,
    required void Function() onUnauthorized,
  }) async {
    final current = _staffHeaders;
    if (current != null && mapEquals(current, staffHeaders)) return;
    final generation = ++_generation;
    // Every request below uses this stored copy, never the caller's map, so
    // a later change to that map can't make the feed send other headers.
    final headers = Map<String, String>.unmodifiable(staffHeaders);
    _staffHeaders = headers;
    _onUnauthorized = onUnauthorized;
    await _cancelSubscription();
    if (generation != _generation) return;
    try {
      final initial = await _api.fetchOrders(staffHeaders: headers);
      if (generation != _generation) return;
      _orders
        ..clear()
        ..addAll(initial);
      _initialLoads++;
      notifyListeners();
    } on OrderRequestException catch (e) {
      if (generation != _generation) return;
      if (e.statusCode == 401) {
        _unauthorized();
        return;
      }
    } catch (_) {
      // Backend not reachable or a bad reply; the stream will retry.
      if (generation != _generation) return;
    }
    _subscription = _api
        .streamUpdates(staffHeaders: headers)
        .listen(
          _merge,
          onError: (Object error) {
            if (generation != _generation) return;
            if (error is! StreamRefusedException) return;
            if (error.statusCode == 401) {
              _unauthorized();
            } else if (error.statusCode == 403) {
              _endFeed();
            }
          },
        );
  }

  /// Stops the feed: cancels the live stream and clears the cache, with one
  /// notification. Safe to call when nothing runs.
  Future<void> stop() async {
    _generation++;
    _staffHeaders = null;
    _onUnauthorized = null;
    final cancelling = _cancelSubscription();
    _orders.clear();
    notifyListeners();
    await cancelling;
  }

  /// Ends the running feed without telling anyone (a stream 403: staff
  /// routes are off). The cache stays until [stop]; a later [start], even
  /// with the same headers, reconnects.
  void _endFeed() {
    _generation++;
    _staffHeaders = null;
    _onUnauthorized = null;
    unawaited(_cancelSubscription());
  }

  /// Ends the running feed after a 401 and tells the caller, once.
  void _unauthorized() {
    final callback = _onUnauthorized;
    _generation++;
    _staffHeaders = null;
    _onUnauthorized = null;
    unawaited(_cancelSubscription());
    callback?.call();
  }

  Future<void> _cancelSubscription() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  /// Re-reads the order list once and merges every order into the cache
  /// (one notification). For a screen that suspects its copy is stale, e.g.
  /// the live stream is down.
  ///
  /// With a running feed it reads `GET /orders` with the feed's headers; a
  /// 401 then calls the feed's `onUnauthorized`. With no feed it reads the
  /// customer's own orders (`GET /my-orders`) with the keys kept by
  /// [placeOrder] (the newest 20, the server's limit), the stopgap until
  /// `order-privacy-customer-pages`; with no keys either it does nothing.
  /// Other errors are swallowed: the cache stays as it was.
  Future<void> refresh() async {
    final headers = _staffHeaders;
    final keys = _customerKeys.values.toList();
    if (headers == null && keys.isEmpty) return;
    final generation = _generation;
    final List<Order> fresh;
    try {
      fresh = headers != null
          ? await _api.fetchOrders(staffHeaders: headers)
          : await _api.fetchMyOrders(
              keys.sublist(keys.length > 20 ? keys.length - 20 : 0),
            );
    } on OrderRequestException catch (e) {
      if (headers != null && e.statusCode == 401 && generation == _generation) {
        _unauthorized();
      }
      return;
    } catch (_) {
      return;
    }
    if (generation != _generation) return;
    if (fresh.isEmpty) return;
    // Oldest first, so unseen orders end up newest-first like the server's.
    for (final order in fresh.reversed) {
      final index = _orders.indexWhere((o) => o.id == order.id);
      if (index == -1) {
        _orders.insert(0, order);
      } else {
        _orders[index] = order;
      }
    }
    notifyListeners();
  }

  /// Sends the new order to the backend and merges the server-returned copy
  /// into the local cache. The SSE stream will also push this event back to
  /// us; [_merge] is idempotent so the dupe is harmless.
  ///
  /// Throws [OrderRequestException] when the backend didn't accept the
  /// order; the cache is then left unchanged. Callers must await this.
  Future<void> placeOrder(Order order) async {
    final placed = await _api.placeOrder(order);
    _customerKeys[placed.order.id] = placed.key;
    _merge(placed.order);
  }

  /// Changes an order's status on the backend, then merges the result.
  /// Staff only: [staffHeaders] are passed straight to the client and not
  /// kept. Throws [OrderRequestException] on failure, leaving the cache
  /// unchanged.
  Future<void> updateStatus(
    String id,
    OrderStatus status, {
    required Map<String, String> staffHeaders,
  }) async {
    final result = await _api.updateStatus(
      id,
      status,
      staffHeaders: staffHeaders,
    );
    _merge(result);
  }

  /// Customer: switches an order to cash with the key [placeOrder] kept for
  /// it, then merges the server's copy. Throws [OrderRequestException] on
  /// failure, leaving the cache unchanged; with no kept key for [id] it
  /// throws a 404, like the server does for a missing key.
  Future<void> switchToCash(String id) async =>
      _merge(await _api.switchToCash(id, key: _keyFor(id)));

  /// Customer: renews an expired transfer order, then merges the result.
  /// Same key and failure behaviour as [switchToCash].
  Future<void> renewPayment(String id) async =>
      _merge(await _api.renewPayment(id, key: _keyFor(id)));

  /// The kept customer key for [id], or a 404 [OrderRequestException].
  String _keyFor(String id) =>
      _customerKeys[id] ??
      (throw const OrderRequestException(
        'No customer key for this order',
        statusCode: 404,
      ));

  /// Staff: switches an order to cash, then merges the result. The headers
  /// are passed straight to the client and not kept.
  Future<void> staffSwitchToCash(
    String id, {
    required Map<String, String> staffHeaders,
  }) async =>
      _merge(await _api.staffSwitchToCash(id, staffHeaders: staffHeaders));

  /// Staff: confirms a bank transfer, then merges the result.
  Future<void> confirmPayment(
    String id, {
    required Map<String, String> staffHeaders,
  }) async => _merge(await _api.confirmPayment(id, staffHeaders: staffHeaders));

  /// Tests only: makes the repository talk to [api] (e.g. an
  /// `OrderApiClient(client: MockClient(...))`) instead of the real backend.
  /// Not for app code.
  @visibleForTesting
  void setApiForTest(OrderApiClient api) => _api = api;

  /// Tests only: marks a staff feed as running with [staffHeaders] (or none,
  /// with null) without any network call or stream, so [refresh] reads
  /// `GET /orders` like in the signed-in restaurant app. Not for app code.
  @visibleForTesting
  void setFeedForTest(
    Map<String, String>? staffHeaders, {
    void Function()? onUnauthorized,
  }) {
    _generation++;
    _staffHeaders = staffHeaders;
    _onUnauthorized = onUnauthorized;
  }

  /// Tests only: keeps [key] for order [id], as [placeOrder] would. Not for
  /// app code.
  @visibleForTesting
  void setCustomerKeyForTest(String id, String key) => _customerKeys[id] = key;

  /// Tests only: forgets every kept customer key. Not for app code.
  @visibleForTesting
  void clearCustomerKeysForTest() => _customerKeys.clear();

  /// Tests only: replaces the cached orders without any network call, so
  /// widgets that read [orders] can be tested. Not for app code.
  @visibleForTesting
  void setOrdersForTest(List<Order> orders) {
    _orders
      ..clear()
      ..addAll(orders);
    notifyListeners();
  }

  /// Insert-or-replace by id, keeping the list order (newest-first) stable
  /// for inserts. New arrivals from the SSE stream go to position 0.
  void _merge(Order order) {
    final index = _orders.indexWhere((o) => o.id == order.id);
    if (index == -1) {
      _orders.insert(0, order);
    } else {
      _orders[index] = order;
    }
    notifyListeners();
  }

  /// Cancels the SSE subscription so it can't deliver events after
  /// disposal. In practice this singleton lives for the app's lifetime and
  /// is never disposed; this exists to satisfy ChangeNotifier's contract.
  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
