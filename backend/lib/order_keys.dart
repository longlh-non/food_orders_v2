import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';

import 'order_limits.dart';

/// The header a per-order customer route (`switch-to-cash`, `renew-payment`,
/// `payment-qr`) takes the order's customer key in. Never the URL (it is
/// logged) and never `Authorization` (the proxies strip it).
const orderKeyHeader = 'x-order-key';

/// The header `GET /my-orders` and `GET /my-orders/stream` take the
/// customer's keys in, comma-separated.
const orderKeysHeader = 'x-order-keys';

/// Most keys one `X-Order-Keys` header may list.
const maxOrderKeysPerRequest = 20;

/// Length of a key: 32 bytes as base64url without padding.
const orderKeyLength = 43;

/// The fixed 400 text for a bad `X-Order-Keys` header. Never echoes it.
const badOrderKeysMessage =
    'X-Order-Keys must list 1 to 20 different order keys';

final _wellFormedKey = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// A new customer order key: 32 bytes from [random] (the server passes
/// `Random.secure()`), written as base64url without padding (43
/// characters). Never derived from the order, the clock or the request.
String newOrderKey(Random random) {
  final bytes = [for (var i = 0; i < 32; i++) random.nextInt(256)];
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Whether [key] has the shape of a key (43 base64url characters). A
/// well-formed key still has to match a stored hash to open anything.
bool isWellFormedOrderKey(String key) => _wellFormedKey.hasMatch(key);

/// What is stored for [key] in `orders.customer_key_hash`: its SHA-256, as
/// lower-case hex. The key itself is never stored.
String hashOrderKey(String key) => sha256.convert(utf8.encode(key)).toString();

/// The single `X-Order-Key` of [req], or null when it is missing, repeated
/// or malformed. The value is never logged or echoed.
String? orderKeyOf(Request req) {
  final values = req.headersAll[orderKeyHeader];
  if (values == null || values.length != 1) return null;
  final key = values.single;
  return isWellFormedOrderKey(key) ? key : null;
}

/// The keys of [req]'s `X-Order-Keys` header: 1 to [maxOrderKeysPerRequest]
/// well-formed keys separated by `,` (no blanks, no spaces), each listed
/// once, in one header. Null for anything else (the route answers 400 with
/// [badOrderKeysMessage]).
List<String>? orderKeysOf(Request req) {
  final values = req.headersAll[orderKeysHeader];
  if (values == null || values.length != 1) return null;
  final keys = values.single.split(',');
  if (keys.isEmpty || keys.length > maxOrderKeysPerRequest) return null;
  if (!keys.every(isWellFormedOrderKey)) return null;
  if (keys.toSet().length != keys.length) return null;
  return keys;
}

/// Default caps on open `GET /my-orders/stream` connections (decision
/// PS-16).
const defaultMaxCustomerStreamsPerOrder = 3;
const defaultMaxCustomerStreams = 200;
const defaultMaxCustomerStreamsPerClient = 32;

/// The counters behind the caps on open customer streams (PS-16): at most
/// [maxPerOrder] open streams may list any one order, at most [maxPerClient]
/// may be open per client address (the backstop, counted on the address
/// table's [ClientBucket], so the overflow bucket shares one count), and at
/// most [maxTotal] may be open in all. Every cap is checked in [tryOpen] and
/// nowhere else.
///
/// Held in memory; one instance per `OrdersApi`.
class CustomerStreamSlots {
  CustomerStreamSlots({
    this.maxPerOrder = defaultMaxCustomerStreamsPerOrder,
    this.maxTotal = defaultMaxCustomerStreams,
    this.maxPerClient = defaultMaxCustomerStreamsPerClient,
  });

  final int maxPerOrder;
  final int maxTotal;
  final int maxPerClient;

  final Map<String, int> _perOrder = {};
  int _total = 0;

  /// How many customer streams are open now.
  int get openStreams => _total;

  /// How many open customer streams list the order [id].
  int openFor(String id) => _perOrder[id] ?? 0;

  /// Takes a slot for a stream listing [orderIds] from [client] (the
  /// address table's bucket of the caller; null = no per-address count),
  /// or returns null when a cap is already reached (nothing is counted
  /// then). The slot must be released exactly once, when the stream closes.
  CustomerStreamSlot? tryOpen(Set<String> orderIds, {ClientBucket? client}) {
    if (_total >= maxTotal) return null;
    for (final id in orderIds) {
      if (openFor(id) >= maxPerOrder) return null;
    }
    if (client != null && client.openStreams >= maxPerClient) return null;
    _total++;
    for (final id in orderIds) {
      _perOrder[id] = openFor(id) + 1;
    }
    if (client != null) client.streamOpened();
    return CustomerStreamSlot._(this, Set.of(orderIds), client);
  }

  void _release(Set<String> orderIds, ClientBucket? client) {
    if (client != null) client.streamClosed();
    _total--;
    for (final id in orderIds) {
      final left = openFor(id) - 1;
      if (left > 0) {
        _perOrder[id] = left;
      } else {
        _perOrder.remove(id);
      }
    }
  }

  @override
  String toString() => 'CustomerStreamSlots($_total open)';
}

/// One open customer stream's place in [CustomerStreamSlots].
class CustomerStreamSlot {
  CustomerStreamSlot._(this._slots, this._orderIds, this._client);

  final CustomerStreamSlots _slots;
  final Set<String> _orderIds;
  final ClientBucket? _client;
  bool _released = false;

  /// Gives the place back. Safe to call more than once; only the first call
  /// counts.
  void release() {
    if (_released) return;
    _released = true;
    _slots._release(_orderIds, _client);
  }

  @override
  String toString() => 'CustomerStreamSlot()';
}
