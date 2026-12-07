import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../../shared/api/order_api_client.dart';
import '../../shared/l10n.dart';
import '../../shared/models/order.dart';
import '../../shared/money.dart';
import '../api/payment_client.dart';
import '../clipboard/copy_text.dart' as clipboard;
import '../download/image_download.dart' as download;
import '../download/image_save.dart' as image_save;
import '../state/my_orders.dart';
import '../static_transfer_note.dart';
import 'qr_image_viewer_page.dart';

export 'qr_image_viewer_page.dart' show SaveImage;

/// Fetches and checks the picture ahead of the tap, so the share menu can
/// open at once. The app uses `image_save.dart`; tests pass a fake.
typedef PrepareImage = Future<void> Function(String imageUrl, String fileName);

/// Puts [text] on the clipboard; false when it couldn't. The app uses
/// `copy_text.dart` (with the `http://` fallback); tests pass a fake.
typedef CopyText = Future<bool> Function(String text);

/// The payment page for a no-amount transfer (`bank_transfer_static`): the
/// owner's message with the amount, the owner's QR picture, a "Tải mã QR"
/// download, the transfer note to type (with a copy button), and a way to
/// switch to cash.
///
/// Unlike `PaymentQrPage` (the suspended QR-with-amount flow) there is no
/// deadline, no countdown and no renew: a static order waits until staff act.
/// The page shows no bank name, account number or account holder.
///
/// It watches the order in [MyOrders] and follows any change staff
/// make: paid / preparing / finished shows "payment received", a switch to
/// cash the cash view, `cancelled` a plain cancelled view, and a move back to
/// `awaiting_payment` the QR again. The amount is the stored order's total,
/// never recomputed from a cart. The QR picture is the file named by
/// `staticQrImage` from `GET /payment-info`, read once when the page opens
/// (and again on Retry), and its address comes only from
/// [OrderApiClient.imageUrlForName].
class StaticQrPaymentPage extends StatefulWidget {
  const StaticQrPaymentPage({
    super.key,
    required this.orderId,
    this.paymentClient,
    this.canSaveImage,
    this.saveImage,
    this.prepareImage,
    this.canShareFiles,
    this.copyText,
    this.imageProvider,
  });

  final String orderId;

  /// Tests pass a fake; the app makes (and closes) its own.
  final PaymentClient? paymentClient;

  /// Whether the "Tải mã QR" button is offered. Defaults to the platform's
  /// answer (web only).
  final bool? canSaveImage;

  /// Saves the picture (share menu, else download). Defaults to
  /// `image_save.dart`'s `saveImage`.
  final SaveImage? saveImage;

  /// Prepares the picture once it is shown. Defaults to `image_save.dart`.
  final PrepareImage? prepareImage;

  /// Whether the browser can share files (for the hint under the button).
  /// Defaults to the save module's `canShareFiles` (true only on a secure page
  /// whose browser has `navigator.canShare`).
  final bool? canShareFiles;

  /// Copies the transfer note. Defaults to `copy_text.dart`.
  final CopyText? copyText;

  /// Turns the picture address into an image. Defaults to [NetworkImage];
  /// tests pass an in-memory image.
  final ImageProvider Function(String url)? imageProvider;

  @override
  State<StaticQrPaymentPage> createState() => _StaticQrPaymentPageState();
}

/// Why the last switch to cash didn't go through.
enum _Notice { failed, changed }

class _StaticQrPaymentPageState extends State<StaticQrPaymentPage> {
  static const _requestTimeout = Duration(seconds: 15);

  final _repo = MyOrders.instance;
  PaymentClient? _ownClient;
  late final PaymentClient _client =
      widget.paymentClient ?? (_ownClient = PaymentClient());

  /// The picture's file name, once `GET /payment-info` answered with one.
  String? _imageName;
  bool _loadingInfo = true;

  /// The info fetch failed, the server has no static QR, or the picture
  /// failed to load.
  bool _qrUnavailable = false;

  /// Bumped by Retry, so the picture is fetched again.
  int _attempt = 0;

  /// The attempt whose picture has been drawn (tappable, prepared).
  int? _loadedAttempt;

  /// Drops answers of info requests that were replaced meanwhile.
  int _infoToken = 0;

  bool _busy = false;
  _Notice? _notice;
  bool _copied = false;

  /// The server answered 404 for the key this browser holds: the order is
  /// not on this device.
  bool _notFoundHere = false;

  /// The last copy failed in every way: show the "type it" text.
  bool _copyFailed = false;

