import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'copy_text_logic.dart';

/// Copies [text]: the Clipboard API (through Flutter) first, then the older
/// `execCommand('copy')` for pages that aren't a secure context. True when
/// either one copied.
Future<bool> copyText(String text) => copyWithFallback(
  text,
  clipboardApi: _clipboardApi,
  legacyCopy: _legacyCopy,
);

Future<bool> _clipboardApi(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } on Object {
    return false;
  }
}

/// A hidden, read-only `<textarea>` holding [text] is selected and copied
/// with `execCommand('copy')`, then removed, and the focus goes back to the
/// element that had it. Works only during a user gesture (the tap).
bool _legacyCopy(String text) {
  final document = web.document;
  final body = document.body;
  if (body == null) return false;
  final previous = document.activeElement;
  final area = web.HTMLTextAreaElement()
    ..value = text
    ..readOnly = true
    // Out of the tab order and hidden from screen readers.
    ..tabIndex = -1
    ..setAttribute('aria-hidden', 'true');
  area.style
    ..position = 'fixed'
    ..top = '0'
    ..left = '-9999px'
    ..opacity = '0'
    // 16px stops iOS Safari from zooming in on the focused field.
    ..fontSize = '16px';
  body.append(area);
  try {
    area
      ..focus()
      ..select()
      // iOS Safari needs an explicit range.
      ..setSelectionRange(0, text.length);
    return document.execCommand('copy');
  } on Object {
    return false;
  } finally {
    area.remove();
    if (previous != null &&
        previous.isConnected &&
        previous.isA<web.HTMLElement>()) {
      (previous as web.HTMLElement).focus();
    }
  }
}
