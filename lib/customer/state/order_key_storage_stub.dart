import 'order_key_storage_logic.dart';

/// Non-web fallback: nothing is remembered.
List<StoredOrderKey> readStoredOrderKeys() => const [];

/// Non-web fallback: does nothing.
void writeStoredOrderKeys(List<StoredOrderKey> pairs) {}
