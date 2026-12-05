// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/l10n.dart';
import '../../shared/widgets/language_picker.dart';
import '../api/staff_session_client.dart';
import '../state/staff_credentials.dart';
import '../state/staff_session_controller.dart';

/// The staff login screen: the shared staff ID and password, plus an
/// optional device label (e.g. "Tablet bếp"), sent to `POST /staff/login`
/// through [StaffSessionController.login].
///
/// Shown by the login gate in `RestaurantApp` whenever no session is held.
/// On success the controller signs in and the gate swaps this screen for the
/// orders page. The typed ID and password live only in this screen's fields
/// and are cleared after a successful login; they are never stored, and the
/// session token is never shown.
///
/// Errors are short fixed texts chosen by the failure kind, never the
/// server's text. When the previous session ended without a logout (a 401,
/// or it expired), the screen says so ([StaffSessionController.sessionEnded]).
class StaffLoginPage extends StatefulWidget {
  const StaffLoginPage({super.key});

  @override
  State<StaffLoginPage> createState() => _StaffLoginPageState();
}

/// Which error the screen shows. Kept as data (not text) so a language
/// switch while it is on screen re-translates it.
enum _LoginError { plainChars, wrongCredentials, disabled, tooManyTries, other }

class _StaffLoginPageState extends State<StaffLoginPage> {
  final _id = TextEditingController();
  final _password = TextEditingController();
  final _label = TextEditingController();
  var _busy = false;
  _LoginError? _error;
  int? _waitSeconds;

  @override
  void initState() {
    super.initState();
    _id.addListener(_refresh);
    _password.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    _label.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_busy && _id.text.trim().isNotEmpty && _password.text.trim().isNotEmpty;

  /// Checks the input, then sends one login. Ignored while one is running,
  /// so a double tap sends one request.
  Future<void> _submit() async {
    if (!_canSubmit) return;
    final credentials = StaffCredentials(
      id: _id.text.trim(),
      password: _password.text.trim(),
    );
    final label = _label.text.trim();
    if (!credentials.isSendable) {
      // Checked here: a browser would refuse such a header and it would
      // look like a network failure.
      setState(() {
        _error = _LoginError.plainChars;
        _waitSeconds = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _waitSeconds = null;
    });
    _LoginError? error;
    int? wait;
    try {
      await StaffSessionController.instance.login(
        credentials,
        deviceLabel: label.isEmpty ? null : label,
      );
    } on StaffSessionException catch (e) {
      switch (e.failure) {
        case StaffSessionFailure.wrongCredentials:
          error = _LoginError.wrongCredentials;
        case StaffSessionFailure.disabled:
          error = _LoginError.disabled;
        case StaffSessionFailure.tooManyTries:
          error = _LoginError.tooManyTries;
          wait = e.retryAfterSeconds;
        case StaffSessionFailure.invalid:
        case StaffSessionFailure.other:
          error = _LoginError.other;
      }
    } on ArgumentError {
      // A label the client refuses (the field already limits its length).
      error = _LoginError.other;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _waitSeconds = wait;
      if (error == null) {
        // Signed in: the gate replaces this screen; drop the typed values now.
        _id.clear();
        _password.clear();
      } else if (error == _LoginError.wrongCredentials) {
        _password.clear();
      }
    });
  }

  String _errorText(_LoginError error, AppLocalizations l10n) =>
      switch (error) {
        _LoginError.plainChars => l10n.staffPlainCharsError,
        _LoginError.wrongCredentials => l10n.staffWrongCredentials,
        _LoginError.disabled => l10n.staffLoginDisabled,
        _LoginError.tooManyTries =>
          _waitSeconds == null
              ? l10n.tooManyTriesLater
              : l10n.tooManyTriesWait(_waitSeconds!),
        _LoginError.other => l10n.staffLoginFailed,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final errorColor = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.staffLoginTitle),
        actions: const [LanguagePicker()],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (StaffSessionController.instance.sessionEnded) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(l10n.staffSessionEnded),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: _id,
                    enabled: !_busy,
                    enableSuggestions: false,
                    autocorrect: false,
                    // No autofill: the shared password is not meant for
                    // every device's password manager.
                    autofillHints: const [],
                    enableIMEPersonalizedLearning: false,
                    decoration: InputDecoration(labelText: l10n.staffIdLabel),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    autofillHints: const [],
                    enableIMEPersonalizedLearning: false,
                    decoration: InputDecoration(
                      labelText: l10n.staffPasswordLabel,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _label,
                    enabled: !_busy,
                    enableSuggestions: false,
                    autocorrect: false,
                    autofillHints: const [],
                    enableIMEPersonalizedLearning: false,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(maxDeviceLabelLength),
                    ],
                    decoration: InputDecoration(
                      labelText: l10n.staffDeviceLabelLabel,
                      hintText: l10n.staffDeviceLabelHint,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _errorText(error, l10n),
                        style: TextStyle(color: errorColor),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _canSubmit ? _submit : null,
                    child: Text(
                      _busy ? l10n.staffLoginBusy : l10n.staffLoginButton,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
