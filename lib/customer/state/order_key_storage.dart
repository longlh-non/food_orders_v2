/// Remembers the customer's `{id, key}` order pairs in this browser (customer
/// origin only), so a reload keeps "Đơn của bạn".
///
/// Conditional export, the same shape as `lib/shared/locale_storage.dart`:
/// `flutter test` (Dart VM) gets the stub, which stores nothing, so
/// `package:web` is never compiled there; web builds get the real
/// `localStorage` version. The keys are secrets: only this file's two
/// functions touch them, and nothing logs them.
///
/// Call [readStoredOrderKeys] at start-up and [writeStoredOrderKeys] whenever
/// the list changes. Both are safe to call on any platform.
library;

export 'order_key_storage_logic.dart' show StoredOrderKey;
export 'order_key_storage_stub.dart'
    if (dart.library.js_interop) 'order_key_storage_web.dart';
