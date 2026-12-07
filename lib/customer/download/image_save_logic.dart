import 'image_download_logic.dart';

/// How a save ended. [cancelled] means the customer closed the share menu
/// (nothing is downloaded then); [failed] means nothing could be saved.
enum SaveOutcome { shared, cancelled, downloaded, failed }

/// Thrown by the web layer's `shareFiles` when the customer closed the
/// share menu (the browser's `AbortError`), so this file never sees a JS
/// type.
class ShareCancelled implements Exception {
  const ShareCancelled();
}

/// (The real web `shareFiles` is `async`, so it can never throw
/// [ShareCancelled] synchronously; a fake that does is sent to the download
/// by the `try` below, which only tests can reach.)
///
/// Shares [image] through the phone's share menu when [canShareFiles] says
/// it can, otherwise (or when sharing fails for a reason other than the
/// customer closing the menu) downloads it. Never throws.
///
/// [shareFiles] is called synchronously, before any `await`: browsers only
/// open the share menu while the tap is fresh.
Future<SaveOutcome> saveCheckedImage(
  CheckedImage image, {
  required bool Function(CheckedImage) canShareFiles,
  required Future<void> Function(CheckedImage) shareFiles,
  required bool Function(CheckedImage) download,
}) {
  Future<void>? sharing;
  try {
    if (canShareFiles(image)) sharing = shareFiles(image);
  } on Object {
    sharing = null;
  }
  return _finish(image, sharing, download);
}

Future<SaveOutcome> _finish(
  CheckedImage image,
  Future<void>? sharing,
  bool Function(CheckedImage) download,
) async {
  if (sharing != null) {
    try {
      await sharing;
      return SaveOutcome.shared;
    } on ShareCancelled {
      return SaveOutcome.cancelled;
    } on Object {
      // Any other share failure: fall back to the download below.
    }
  }
  try {
    return download(image) ? SaveOutcome.downloaded : SaveOutcome.failed;
  } on Object {
    return SaveOutcome.failed;
  }
}

/// Keeps one checked picture in memory so the tap can share it at once.
/// The cache key is both url and file name; a different pair replaces it
/// and a failed fetch is never cached.
class ImageSaver {
  ImageSaver({
    required this.canShareFiles,
    required this.shareFiles,
    required this.download,
    this.fetch,
  });

  final bool Function(CheckedImage) canShareFiles;
  final Future<void> Function(CheckedImage) shareFiles;
  final bool Function(CheckedImage) download;
  final Future<FetchedImage?> Function(String url)? fetch;

  String? _url;
  String? _name;
  CheckedImage? _image;

  // The newest request that is still running, and a counter so that only
  // the latest request may write the cache ("latest request wins").
  String? _pendingUrl;
  String? _pendingName;
  Future<CheckedImage?>? _pending;
  int _latest = 0;

  Future<void> prepareImage(String url, String fileName) async {
    await _load(url, fileName);
  }

  Future<CheckedImage?> _load(String url, String fileName) {
    if (_image != null && _url == url && _name == fileName) {
      // A cache hit is the newest request: an older fetch must not replace it.
      _latest++;
      _pending = null;
      return Future.value(_image);
    }
    // The same pair is already being fetched: reuse it, no second fetch.
    if (_pending != null && _pendingUrl == url && _pendingName == fileName) {
      return _pending!;
    }
    final id = ++_latest;
    final future = _fetch(url, fileName, id);
    _pendingUrl = url;
    _pendingName = fileName;
    _pending = future;
    return future;
  }

  Future<CheckedImage?> _fetch(String url, String fileName, int id) async {
    final image = await fetchCheckedImage(url, fileName, fetch: fetch);
    if (id == _latest) {
      _pending = null;
      if (image != null) {
        _url = url;
        _name = fileName;
        _image = image;
      }
    }
    return image;
  }

  Future<SaveOutcome> saveImage(String url, String fileName) {
    final prepared = (_url == url && _name == fileName) ? _image : null;
    if (prepared != null) {
      // No await before this call: the share starts inside the tap.
      return saveCheckedImage(
        prepared,
        canShareFiles: canShareFiles,
        shareFiles: shareFiles,
        download: download,
      );
    }
    return _fetchThenSave(url, fileName);
  }

  Future<SaveOutcome> _fetchThenSave(String url, String fileName) async {
    final image = await _load(url, fileName);
    if (image == null) return SaveOutcome.failed;
    return saveCheckedImage(
      image,
      canShareFiles: canShareFiles,
      shareFiles: shareFiles,
      download: download,
    );
  }
}
