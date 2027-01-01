import 'display_text.dart';

/// Reads `nameTranslations` of a menu item or topping: language code to
/// translated name. Never throws, unlike the other fields: a bad translation
/// must not stop customers from ordering. A missing or malformed value means
/// none; an entry that isn't text, is longer than 100 UTF-16 units or has
/// nothing visible is skipped, and so is `vi`: that is the name itself.
Map<String, String> parseNameTranslations(Object? json) {
  if (json is! Map) return const {};
  final result = <String, String>{};
  for (final MapEntry(:key, :value) in json.entries) {
    if (key is! String ||
        key == 'vi' ||
        value is! String ||
        value.length > 100) {
      continue;
    }
    final shown = displayText(value);
    if (shown.isNotEmpty) result[key] = shown;
  }
  return Map.unmodifiable(result);
}
