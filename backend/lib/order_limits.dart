import 'dart:collection';
import 'dart:io';
import 'dart:math';

/// The window of the per-client rate limit and the global ceiling (PS-13,
/// PS-23): a sliding 10 minutes.
const orderLimitWindow = Duration(minutes: 10);

/// `POST /orders` attempts per client address per window (PS-13).
const defaultOrdersPerClient = 20;

/// `POST /orders` per window from all addresses together, stored orders
/// plus requests in flight (PS-23).
const defaultGlobalOrderCeiling = 60;

/// Unpaid `bank_transfer_static` orders allowed in total (PS-15).
const defaultUnpaidStaticTotal = 30;

/// Unpaid `bank_transfer_static` orders per client address (PS-15).
const defaultUnpaidStaticPerClient = 5;

/// Most client addresses the address table tracks (PS-13).
const defaultMaxTrackedClients = 10000;

/// How long `POST /orders` waits for its body before answering 400 "Request
/// body took too long" (an invalid body, as the contract allows) and giving
/// its ceiling slot back (security follow-up P2-1 of
/// `public-site-contract`: a slow body must not hold a slot for ever).
const defaultBodyReadTimeout = Duration(seconds: 10);

/// The fixed 429 text of the rate limit and the ceiling.
const tooManyOrdersMessage = 'Too many orders, try again later';

/// The fixed 503 text of the unpaid static cap.
const tooManyUnpaidStaticMessage = 'Too many unpaid transfer orders';

/// The fixed 400 text of the body-read deadline.
const bodyTooSlowMessage = 'Request body took too long';

/// The one line printed the first time the ceiling refuses in a window. No
/// address, no count, no request data.
const ceilingReachedLine = 'global order ceiling reached';

/// The numbers behind the abuse limits on `POST /orders` (decisions PS-13,
/// PS-15, PS-23). The server uses the defaults; tests inject small (or, for
/// tests that post many orders, large) ones.
class OrderLimits {
  const OrderLimits({
    this.ordersPerClient = defaultOrdersPerClient,
    this.globalCeiling = defaultGlobalOrderCeiling,
    this.unpaidStaticTotal = defaultUnpaidStaticTotal,
    this.unpaidStaticPerClient = defaultUnpaidStaticPerClient,
    this.maxTrackedClients = defaultMaxTrackedClients,
    this.window = orderLimitWindow,
    this.bodyReadTimeout = defaultBodyReadTimeout,
  });

  final int ordersPerClient;
  final int globalCeiling;
  final int unpaidStaticTotal;
  final int unpaidStaticPerClient;
  final int maxTrackedClients;

  /// Must stay longer than [bodyReadTimeout]: a POST's bucket is only
  /// dropped after a whole [window] without activity, so a request still
  /// reading its body can never lose its bucket (the defaults: 10 min vs
  /// 10 s). Not asserted because the constructor is `const`.
  final Duration window;
  final Duration bodyReadTimeout;
}

/// Whole seconds for a `Retry-After` header: rounded up, at least 1.
String retryAfterSeconds(Duration wait) =>
    '${max(1, (wait.inMilliseconds + 999) ~/ 1000)}';

/// One client address's counters (or the shared overflow bucket): the
/// recent `POST /orders` attempts, the ids of unpaid static orders it
/// placed, and its open customer streams. In memory only.
///
/// Only real activity, a counted attempt ([countAttempt]) or a taken stream
/// slot ([streamOpened]), refreshes the bucket in its [ClientTable]; a
/// request refused with 429 (or a stream refused by a cap) touches nothing.
class ClientBucket {
  ClientBucket._(this._lastActivity, [this._table, this._key]);

  /// The table this bucket belongs to and its key there; both null for the
  /// overflow bucket, which is never in the table.
  final ClientTable? _table;
  final String? _key;

  final List<DateTime> _attempts = [];

  /// Ids of `bank_transfer_static` orders this bucket placed since start
  /// that were still `awaiting_payment` when last checked.
  final Set<String> _staticOrderIds = {};

  /// Open `GET /my-orders/stream` connections of this bucket (PS-16).
  int get openStreams => _openStreams;
  int _openStreams = 0;

  DateTime _lastActivity;

  /// How many attempts are counted in the window ending at [now].
  int attemptsIn(Duration window, DateTime now) {
    _prune(window, now);
    return _attempts.length;
  }

