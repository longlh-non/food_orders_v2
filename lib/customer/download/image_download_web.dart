import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'image_download_logic.dart';

/// True on web: downloads are possible here.
bool get canSaveImage => true;

/// Fetches [imageUrl] and hands the bytes to the browser as a download
/// saved under [fileName]. See [downloadImage] for the exact rules (same
/// origin only, image type only); this is just that logic wired to the
/// real browser Blob-and-link download.
Future<bool> saveImageFile(String imageUrl, String fileName) =>
    downloadImage(imageUrl, fileName, save: saveBytesAsDownload);

/// Hands [bytes] to the browser as a download named [fileName]: a `Blob`,
/// a temporary hidden link that is clicked once, then cleaned up (same
/// approach as `lib/restaurant/download/save_file_web.dart`).
void saveBytesAsDownload(List<int> bytes, String fileName, String mimeType) {
  final blob = web.Blob(
    [Uint8List.fromList(bytes).toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body!.append(link);
  link.click();
  link.remove();
  // Released a moment later: some Safari versions cancel the download when
  // the address disappears right after the click.
  Timer(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
}
