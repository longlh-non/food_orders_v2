import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/l10n.dart';
import '../download/image_save.dart' show SaveOutcome;

/// Saves the picture at [imageUrl] under [fileName] and says how it ended.
/// The app uses `image_save.dart`; tests pass a fake.
typedef SaveImage = Future<SaveOutcome> Function(
  String imageUrl,
  String fileName,
);

/// The "Tải mã QR" button, its busy state, the share hint and the snackbars
/// for one picture. Used by the payment page and by the viewer, so both
/// behave the same.
///
/// It only knows the picture's address and file name: nothing about the order.
class QrSaveControls extends StatefulWidget {
  const QrSaveControls({
    super.key,
    required this.url,
    required this.fileName,
    required this.save,
    required this.canShareFiles,
  });

  /// The same-origin picture address the page already checked.
  final String url;
  final String fileName;
  final SaveImage save;

  /// Whether to show the hint about the phone's share menu.
  final bool canShareFiles;

  @override
  State<QrSaveControls> createState() => _QrSaveControlsState();
}

class _QrSaveControlsState extends State<QrSaveControls> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    SaveOutcome outcome;
    try {
      // No await before this call: the share menu needs the tap to be fresh.
      outcome = await widget.save(widget.url, widget.fileName);
    } on Object {
      outcome = SaveOutcome.failed;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final l10n = AppLocalizations.of(context)!;
    final text = switch (outcome) {
      SaveOutcome.downloaded => l10n.paymentStaticSavedToDownloads,
      SaveOutcome.failed => l10n.paymentStaticDownloadFailed,
      // The phone's own menu was the feedback.
      SaveOutcome.shared || SaveOutcome.cancelled => null,
    };
    if (text == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _busy ? null : () => unawaited(_run()),
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download),
          label: Text(l10n.paymentStaticDownload),
        ),
        if (widget.canShareFiles) ...[
          const SizedBox(height: 4),
          Text(
            l10n.paymentStaticSaveShareHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

/// A full-screen, pinch-zoomable view of the payment QR picture.
///
/// It gets the picture address the payment page already checked (from
/// `OrderApiClient.imageUrlForName`) and builds no address of its own: no
/// header, no other source, and no order id, key, item or amount.
class QrImageViewerPage extends StatefulWidget {
  const QrImageViewerPage({
    super.key,
    required this.url,
    required this.fileName,
    required this.imageProvider,
    required this.canSave,
    required this.save,
    required this.canShareFiles,
  });

  final String url;
  final String fileName;
  final ImageProvider Function(String url) imageProvider;

  /// Whether the save button is offered (same answer as on the payment page).
  final bool canSave;
  final SaveImage save;
  final bool canShareFiles;

  @override
  State<QrImageViewerPage> createState() => _QrImageViewerPageState();
}

class _QrImageViewerPageState extends State<QrImageViewerPage> {
  bool _failed = false;

  void _markFailed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) setState(() => _failed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final maxHints = MediaQuery.sizeOf(context).height * 0.35;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text(l10n.paymentStaticQrSemantics)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _failed
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          l10n.customerQrLoadFailed,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    )
                  : InteractiveViewer(
                      minScale: 1,
                      maxScale: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Image(
                          image: widget.imageProvider(widget.url),
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: double.infinity,
                          semanticLabel: l10n.paymentStaticQrSemantics,
                          errorBuilder: (context, error, stackTrace) {
                            _markFailed();
                            return const SizedBox.shrink();
                          },
                        ),
                      ),
                    ),
            ),
            if (!_failed)
              // The hints scroll when the text is huge; the buttons below
              // never do.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHints),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.paymentStaticQrZoomHint,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (widget.canSave && widget.canShareFiles) ...[
                        const SizedBox(height: 8),
                        Text(
                          l10n.paymentStaticSaveShareHint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_failed && widget.canSave) ...[
                    QrSaveControls(
                      url: widget.url,
                      fileName: widget.fileName,
                      save: widget.save,
                      canShareFiles: false,
                    ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.commonClose),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
