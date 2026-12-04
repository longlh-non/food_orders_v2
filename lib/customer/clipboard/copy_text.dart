/// Copies a short text to the clipboard, also on a plain `http://` page.
///
/// Flutter web's `Clipboard.setData` uses only the browser's async Clipboard
/// API (`navigator.clipboard`), which browsers offer only on secure pages
/// (`https://`, `localhost`). On `http://customer.local` it is missing, so
/// the web version falls back to the older `document.execCommand('copy')` on
/// a hidden, selected `<textarea>`.
///
/// Conditional export, the same shape as `../download/image_download.dart`:
/// `flutter test` (Dart VM) gets the stub (plain `Clipboard.setData`, no
/// fallback), so `package:web` is never compiled there.
///
/// Call [copyText] straight from a tap handler: the fallback only works
/// during a user gesture.
library;

export 'copy_text_stub.dart' if (dart.library.js_interop) 'copy_text_web.dart';
