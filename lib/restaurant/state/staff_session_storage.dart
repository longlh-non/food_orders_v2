/// Remembers the staff session token in this browser (restaurant origin
/// only), so a reload doesn't sign staff out.
///
/// Conditional export, the same shape as `lib/shared/locale_storage.dart`:
/// `flutter test` (Dart VM) gets the stub, which stores nothing, so
/// `package:web` is never compiled there; web builds get the real
/// `localStorage` version.
///
/// Call [readStoredStaffSession] at start-up and [writeStoredStaffSession]
/// whenever the session changes. Both are safe to call on any platform.
library;

export 'staff_session_storage_stub.dart'
    if (dart.library.js_interop) 'staff_session_storage_web.dart';
