/// Tries [clipboardApi] first; if it returns false or throws, tries
/// [legacyCopy]. True when either one copied. Never throws.
Future<bool> copyWithFallback(
  String text, {
  required Future<bool> Function(String text) clipboardApi,
  required bool Function(String text) legacyCopy,
}) async {
  try {
    if (await clipboardApi(text)) return true;
  } on Object {
    // Fall through to the legacy way.
  }
  try {
    return legacyCopy(text);
  } on Object {
    return false;
  }
}