  /// How long until the oldest counted attempt leaves the window, when
  /// [limit] attempts are already counted; null when another may pass.
  Duration? waitFor(int limit, Duration window, DateTime now) {
    _prune(window, now);
    if (_attempts.length < limit) return null;
    return _attempts.first.add(window).difference(now);
  }

  /// Counts one attempt at [now]. Real activity: the bucket joins (or moves
  /// to the newest end of) its table.
  void countAttempt(DateTime now) {
    _attempts.add(now);
    _activity(now);
  }

  /// Takes back the attempt counted at [at] (the latest one with that
  /// time), so a request refused with 429 after it was counted (the
  /// ceiling's second check) still counts nothing. Does nothing when no
  /// such attempt is left in the window.
  void uncountAttempt(DateTime at) {
    final i = _attempts.lastIndexOf(at);
    if (i >= 0) _attempts.removeAt(i);
  }

  /// A customer stream of this bucket took its slot (at the table's
  /// clock). Real activity, like [countAttempt]; the bucket is pinned while
  /// the stream is open.
  void streamOpened() {
    _openStreams++;
    final table = _table;
    if (table != null) _activity(table._now());
  }

  /// A customer stream of this bucket closed.
  void streamClosed() => _openStreams--;

  void _activity(DateTime now) {
    _lastActivity = now;
    _table?._touch(this, now);
  }

  /// Remembers [id] as an unpaid static order of this bucket.
  void addStaticOrder(String id) => _staticOrderIds.add(id);

  /// How many of this bucket's static orders are still unpaid; ids that
  /// [stillUnpaid] says left `awaiting_payment` are dropped.
  int unpaidStatic(bool Function(String id) stillUnpaid) {
    _staticOrderIds.removeWhere((id) => !stillUnpaid(id));
    return _staticOrderIds.length;
  }

  void _prune(Duration window, DateTime now) {
    while (_attempts.isNotEmpty && now.difference(_attempts.first) >= window) {
      _attempts.removeAt(0);
    }
  }

  // Never prints the address it belongs to.
  @override
  String toString() => 'ClientBucket()';
}

