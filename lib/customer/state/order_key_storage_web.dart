import 'package:web/web.dart' as web;

import 'order_key_storage_logic.dart';

/// The stored pairs, oldest first, or an empty list when nothing is saved,
/// the browser refuses access, or the value is unreadable. An unreadable
/// value is removed and one with bad entries is rewritten without them (a
/// script on this origin can write `localStorage`, so every entry is checked
/// again); a browser that refuses that is ignored.
List<StoredOrderKey> readStoredOrderKeys() {
  final String? raw;
  try {
    raw = web.window.localStorage.getItem(orderKeysStorageKey);
  } on Object {
    return const [];
  }
  if (raw == null) return const [];
  final parsed = parseStoredOrderKeys(raw);
  if (parsed == null) {
    writeStoredOrderKeys(const []);
    return const [];
  }
  if (parsed.dirty) writeStoredOrderKeys(parsed.keys);
  return parsed.keys;
}

/// Saves [pairs], or removes the value when the list is empty. A browser that
/// refuses the write is ignored: the list then lives only until reload.
void writeStoredOrderKeys(List<StoredOrderKey> pairs) {
  try {
    if (pairs.isEmpty) {
      web.window.localStorage.removeItem(orderKeysStorageKey);
    } else {
      web.window.localStorage.setItem(
        orderKeysStorageKey,
        encodeStoredOrderKeys(cleanOrderKeys(pairs)),
      );
    }
  } on Object {
    // Storage blocked or full: keep working without persistence.
  }
}
