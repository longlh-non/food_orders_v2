import 'dart:convert';

/// The `localStorage` key, customer origin only.
const orderKeysStorageKey = 'food_orders_customer_orders';

/// At most this many `{id, key}` pairs are kept (the server's limit for one
/// `X-Order-Keys` header).
const maxStoredOrderKeys = 20;

final _wellFormedKey = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// Whether [key] has the shape of a customer key: 43 base64url characters.
bool isWellFormedOrderKey(String key) => _wellFormedKey.hasMatch(key);

/// Whether [id] can be an order id: non-empty, at most 64 characters.
bool isWellFormedOrderId(String id) => id.isNotEmpty && id.length <= 64;

/// One order this browser placed and the secret key that opens it.
///
/// The key is a secret: [toString] never shows it.
class StoredOrderKey {
  const StoredOrderKey(this.id, this.key);

  final String id;
  final String key;

  Map<String, String> toJson() => {'id': id, 'key': key};

  @override
  String toString() => 'StoredOrderKey($id)';
}

/// [pairs] without the malformed ones (a bad id or key shape), without a
/// repeated id or key (the server answers 400 for the same key twice), and
/// cut to the newest [maxStoredOrderKeys] (the list is oldest first).
List<StoredOrderKey> cleanOrderKeys(Iterable<StoredOrderKey> pairs) {
  final ids = <String>{};
  final keys = <String>{};
  final kept = <StoredOrderKey>[];
  // Newest wins on a repeat, so walk from the end.
  for (final pair in pairs.toList().reversed) {
    if (!isWellFormedOrderId(pair.id) || !isWellFormedOrderKey(pair.key)) {
      continue;
    }
    if (ids.contains(pair.id) || keys.contains(pair.key)) continue;
    ids.add(pair.id);
    keys.add(pair.key);
    kept.add(pair);
    if (kept.length == maxStoredOrderKeys) break;
  }
  return kept.reversed.toList();
}

/// What [parseStoredOrderKeys] found.
class ParsedOrderKeys {
  const ParsedOrderKeys(this.keys, {required this.dirty});

  /// The usable pairs, oldest first.
  final List<StoredOrderKey> keys;

  /// True when something was skipped, so the stored text should be rewritten.
  final bool dirty;
}

/// Reads the stored text. Returns null when [raw] isn't a JSON list at all
/// (the caller removes it); entries of the wrong shape are skipped.
ParsedOrderKeys? parseStoredOrderKeys(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (decoded is! List) return null;
  final pairs = <StoredOrderKey>[];
  for (final entry in decoded) {
    if (entry is Map && entry['id'] is String && entry['key'] is String) {
      pairs.add(StoredOrderKey(entry['id'] as String, entry['key'] as String));
    }
  }
  final cleaned = cleanOrderKeys(pairs);
  return ParsedOrderKeys(cleaned, dirty: cleaned.length != decoded.length);
}

/// The text to store for [pairs].
String encodeStoredOrderKeys(List<StoredOrderKey> pairs) =>
    jsonEncode([for (final pair in pairs) pair.toJson()]);
