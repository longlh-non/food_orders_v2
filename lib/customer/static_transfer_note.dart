import '../shared/counted_names.dart';
import '../shared/models/order.dart';

/// The most characters of the transfer note (QS11).
const maxTransferNoteLength = 50;

const _ellipsis = '...';

/// The transfer content the customer types in their bank app for a
/// no-amount (`bank_transfer_static`) order: the order's items, built here
/// in the app (the backend doesn't know it and the QR image can't carry it).
///
/// - Each line is `quantity name`, with its toppings in brackets after the
///   name: `2 Xoi thit (Them cha x2)`. Lines are joined by `, `.
/// - Accents are removed (`đ` becomes `d`), because many bank apps refuse or
///   mangle them in the transfer content.
/// - Anything that isn't a plain printable ASCII character after that
///   (control characters, line breaks, emoji, other scripts) is dropped and
///   runs of spaces collapse, so a strange item name can't break the line.
/// - At most [maxTransferNoteLength] characters: cut at a whole item and
///   ending with `...`; if the first item alone is too long, it is cut inside
///   and still ends with `...`.
///
/// It is a convenience for staff to match a payment by, not proof of
/// anything. Pure function: no state, no I/O.
String staticTransferNote(List<OrderItem> items) {
  final parts = [for (final item in items) _line(item)];
  final full = parts.join(', ');
  if (full.length <= maxTransferNoteLength) return full;

  const room = maxTransferNoteLength - _ellipsis.length;
  var kept = '';
  for (final part in parts) {
    final next = kept.isEmpty ? part : '$kept, $part';
    if (next.length > room) break;
    kept = next;
  }
  if (kept.isEmpty) {
    // The first item alone doesn't fit: cut inside it.
    kept = parts.first.substring(0, room).trimRight();
  }
  return '$kept$_ellipsis';
}

/// One order line: `quantity name (topping, topping)`, cleaned.
String _line(OrderItem item) {
  final name = plainText(item.name);
  final toppings = countedNames([
    for (final t in item.toppings)
      if (plainText(t.name).isNotEmpty) plainText(t.name),
  ]);
  final head = name.isEmpty ? '${item.quantity}' : '${item.quantity} $name';
  return toppings.isEmpty ? head : '$head (${toppings.join(', ')})';
}

/// [text] without Vietnamese accents, keeping only printable ASCII, with
/// whitespace runs collapsed to one space and trimmed.
String plainText(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final plain = _unaccent[char] ?? char;
    if (plain.length == 1) {
      final unit = plain.codeUnitAt(0);
      if (unit >= 0x20 && unit <= 0x7E) {
        out.write(plain);
        continue;
      }
    }
    // Control characters and line breaks become a space (so words stay
    // apart); everything else that isn't plain ASCII is dropped.
    if (rune < 0x20 || rune == 0x7F || (rune >= 0x80 && rune <= 0x9F)) {
      out.write(' ');
    } else if (rune == 0x2028 || rune == 0x2029 || rune == 0xA0) {
      out.write(' ');
    }
  }
  return out.toString().replaceAll(RegExp(r' {2,}'), ' ').trim();
}

/// Every accented Vietnamese letter (lower and upper case) mapped to its
/// plain letter.
final Map<String, String> _unaccent = () {
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
    'A': 'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴ',
    'E': 'ÈÉẸẺẼÊỀẾỆỂỄ',
    'I': 'ÌÍỊỈĨ',
    'O': 'ÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠ',
    'U': 'ÙÚỤỦŨƯỪỨỰỬỮ',
    'Y': 'ỲÝỴỶỸ',
    'D': 'Đ',
  };
  return {
    for (final entry in groups.entries)
      for (final rune in entry.value.runes)
        String.fromCharCode(rune): entry.key,
  };
}();
