import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/api/order_api_client.dart';
import '../../shared/models/order.dart';
import 'order_key_storage.dart';
import 'order_key_storage_logic.dart';

/// The customer's own small order store: the orders this browser placed, the
/// secret key of each, and their live state.
///
/// It remembers `{id, key}` pairs in `localStorage` (see
/// `order_key_storage.dart`), loads those orders with `GET /my-orders` and
/// follows them with `GET /my-orders/stream`. The server never hands this app
/// anyone else's order. One `ChangeNotifier` singleton; the pages listen
/// with `addListener` / `ListenableBuilder`.
///
/// The keys are secrets. They go only into request headers and
/// `localStorage`: [toString], exceptions and logs never show them.
///
/// A refused stream is not retried every 2 seconds (CLAUDE.md, "Customer
/// order key", "When the stream is refused"): see [_onStreamError].
class MyOrders extends ChangeNotifier {
  /// [api], [now], [readKeys], [writeKeys] and [startTimer] are for tests;
  /// the app uses [instance].
  MyOrders({
    OrderApiClient? api,
    DateTime Function()? now,
    List<StoredOrderKey> Function()? readKeys,
    void Function(List<StoredOrderKey>)? writeKeys,
    Timer Function(Duration, void Function())? startTimer,
  }) : _apiOrNull = api,
       _now = now ?? DateTime.now,
       _readKeys = readKeys ?? readStoredOrderKeys,
       _writeKeys = writeKeys ?? writeStoredOrderKeys,
       _startTimer = startTimer ?? Timer.new;

  /// The one store shared by the whole customer app.
  static final MyOrders instance = MyOrders();

  /// The poll interval after a refused stream: first this, then [pollMax].
  static const pollFirst = Duration(seconds: 15);
  static const pollMax = Duration(seconds: 30);

  /// How long [checkForUnpaid] waits for the server.
  static const checkTimeout = Duration(seconds: 5);

  /// An ended order is forgotten after this long (phone clock).
  static const forgetAfter = Duration(hours: 24);

  final OrderApiClient? _apiOrNull;
  late OrderApiClient _api = _apiOrNull ?? OrderApiClient();
  DateTime Function() _now;
  final List<StoredOrderKey> Function() _readKeys;
  final void Function(List<StoredOrderKey>) _writeKeys;
  final Timer Function(Duration, void Function()) _startTimer;

  /// The remembered pairs, oldest first.
  List<StoredOrderKey> _pairs = [];

  /// The last known copy of each remembered order.
  final Map<String, Order> _orders = {};

  Future<void>? _started;
  bool _disposed = false;

  StreamSubscription<Order>? _stream;
  Timer? _pollTimer;

  Duration _pollDelay = pollFirst;

  /// True after a stream 404 whose refetch left keys: a second 404 with no
  /// event in between goes to polling instead of looping.
  bool _retriedAfter404 = false;

  /// True while the open stream was tried from inside a poll: a 404 on it
  /// only refetches, it does not open another stream in the same poll.
  bool _streamFromPoll = false;

  /// A counter: each `GET /my-orders` takes the next number when it starts,
  /// and each merge of a single order (stream event, payment call) when it
  /// happens. A copy is only replaced by one with a higher number, so a slow
  /// request that started earlier cannot overwrite something newer.
  int _tick = 0;
  final Map<String, int> _mergedAt = {};

  /// Orders this browser asked to switch to cash (see [switchedToCashHere]).
  final Set<String> _switchedHere = {};

  /// Bumped on every reconnect, so a late callback of an old stream or poll
  /// is ignored.
  int _generation = 0;

  // ---- reading ----

  /// The remembered orders, newest first.
  List<Order> get orders {
    final list = [for (final pair in _pairs) ?_orders[pair.id]]
      ..sort((a, b) => b.placedAt.compareTo(a.placedAt));
    return list;
  }

