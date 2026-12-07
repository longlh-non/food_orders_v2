import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'image_download_logic.dart';
import 'image_download_web.dart' show saveBytesAsDownload;
import 'image_save_logic.dart';

final ImageSaver _saver = ImageSaver(
  canShareFiles: _canShareFiles,
  shareFiles: _shareFiles,
  download: _download,
);

/// Fetches and checks the picture ahead of the tap (see [ImageSaver]).
Future<void> prepareImage(String imageUrl, String fileName) =>
    _saver.prepareImage(imageUrl, fileName);

/// Share menu first, today's download as the fallback. Call it straight
/// from the tap handler.
Future<SaveOutcome> saveImage(String imageUrl, String fileName) =>
    _saver.saveImage(imageUrl, fileName);

web.File _fileOf(CheckedImage image) => web.File(
  [Uint8List.fromList(image.bytes).toJS].toJS,
  image.fileName,
  web.FilePropertyBag(type: image.mimeType),
);

/// Files only: no url, text or title, so nothing about the order is shared.
web.ShareData _dataOf(CheckedImage image) =>
    web.ShareData(files: [_fileOf(image)].toJS);

/// True on a secure page whose browser has `navigator.canShare`. It cannot
/// test a real file without one; [_canShareFiles] still checks at save time.
bool get canShareFiles {
  try {
    if (!web.window.isSecureContext) return false;
    final nav = web.window.navigator as JSObject;
    return nav.hasProperty('canShare'.toJS).toDart &&
        nav['canShare'].typeofEquals('function');
  } on Object {
    return false;
  }
}

bool _canShareFiles(CheckedImage image) {
  try {
    if (!web.window.isSecureContext) return false;
    // A missing canShare throws a TypeError here, caught below.
    return web.window.navigator.canShare(_dataOf(image));
  } on Object {
    return false;
  }
}

Future<void> _shareFiles(CheckedImage image) async {
  try {
    await web.window.navigator.share(_dataOf(image)).toDart;
  } on Object catch (e) {
    if (_isAbort(e)) throw const ShareCancelled();
    rethrow;
  }
}

/// True for the browser's `AbortError` (the customer closed the menu).
/// Reads the `name` property of whatever was thrown, so it does not rely on
/// the value being a `DOMException`. Any failure means "not an abort".
bool _isAbort(Object error) {
  try {
    final js = error as JSObject;
    final name = js.getProperty<JSAny?>('name'.toJS);
    return name.isA<JSString>() && (name as JSString).toDart == 'AbortError';
  } on Object {
    return false;
  }
}

bool _download(CheckedImage image) {
  try {
    saveBytesAsDownload(image.bytes, image.fileName, image.mimeType);
    return true;
  } on Object {
    return false;
  }
}
