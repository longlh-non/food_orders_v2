import 'package:flutter/services.dart';

/// Non-web: the platform clipboard only, no fallback. True when it copied.
Future<bool> copyText(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } on Object {
    return false;
  }
}