  /// The transfer orders staff haven't confirmed yet, oldest first. While
  /// there is one, the cart sends no new order. Unpaid cash orders don't
  /// count: the customer may eat first and pay at the end.
  List<Order> get unpaidTransferOrders => [
    for (final order in orders.reversed)
      if (order.status == OrderStatus.awaiting_payment &&
          order.paymentMethod != PaymentMethod.cash)
        order,
  ];

  /// The ids of every order this browser remembers.
  Set<String> get ids => Set.unmodifiable({for (final pair in _pairs) pair.id});

  /// Whether [id] was placed from this browser.
  bool contains(String id) => _pairs.any((p) => p.id == id);

  /// The customer key of order [id], or null. For `PaymentClient.fetchQr`
  /// and the payment calls; never show it or log it.
  String? keyFor(String id) {
    for (final pair in _pairs) {
      if (pair.id == id) return pair.key;
    }
    return null;
  }

  /// Whether the switch of order [id] to cash was asked for on this device,
  /// not made by staff. True from the moment the request is sent, because the
  /// stream event can arrive before the reply. A switch back to transfer
  /// (only staff can do that) clears it.
  bool switchedToCashHere(String id) => _switchedHere.contains(id);

  /// Never shows a key.
  @override
  String toString() => 'MyOrders(${_pairs.length} orders)';

  // ---- starting ----

  /// Reads the stored pairs, loads their orders and opens the live stream.
  /// Idempotent: a second call returns the first one's future. Never throws;
  /// a failed load leaves the orders empty and polls like a refused stream.
  Future<void> start() => _started ??= _start();

  Future<void> _start() async {
    // Nothing before the first await throws: the real reader swallows storage
    // errors and returns a list, so `unawaited(start())` can't lose an error.
    _pairs = cleanOrderKeys(_readKeys());
    if (_pairs.isEmpty) return;
    notifyListeners();
    final generation = _generation;
    final loaded = await _load();
    if (_disposed) return;
    if (loaded) {
      // _load already reconnected when it dropped a key.
      if (generation == _generation) _connect();
    } else {
      _startPolling();
    }
  }

  /// One `GET /my-orders`: merges and prunes on success. Returns whether it
  /// succeeded. Never throws, so a network error drops nothing.
  Future<bool> _load() async {
    final asked = _pairs;
    if (asked.isEmpty) return true;
    final startTick = ++_tick;
    final MyOrdersReply reply;
    try {
      reply = await _api.fetchMyOrdersWithIds([for (final p in asked) p.key]);
    } on Object {
      return false;
    }
    if (_disposed) return false;
    _apply(reply, asked, startTick);
    return true;
  }

  /// Merges a successful reply to a request that listed [asked]. A pair that
  /// was in the request and isn't in the reply is dropped (a pair added since
  /// the request is kept), and so is an order that ended long ago. Reconnects
  /// the stream when the key set changed.
  ///
  /// A pair is dropped as "absent" only when its id is truly missing from the
  /// raw list **and** every entry of the reply was read. If any entry was
  /// skipped (an unknown status, a bad shape), nothing is dropped as absent:
  /// an order this client can't parse is not an order the server forgot.
  ///
  /// An order merged singly (stream event, payment call) after the request
  /// started is newer than the reply and is kept as it is ([startTick]).
  void _apply(MyOrdersReply reply, List<StoredOrderKey> asked, int startTick) {
    final byId = {for (final o in reply.orders) o.id: o};
    final askedIds = {for (final p in asked) p.id};
    final before = _pairs.map((p) => p.key).toList();
    final removed = <String>{};
    final kept = <StoredOrderKey>[];
    for (final pair in _pairs) {
      final parsed = byId[pair.id];
      final drop =
          askedIds.contains(pair.id) &&
          (parsed != null
              ? _ended(parsed)
              : reply.complete && !reply.rawIds.contains(pair.id));
      if (drop) {
        removed.add(pair.id);
      } else {
        kept.add(pair);
      }
    }
    _pairs = kept;
    _pruneToPairs();
    for (final pair in _pairs) {
      final o = byId[pair.id];
      if (o == null) continue;
      if ((_mergedAt[pair.id] ?? 0) > startTick) continue; // newer copy
      _store(o);
      _mergedAt[pair.id] = startTick;
    }
    var changed = !listEquals(before, _pairs.map((p) => p.key).toList());
    var adopted = false;
    if (changed) {
      adopted = _persist(removed);
      changed = changed || adopted;
      _pruneToPairs(); // the 20-pair cap may have dropped one
    }
    notifyListeners();
    if (changed && _started != null) _connect();
    // Pairs another tab stored have no order here yet: load them now, so the
    // banner shows them without waiting for an event.
    if (adopted && !_disposed) unawaited(refresh());
  }

