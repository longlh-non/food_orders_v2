/// Pure helpers for `image_download_logic.dart`, kept free of any
/// platform-specific import so they can be tested on the Dart VM
/// (`flutter test`), unlike `image_download_web.dart`.
library;

/// The exact shape `OrderApiClient.imageUrlFor` and the `staticQrImage`
/// file name produce: `/api/images/<picture-name>`, the same picture-name
/// rule as `menuImageName` in `lib/shared/models/menu_item.dart`. A
/// relative, scheme-less path like this is always resolved by the browser
/// against the current page's own origin, so requiring exactly this shape
/// is what keeps a download same-origin only: a crafted `https://...`,
/// `//host/...`, `javascript:` or `data:` value can never match, and is
/// refused before anything is fetched.
final _imagePath = RegExp(
  r'^/api/images/[a-z0-9][a-z0-9-]{0,63}\.(jpg|jpeg|png|webp)$',
);

/// True only for a same-origin `/api/images/<picture-name>` path.
bool isSameOriginImagePath(String url) => _imagePath.hasMatch(url);

/// The image MIME type for a picture file name, guessed from its
/// extension, or null for anything else (so the caller refuses it rather
/// than guessing further).
String? mimeForFileName(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0) return null;
  switch (fileName.substring(dot + 1).toLowerCase()) {
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'webp':
      return 'image/webp';
    default:
      return null;
  }
}
