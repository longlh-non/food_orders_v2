import 'package:http/http.dart' as http;

import 'image_download_rules.dart';

/// What one successful fetch returns: the bytes and the server's own
/// `Content-Type`, if it sent one.
typedef FetchedImage = ({List<int> bytes, String? contentType});

/// The orchestration behind `image_download_web.dart`'s `saveImageFile`,
/// kept free of `package:web` so it can be tested on the Dart VM with a
/// fake [fetch] and a fake [save]. [fetch] defaults to a real same-origin
/// HTTP GET; [save] has no platform-independent default and is always
/// given by the caller (the real browser Blob-and-link download on web,
/// a recording fake in tests).
///
/// Refuses (returns false, never throws) anything that isn't shaped like
/// a same-origin `/api/images/<file>` path ([isSameOriginImagePath]) --
/// [fileName] is checked by the same rule, via [mimeForFileName], so a
/// future caller can't pass a [fileName] that doesn't match [imageUrl]'s
/// own picture-name shape -- any fetch failure (network error, non-200,
/// an empty body), and any reply whose type isn't one of the three the
/// server ever actually serves: the server's own `Content-Type` wins when
/// it is exactly one of those three, otherwise the type guessed from
/// [fileName]'s extension; if neither gives one, nothing is saved.
Future<bool> downloadImage(
  String imageUrl,
  String fileName, {
  Future<FetchedImage?> Function(String url)? fetch,
  required void Function(List<int> bytes, String fileName, String mimeType)
  save,
}) async {
  final image = await fetchCheckedImage(imageUrl, fileName, fetch: fetch);
  if (image == null) return false;
  try {
    save(image.bytes, image.fileName, image.mimeType);
  } on Object {
    // [save] is a browser DOM call on web (Blob/anchor construction); this
    // function's contract is "never throws", so a failure there is also
    // just a failed download, not an exception for the caller to handle.
    return false;
  }
  return true;
}

/// A picture that passed every check in [fetchCheckedImage]: the bytes
/// exactly as served, the file name (always the url's last path segment)
/// and one of the three trusted image types.
typedef CheckedImage = ({List<int> bytes, String fileName, String mimeType});

/// The one checked fetch shared by the download and the share. Returns
/// null (never throws) for anything that isn't a same-origin
/// `/api/images/<picture-name>` path ([isSameOriginImagePath]), for a
/// [fileName] that isn't that path's last segment, any fetch failure
/// (network error, non-200, empty body) and a type that can't be resolved.
/// The fetch takes only the url, so no caller can add a header to it.
Future<CheckedImage?> fetchCheckedImage(
  String imageUrl,
  String fileName, {
  Future<FetchedImage?> Function(String url)? fetch,
}) async {
  if (!isSameOriginImagePath(imageUrl) ||
      mimeForFileName(fileName) == null ||
      imageUrl.substring(imageUrl.lastIndexOf('/') + 1) != fileName) {
    return null;
  }
  FetchedImage? fetched;
  try {
    fetched = await (fetch ?? _fetch)(imageUrl);
  } on Object {
    // A caller-supplied [fetch] (tests) might throw directly rather than
    // completing with null, like the real default [_fetch] does.
    return null;
  }
  if (fetched == null) return null;
  final mime = _resolveMime(fetched.contentType, fileName);
  if (mime == null) return null;
  return (bytes: fetched.bytes, fileName: fileName, mimeType: mime);
}

Future<FetchedImage?> _fetch(String url) async {
  final http.Response response;
  try {
    response = await http.get(Uri.parse(url));
  } on Object {
    return null;
  }
  if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
  return (
    bytes: response.bodyBytes,
    contentType: response.headers['content-type'],
  );
}

/// The three types the backend's `GET /images/{file}` ever actually sends
/// (`backend/lib/images_api.dart`): the only declared types this trusts,
/// so a misconfigured or compromised server can't widen what gets handed
/// to the browser as a download (e.g. `image/svg+xml`, which can embed a
/// script) just by naming it in a header.
const _trustedImageTypes = {'image/png', 'image/jpeg', 'image/webp'};

/// The server's declared type when it's trimmed of any `; charset=...`
/// parameter and is one of [_trustedImageTypes], else the type guessed
/// from [fileName]'s extension (never null here: the caller already
/// refused a [fileName] that [mimeForFileName] can't map).
String? _resolveMime(String? contentType, String fileName) {
  final declared = contentType?.split(';').first.trim().toLowerCase();
  if (declared != null && _trustedImageTypes.contains(declared)) {
    return declared;
  }
  return mimeForFileName(fileName);
}
