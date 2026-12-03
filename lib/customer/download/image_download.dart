/// Downloads a payment-QR (or other `/api/images/<file>`) picture as a
/// file in the browser's downloads, saving the bytes exactly as served —
/// no decoding, no re-drawing, no resizing.
///
/// Conditional export, the same shape as `lib/shared/chime.dart` and
/// `lib/restaurant/download/save_file.dart`: `flutter test` (Dart VM) gets
/// the stub, which never saves anything, so `package:web` is never
/// compiled there; web builds get the real browser download.
///
/// Call [saveImageFile] from UI code; check [canSaveImage] first to decide
/// whether to show the download button at all.
library;

export 'image_download_stub.dart'
    if (dart.library.js_interop) 'image_download_web.dart';