  /// Keeps [order] as the last known copy.
  void _store(Order order) {
    if (_orders[order.id]?.paymentMethod == PaymentMethod.cash &&
        order.paymentMethod != PaymentMethod.cash) {
      _switchedHere.remove(order.id);
    }
    _orders[order.id] = order;
  }

  /// Forgets the copies (and merge numbers) of orders no longer remembered.
  void _pruneToPairs() {
    final ids = {for (final p in _pairs) p.id};
    _orders.removeWhere((id, _) => !ids.contains(id));
    _mergedAt.removeWhere((id, _) => !ids.contains(id));
    _switchedHere.removeWhere((id) => !ids.contains(id));
  }

  /// Writes the pairs, first merging with what storage holds now (another
  /// tab may have changed it): pairs only storage has are added, what this
  /// tab has is kept, and only [removed] (ids this tab pruned) are taken out.
  /// Cleaned again (valid, at most 20, no repeats). Returns whether the pairs
  /// of this tab changed by the merge.
  bool _persist(Set<String> removed, {String? newestId}) {
    final mine = {for (final p in _pairs) p.id};
    List<StoredOrderKey> stored;
    try {
      stored = cleanOrderKeys(_readKeys());
    } on Object {
      stored = const [];
    }
    // Pairs only storage has come after this tab's own, except [newestId]
    // (an order just placed here), which stays the newest.
    final merged = cleanOrderKeys([
      ..._pairs.where((p) => p.id != newestId),
      for (final p in stored)
        if (!removed.contains(p.id) && !mine.contains(p.id)) p,
      ..._pairs.where((p) => p.id == newestId),
    ]);
    final differs = !listEquals(
      _pairs.map((p) => p.key).toList(),
      merged.map((p) => p.key).toList(),
    );
    _pairs = merged;
    _writeKeys(merged);
    return differs;
  }

  /// Whether [order] ended more than [forgetAfter] ago by the phone's clock.
  /// The order carries no end time, so the end is taken from what it has:
  /// the end of the renew window for an expired transfer order (still open
  /// = not ended), else the time it was placed.
  bool _ended(Order order) {
    final DateTime end;
    if (order.expiredUnpaid) {
      try {
        end = order.renewableUntil!;
      } catch (_) {
        return false;
      }
    } else if (order.status == OrderStatus.finished ||
        order.status == OrderStatus.cancelled) {
      end = order.placedAt;
    } else {
      return false;
    }
    return _now().difference(end) > forgetAfter;
  }

  /// One `GET /my-orders`, for a screen that suspects its copy is stale.
  /// Never throws; does nothing with no remembered orders.
  Future<void> refresh() async {
    if (_pairs.isEmpty) return;
    await _load();
  }

  /// Brings [unpaidTransferOrders] up to date just before an order is sent:
  /// takes over the keys another tab stored since, then asks the server once.
  /// Never throws and waits at most [checkTimeout]; after that the last known
  /// state counts, and a later answer is still merged. With no keys it asks
  /// nothing, so a first order isn't slowed down.
  Future<void> checkForUnpaid() async {
    if (_disposed) return;
    final mine = ids;
    if (cleanOrderKeys(_readKeys()).any((p) => !mine.contains(p.id))) {
      _persist(const {}); // adds storage's pairs to ours; removes none
      _pruneToPairs();
      // The live stream must follow the new keys too.
      if (_started != null) _connect();
    }
    if (_pairs.isEmpty) return;
    await _load().timeout(checkTimeout, onTimeout: () => false);
  }

