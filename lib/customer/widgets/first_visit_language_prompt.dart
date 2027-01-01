import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/locale_controller.dart';
import '../../shared/widgets/language_picker.dart';

/// Shows [child] and, on the first visit, a dialog on top of it that asks
/// which language to use.
///
/// "First visit" is [LocaleController.needsChoice]: this browser has no saved
/// language. One tap on a language picks it and closes the dialog. Closing it
/// any other way keeps the current language (Vietnamese) and saves that, so
/// the question is not asked again. The globe button changes it later.
class FirstVisitLanguagePrompt extends StatefulWidget {
  const FirstVisitLanguagePrompt({
    super.key,
    required this.child,
    this.controller,
  });

  final Widget child;

  /// For tests; the app uses [LocaleController.instance].
  final LocaleController? controller;

  @override
  State<FirstVisitLanguagePrompt> createState() =>
      _FirstVisitLanguagePromptState();
}

class _FirstVisitLanguagePromptState extends State<FirstVisitLanguagePrompt> {
  @override
  void initState() {
    super.initState();
    // A dialog needs the Navigator, so it waits for the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask()));
  }

  Future<void> _ask() async {
    final controller = widget.controller ?? LocaleController.instance;
    if (!mounted || !controller.needsChoice) return;
    final picked = await showDialog<Locale>(
      context: context,
      builder: (_) => _LanguageDialog(current: controller.locale),
    );
    // Closed without a pick: keep and save the current language.
    controller.setLocale(picked ?? controller.locale);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The list of languages, each by its own name, with [current] marked.
class _LanguageDialog extends StatelessWidget {
  const _LanguageDialog({required this.current});

  /// Fixed, not an ARB string: no language has been chosen yet.
  static const _title = 'Chọn ngôn ngữ / Choose your language';

  final Locale current;

  @override
  Widget build(BuildContext context) => SimpleDialog(
    semanticLabel: _title,
    title: const Row(
      children: [
        Icon(Icons.language),
        SizedBox(width: 12),
        Expanded(child: Text(_title)),
      ],
    ),
    children: [
      for (final locale in LocaleController.supported)
        ListTile(
          minTileHeight: 48,
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          selected: locale == current,
          title: Text(
            languageNativeNames[locale.languageCode] ?? locale.languageCode,
          ),
          trailing: locale == current ? const Icon(Icons.check) : null,
          onTap: () => Navigator.of(context).pop(locale),
        ),
    ],
  );
}