  Order? get _order {
    for (final order in _repo.orders) {
      if (order.id == widget.orderId) return order;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _snapshot = _snapshotOf(_order);
    _repo.addListener(_onRepoChanged);
    unawaited(_loadInfo(initial: true));
  }

  @override
  void dispose() {
    _repo.removeListener(_onRepoChanged);
    _infoToken++;
    _ownClient?.close();
    super.dispose();
  }

  /// What the order looked like at the last notification.
  (OrderStatus, PaymentMethod)? _snapshot;

  (OrderStatus, PaymentMethod)? _snapshotOf(Order? order) =>
      order == null ? null : (order.status, order.paymentMethod);

  void _onRepoChanged() {
    if (!mounted) return;
    setState(() {
      final snapshot = _snapshotOf(_order);
      if (snapshot != _snapshot) {
        // Something new happened to the order: old notes no longer apply.
        _snapshot = snapshot;
        _notice = null;
        _notFoundHere = false;
        _copied = false;
        _copyFailed = false;
      }
    });
  }

  /// Reads `GET /payment-info` for the picture name. Any failure, or no
  /// picture set up, leaves the QR area in its "unavailable" state.
  Future<void> _loadInfo({bool initial = false}) async {
    final token = ++_infoToken;
    void reset() {
      _loadingInfo = true;
      _qrUnavailable = false;
      _attempt++;
    }

    // From initState the first build hasn't happened yet: no setState.
    initial ? reset() : setState(reset);
    String? name;
    try {
      final info = await _client.fetchInfo().timeout(_requestTimeout);
      name = info.staticQrImage;
    } on Object {
      name = null;
    }
    if (!mounted || token != _infoToken) return;
    setState(() {
      _loadingInfo = false;
      _imageName = name;
      _qrUnavailable = OrderApiClient.imageUrlForName(name) == null;
    });
  }

  /// Called from the picture's error builder (during a build), so the
  /// state change waits for the end of the frame.
  void _markImageFailed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_qrUnavailable) setState(() => _qrUnavailable = true);
    });
  }

  Future<image_save.SaveOutcome> _save(String url, String fileName) async {
    final save = widget.saveImage ?? image_save.saveImage;
    try {
      return await save(url, fileName);
    } on Object {
      return image_save.SaveOutcome.failed;
    }
  }

  /// Called once the picture has been drawn (during a build, so the work
  /// waits for the end of the frame): makes it tappable and prepares it for
  /// saving, once per attempt.
  void _onPictureShown(String url, bool offerSave) {
    final attempt = _attempt;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loadedAttempt == attempt || attempt != _attempt) return;
      setState(() => _loadedAttempt = attempt);
      final name = _imageName;
      if (offerSave && name != null) {
        final prepare = widget.prepareImage ?? image_save.prepareImage;
        // The result doesn't matter: a failed prepare is retried by the save.
        unawaited(
          Future<void>.sync(() => prepare(url, name)).catchError((Object _) {}),
        );
      }
    });
  }

  void _openViewer(String url, bool offerSave) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => QrImageViewerPage(
          url: url,
          fileName: _imageName!,
          imageProvider: widget.imageProvider ?? NetworkImage.new,
          canSave: offerSave,
          save: _save,
          canShareFiles: widget.canShareFiles ?? image_save.canShareFiles,
        ),
      ),
    );
  }

  /// Copies only the items text. When every way of copying fails, the page
  /// asks the customer to type the note (a retry wouldn't help, and the
  /// line's own "Copy" uses the same clipboard).
  Future<void> _copy(String note) async {
    final copy = widget.copyText ?? clipboard.copyText;
    bool ok;
    try {
      ok = await copy(note);
    } on Object {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _copied = ok;
      _copyFailed = !ok;
    });
  }

  /// Switches the order to cash. A 409 re-reads the store (the staff or
  /// another device may have changed it); an unchanged copy gets a short
  /// note. Other failures show the failure text.
  Future<void> _switchToCash() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    _Notice? notice;
    var notFound = false;
    try {
      await _repo.switchToCash(widget.orderId).timeout(_requestTimeout);
    } on OrderRequestException catch (e) {
      if (e.statusCode == 404) {
        notFound = true;
      } else if (e.statusCode == 409) {
        final before = _order;
        // Bounded like every other request here, so a hung re-read can't
        // leave the button disabled; refresh itself never throws.
        try {
          await _repo.refresh().timeout(_requestTimeout);
        } on TimeoutException {
          // Keep what we have.
        }
        if (!mounted) return;
        final after = _order;
        if (before?.status == after?.status &&
            before?.paymentMethod == after?.paymentMethod) {
          notice = _Notice.changed;
        }
      } else {
        notice = _Notice.failed;
      }
    } on Object {
      notice = _Notice.failed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = notice;
      if (notFound) _notFoundHere = true;
    });
  }

  void _backToMenu() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.paymentBankTransferStatic)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _body(context, l10n),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    final order = _order;
    if (_notFoundHere || _repo.keyFor(widget.orderId) == null) {
      return _message(context, l10n.customerOrderNotFoundHere);
    }
    if (order == null) {
      // A key is stored but the order is not loaded yet: the store is
      // fetching it (and drops the key when the server has no such order).
      return _message(context, l10n.customerPayChecking, progress: true);
    }
    if (order.status == OrderStatus.cancelled) {
      return _message(context, l10n.customerPayCancelled);
    }
    if (order.paymentMethod == PaymentMethod.cash) {
      return _message(context, l10n.customerPayCashOrder, done: true);
    }
    return switch (order.status) {
      OrderStatus.awaiting_payment => _qrView(context, l10n, order),
      _ => _message(context, l10n.customerPayReceived, done: true),
    };
  }

  /// A centred message with a "Về menu" button.
  Widget _message(
    BuildContext context,
    String text, {
    bool done = false,
    bool progress = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        if (progress)
          const Center(child: CircularProgressIndicator())
        else if (done)
          Icon(
            Icons.check_circle_outline,
            size: 48,
            color: Theme.of(context).colorScheme.primary,
          ),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _backToMenu,
          child: Text(l10n.customerBackToMenu),
        ),
      ],
    );
  }

  Widget _qrView(BuildContext context, AppLocalizations l10n, Order order) {
    final theme = Theme.of(context);
    final url = OrderApiClient.imageUrlForName(_imageName);
    final note = staticTransferNote(order.items);
    final showDownload =
        (widget.canSaveImage ?? download.canSaveImage) &&
        url != null &&
        !_qrUnavailable &&
        !_loadingInfo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.paymentStaticMessage(formatVnd(order.total)),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        _qrArea(context, l10n, url, showDownload),
        if (showDownload) ...[
          const SizedBox(height: 8),
          QrSaveControls(
            key: ValueKey('save$_attempt'),
            url: url,
            fileName: _imageName!,
            save: _save,
            canShareFiles: widget.canShareFiles ?? image_save.canShareFiles,
          ),
        ],
        const SizedBox(height: 16),
        SelectableText(l10n.paymentStaticReference(note)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _copy(note),
            icon: Icon(_copied ? Icons.check : Icons.copy),
            label: Text(
              _copied
                  ? l10n.paymentStaticReferenceCopied
                  : l10n.paymentStaticReferenceCopy,
            ),
          ),
        ),
        if (_copyFailed)
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.paymentStaticCopyFailed,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        Text(l10n.paymentStaticAwaitingStaff),
        const SizedBox(height: 24),
        Text(l10n.customerCashHint),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy ? null : _switchToCash,
          child: Text(l10n.customerSwitchToCash),
        ),
        if (_notice != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              _notice == _Notice.changed
                  ? l10n.customerPayChanged
                  : l10n.customerPayActionFailed,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ],
      ],
    );
  }

  /// The QR picture, a spinner while the info loads, or (no picture, or it
  /// failed to load) a short message with Retry.
  Widget _qrArea(
    BuildContext context,
    AppLocalizations l10n,
    String? url,
    bool offerSave,
  ) {
    if (_loadingInfo) {
      return const SizedBox(
        height: 240,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (url == null || _qrUnavailable) return _qrFailed(context, l10n);
    final provider = (widget.imageProvider ?? NetworkImage.new)(url);
    final loaded = _loadedAttempt == _attempt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: Image(
            key: ValueKey(_attempt),
            image: provider,
            fit: BoxFit.contain,
            semanticLabel: l10n.paymentStaticQrSemantics,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (!wasSynchronouslyLoaded && frame == null) {
                return const SizedBox(
                  height: 240,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              _onPictureShown(url, offerSave);
              if (!loaded) return child;
              // Only a drawn picture is tappable.
              return Semantics(
                button: true,
                hint: l10n.paymentStaticQrTapToEnlarge,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _openViewer(url, offerSave),
                    child: child,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              _markImageFailed();
              return _qrFailed(context, l10n);
            },
          ),
        ),
        if (loaded) ...[
          const SizedBox(height: 4),
          Text(
            l10n.paymentStaticQrTapToEnlarge,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _qrFailed(BuildContext context, AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.qr_code_2, size: 48, color: scheme.onSecondaryContainer),
            const SizedBox(height: 8),
            Text(
              l10n.customerQrLoadFailed,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _loadInfo, child: Text(l10n.commonRetry)),
          ],
        ),
      ),
    );
  }
}