  // ---- actions ----

  /// Places [order] (`POST /orders`), remembers the key it comes back with
  /// **before** listeners are told, merges the server's copy and reconnects
  /// the stream with the new key set. Throws [OrderRequestException] when the
  /// order wasn't accepted; nothing changes then.
  ///
  /// It does not wait for the first `GET /my-orders`: [start] reads the stored
  /// pairs synchronously (before its first `await`), so calling it without
  /// awaiting is enough for the pairs to be known before one is added, and
  /// a hung load can't leave the cart stuck in "placing". The load goes on in
  /// the background; a pair added meanwhile is not in its request, so
  /// [_apply] keeps it, and the reconnect below bumps the generation, so the
  /// load's own reconnect is skipped.
  Future<void> placeOrder(Order order) async {
    unawaited(start());
    if (_disposed) return;
    final placed = await _api.placeOrder(order);
    final id = placed.order.id;
    final before = {for (final p in _pairs) p.id};
    _pairs = cleanOrderKeys([
      ..._pairs.where((p) => p.id != id),
      StoredOrderKey(id, placed.key),
    ]);
    // What the 20-pair cap just dropped must not come back from storage.
    final capped = before.difference({for (final p in _pairs) p.id});
    final adopted = _persist(capped, newestId: id);
    // The key is kept even if the page went away meanwhile; only the
    // listeners and the stream are skipped.
    if (_disposed) return;
    _pruneToPairs();
    _orders[id] = placed.order;
    _mergedAt[id] = ++_tick;
    notifyListeners();
    _connect();
    if (adopted) unawaited(refresh());
  }

  /// Customer: switches order [id] to cash with its key and merges the
  /// reply. A missing key or a refusal throws [OrderRequestException] (404
  /// without a key, like the server) and changes nothing.
  Future<void> switchToCash(String id) async {
    final key = _requireKey(id);
    final first = _switchedHere.add(id);
    try {
      _merge(await _api.switchToCash(id, key: key));
    } on OrderRequestException catch (e) {
      // Refused: a later switch is not ours. Without an answer the server may
      // have done it, so the mark stays (also through a retry's 409).
      if (first && e.statusCode != null) _switchedHere.remove(id);
      rethrow;
    }
  }

  /// Customer: renews an expired transfer order; like [switchToCash].
  Future<void> renewPayment(String id) async =>
      _merge(await _api.renewPayment(id, key: _requireKey(id)));

  String _requireKey(String id) =>
      keyFor(id) ??
      (throw const OrderRequestException(
        'No customer key for this order',
        statusCode: 404,
      ));

  void _merge(Order order) {
    if (_disposed || keyFor(order.id) == null) return;
    _store(order);
    _mergedAt[order.id] = ++_tick;
    notifyListeners();
  }

  // ---- the live stream ----

  /// (Re)opens the stream for the current keys. Cancels the old subscription
  /// and the poll timer first, so none leaks. With no keys nothing is opened.
  void _connect() {
    _closeConnection();
    _generation++;
    _pollDelay = pollFirst;
    _retriedAfter404 = false;
    _openStream();
  }