/// The address table (decision PS-13): at most [maxEntries] tracked client
/// buckets. An address gets its entry on its first real activity (a counted
/// attempt or a taken stream slot), so a request refused with 429 never
/// adds one or keeps one alive. An entry is dropped only when it had no real
/// activity for a whole [window] and it has no counted unpaid static order and no open customer
/// stream; when the table is full of live entries, every new address shares
/// the one [overflow] bucket (with the same limits). Lost at restart.
class ClientTable {
  ClientTable({
    required this.maxEntries,
    required this.window,
    required this._stillUnpaid,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final int maxEntries;
  final Duration window;
  final bool Function(String orderId) _stillUnpaid;
  final DateTime Function() _now;

  /// Ordered by last real activity, oldest first (an entry is moved to the
  /// end on each counted attempt or taken stream slot).
  final LinkedHashMap<String, ClientBucket> _entries = LinkedHashMap();

  /// The bucket every new address shares while the table is full of live
  /// entries. Never dropped.
  late final ClientBucket overflow = ClientBucket._(_now());

  /// How many addresses are tracked (the overflow bucket not included).
  int get length => _entries.length;

  /// Whether [key] has its own entry.
  bool tracks(String key) => _entries.containsKey(key);

  /// The bucket for [key] at [now]: its own entry when tracked; otherwise
  /// [overflow] when the table is full of live entries, or else a new
  /// bucket that joins the table only on its first real activity (one
  /// stale entry is dropped here when the table is full, so there is room).
  /// Looking a bucket up is not activity: nothing is moved or refreshed.
  /// Call the activity in the same synchronous step as this lookup, so the
  /// room made here is still free.
  ClientBucket bucketFor(String key, DateTime now) {
    final existing = _entries[key];
    if (existing != null) return existing;
    if (_entries.length >= maxEntries && !_dropOneStale(now)) return overflow;
    return ClientBucket._(now, this, key);
  }

  /// [bucket] had real activity at [now]: it moves to the newest end (and
  /// joins the table if it is new; the overflow bucket never does).
  void _touch(ClientBucket bucket, DateTime now) {
    final key = bucket._key;
    if (key == null) return;
    if (_entries.remove(key) == null && _entries.length >= maxEntries) {
      // Only when the activity didn't follow its lookup in one synchronous
      // step; keeps the table at its cap.
      _dropOneStale(now);
    }
    _entries[key] = bucket;
  }

  /// Drops the oldest entry with no real activity in the last [window], no unpaid
  /// static order and no open stream. False when there is none. Entries
  /// are in activity order, so the scan stops at the first recent one; the
  /// only entries skipped are the pinned ones (few: bounded by the stream
  /// and static caps).
  bool _dropOneStale(DateTime now) {
    String? victim;
    for (final MapEntry(:key, :value) in _entries.entries) {
      if (now.difference(value._lastActivity) < window) return false;
      if (value._openStreams > 0) continue;
      if (value.unpaidStatic(_stillUnpaid) > 0) continue;
      victim = key;
      break;
    }
    if (victim == null) return false;
    _entries.remove(victim);
    return true;
  }

  @override
  String toString() => 'ClientTable(${_entries.length} tracked)';
}

/// The global ceiling on `POST /orders` (decision PS-23): at most [limit]
/// per sliding [window], counting stored orders plus requests in flight. A
/// request that passes [refusal] takes a [CeilingSlot] at once; it is
/// either turned into a stored order's slot ([CeilingSlot.commit], kept for
/// the window) or given back ([CeilingSlot.release]). In memory only.
class OrderCeiling {
  OrderCeiling({
    required this.limit,
    required this.window,
    required this.inFlightWait,
    void Function(String line)? log,
  }) : _log = log ?? ((line) => stderr.writeln(line));

  final int limit;
  final Duration window;

  /// The `Retry-After` hint while only requests in flight fill the ceiling
  /// (they end within the body-read deadline).
  final Duration inFlightWait;

  final void Function(String line) _log;
  final List<DateTime> _stored = [];
  int _inFlight = 0;
  DateTime? _loggedAt;

  /// Requests that reserved a slot and are not finished yet.
  int get inFlight => _inFlight;

  /// Stored orders still inside the window at [now].
  int storedIn(DateTime now) {
    _prune(now);
    return _stored.length;
  }

  /// Null when a new request may reserve a slot at [now]; otherwise how
  /// long to wait (and the once-per-window log line is written).
  Duration? refusal(DateTime now) {
    _prune(now);
    if (_stored.length + _inFlight < limit) return null;
    return _refuse(now);
  }

  /// Reserves a slot. Call only right after [refusal] said null, in the
  /// same synchronous step.
  CeilingSlot reserve() {
    _inFlight++;
    return CeilingSlot._(this);
  }

  Duration _refuse(DateTime now) {
    final logged = _loggedAt;
    if (logged == null || now.difference(logged) >= window) {
      _loggedAt = now;
      _log(ceilingReachedLine);
    }
    final waits = [
      if (_stored.isNotEmpty) _stored.first.add(window).difference(now),
      if (_inFlight > 0) inFlightWait,
    ];
    return waits.isEmpty
        ? Duration.zero
        : waits.reduce((a, b) => a < b ? a : b);
  }

  void _prune(DateTime now) {
    while (_stored.isNotEmpty && now.difference(_stored.first) >= window) {
      _stored.removeAt(0);
    }
  }

  @override
  String toString() => 'OrderCeiling($_inFlight in flight)';
}

/// One request's reserved place under the [OrderCeiling].
class CeilingSlot {
  CeilingSlot._(this._ceiling);

  final OrderCeiling _ceiling;
  bool _open = true;

  /// The second check, right before the `INSERT` and in the same
  /// synchronous step: null when fewer than the limit are stored in the
  /// window at [now]; otherwise how long to wait. The slot stays reserved
  /// either way (release it).
  Duration? recheck(DateTime now) {
    _ceiling._prune(now);
    if (_ceiling._stored.length < _ceiling.limit) return null;
    return _ceiling._refuse(now);
  }

  /// The order was stored at [now]: the reservation becomes its slot, kept
  /// for the window. Only once; after it, [release] does nothing.
  void commit(DateTime now) {
    if (!_open) return;
    _open = false;
    _ceiling._inFlight--;
    _ceiling._stored.add(now);
  }

  /// Gives the reservation back (refused later, failed, or the body never
  /// came). Safe to call more than once and after [commit]; it counts once.
  void release() {
    if (!_open) return;
    _open = false;
    _ceiling._inFlight--;
  }

  @override
  String toString() => 'CeilingSlot()';
}
