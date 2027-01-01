// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/counted_names.dart';
import '../../shared/l10n.dart';
import '../state/cart.dart';

/// The translation in small print under a Vietnamese menu name, which is the
/// main name in every language. Takes no space when it would repeat that name
/// ([vietnamese]): in Vietnamese, or without a translation.
class TranslatedName extends StatelessWidget {
  const TranslatedName(
    this.translated, {
    super.key,
    required this.vietnamese,
    this.maxLines,
  });

  /// For a cart line: the dish with its toppings in brackets, for example
  /// "Sticky rice with pork (Extra pork roll x2)". Shown when the dish or any
  /// topping has a translation. With [quantity] above 1, a repeated topping
  /// says "per dish"; both texts do, so it makes no difference between them.
  factory TranslatedName.ofLine(
    CartLine line,
    int quantity,
    AppLocalizations l10n,
  ) {
    final each = quantity > 1 ? l10n.toppingAmountEach : null;
    String text(String dish, Iterable<String> toppings) => toppings.isEmpty
        ? dish
        : '$dish (${countedNames(toppings, each: each).join(', ')})';
    final code = l10n.localeName;
    return TranslatedName(
      text(line.item.nameFor(code), line.toppings.map((t) => t.nameFor(code))),
      vietnamese: text(line.item.name, line.toppings.map((t) => t.name)),
    );
  }

  final String translated;

  /// Only compared with [translated], never shown here.
  final String vietnamese;

  /// Longer text is cut with "..."; null lets it wrap.
  final int? maxLines;

  static TextStyle? style(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (translated == vietnamese) return const SizedBox.shrink();
    return Text(
      translated,
      style: style(context),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