  void _closeConnection() {
    _stream?.cancel();
    _stream = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _openStream({bool fromPoll = false}) {
    if (_disposed || _pairs.isEmpty) return;
    _streamFromPoll = fromPoll;
    final generation = _generation;
    _stream = _api
        .streamMyOrders([for (final p in _pairs) p.key])
        .listen(
          (order) {
            if (generation != _generation) return;
            _retriedAfter404 = false;
            _merge(order);
          },
          onError: (Object error) {
            if (generation != _generation) return;
            _onStreamError(error);
          },
        );
  }

  /// A refused stream (the client ends it and does not reconnect): 503 and
  /// 400 poll `GET /my-orders`; 404 refetches once first. Any other error is
  /// ignored (the client reconnects those itself).
  void _onStreamError(Object error) {
    if (error is! StreamRefusedException) return;
    _stream?.cancel();
    _stream = null;
    if (error.statusCode == 404) {
      unawaited(_after404());
    } else {
      _startPolling();
    }
  }

  Future<void> _after404() async {
    final generation = _generation;
    final again = _retriedAfter404;
    final fromPoll = _streamFromPoll;
    final loaded = await _load();
    if (_disposed || generation != _generation) return;
    if (!loaded || again) {
      _startPolling();
    } else if (fromPoll) {
      // Tried inside a poll: the refetch is all this poll does; the next
      // poll tries the stream again.
      _startPolling();
    } else if (_pairs.isNotEmpty) {
      // _load may have reconnected (a changed key set): then it is done.
      _retriedAfter404 = true;
      _openStream();
    }
  }

  /// Polls `GET /my-orders` every [pollFirst], then every [pollMax], and
  /// tries the stream again at most once per poll.
  void _startPolling() {
    if (_disposed || (_pollTimer?.isActive ?? false)) return;
    _pollDelay = pollFirst;
    _scheduleNextPoll();
  }

  void _scheduleNextPoll() {
    _pollTimer?.cancel();
    final generation = _generation;
    _pollTimer = _startTimer(_pollDelay, () {
      if (generation != _generation) return;
      unawaited(_poll(generation));
    });
    _pollDelay = pollMax;
  }

  Future<void> _poll(int generation) async {
    if (_pairs.isEmpty) {
      return;
    }
    // A stream opened at the last poll and not refused since is accepted:
    // stop polling, the stream carries the updates.
    if (_stream != null) {
      _pollDelay = pollFirst;
      return;
    }
    await _load();
    if (_disposed || generation != _generation) return;
    _scheduleNextPoll();
    if (_stream == null && _pairs.isNotEmpty) _openStream(fromPoll: true);
  }

  // ---- cleanup and tests ----

  @override
  void dispose() {
    _disposed = true;
    _closeConnection();
    super.dispose();
  }

  /// Tests only: forgets every order and key and stops the stream and the
  /// poll timer. Does not touch storage.
  @visibleForTesting
  void clearForTest() {
    _closeConnection();
    _generation++;
    _pairs = [];
    _orders.clear();
    _mergedAt.clear();
    _switchedHere.clear();
    _started = null;
    notifyListeners();
  }

  /// Tests only: makes this store talk to [api] instead of the real backend
  /// (for widget tests that use [instance]). Not for app code.
  @visibleForTesting
  void setApiForTest(OrderApiClient api) => _api = api;

  /// Tests only: how many merge numbers are kept (one per remembered order
  /// at most).
  @visibleForTesting
  int get mergeMarksForTest => _mergedAt.length;

  /// Tests only: makes this store read the time from [now] (for widget tests
  /// that move their own clock and use [instance]). Not for app code.
  @visibleForTesting
  void setClockForTest(DateTime Function() now) => _now = now;

  /// Tests only: replaces everything with [orders], each remembered under
  /// its key from [keys] (default: a made-up well-formed key), and marks the
  /// store started so [start] reads nothing and opens no stream. Not for app
  /// code.
  @visibleForTesting
  void seedForTest(
    List<Order> orders, {
    Map<String, String> keys = const {},
    Set<String> unloadedIds = const {},
  }) {
    _closeConnection();
    _generation++;
    _started = Future<void>.value();
    // [unloadedIds]: pairs whose key is stored but whose order has not been
    // loaded (the "checking" view of the payment pages).
    final ids = [for (final o in orders) o.id, ...unloadedIds];
    _pairs = [
      for (final (i, id) in ids.indexed)
        StoredOrderKey(
          id,
          keys[id] ?? 'seed${i.toString().padLeft(3, '0')}'.padRight(43, 'A'),
        ),
    ];
    _orders
      ..clear()
      ..addEntries([for (final o in orders) MapEntry(o.id, o)]);
    _mergedAt.clear();
    notifyListeners();
  }
}
