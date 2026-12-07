/// Saves a payment-QR (or other `/api/images/<file>`) picture: the phone's
/// share menu first (Web Share with files, where the browser and a secure
/// page allow it), then today's download into the browser's downloads.
///
/// Conditional export like `image_download.dart`: the Dart VM gets the stub
/// (saves nothing), so `package:web` is never compiled by `flutter test`.
/// Call [prepareImage] when the picture is shown and [saveImage] straight
/// from the tap handler, so the share starts while the tap is still fresh.
library;

export 'image_save_logic.dart' show SaveOutcome;
export 'image_save_stub.dart'
    if (dart.library.js_interop) 'image_save_web.dart';
