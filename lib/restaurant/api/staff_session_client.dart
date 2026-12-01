import 'dart:convert';

import 'package:http/http.dart' as http;

import '../state/staff_credentials.dart';

/// Why a login or the session check failed. UI code shows its own short text
/// for each; [StaffSessionException.message] is for developers only.
enum StaffSessionFailure {
  /// 401: the staff ID or password is missing or wrong.
  wrongCredentials,

  /// 403: the server has no usable staff ID and password, so staff login is
  /// off.
  disabled,

  /// 429: too many wrong attempts; staff routes are locked for a while.
  tooManyTries,

  /// 400: the server refused the request (a bad device label, for example).
  invalid,

  /// Anything else: no answer, a server error, or an unreadable reply.
  other,
}

/// A failed [StaffSessionClient.login]. Never contains the staff ID,
/// password, the token or the server's reply text.
class StaffSessionException implements Exception {
  const StaffSessionException(
    this.failure,
    this.message, {
    this.statusCode,
    this.retryAfterSeconds,
  });

  final StaffSessionFailure failure;
  final String message;

  /// The HTTP status, or null when there was no answer.
  final int? statusCode;

  /// For [StaffSessionFailure.tooManyTries]: how many seconds the server
  /// asked to wait (`Retry-After`), when it said.
  final int? retryAfterSeconds;

  @override
  String toString() => 'StaffSessionException(${failure.name}): $message';
}

/// The most UTF-16 units a device label may hold. Keep in step with
/// `maxDeviceLabelLength` in `backend/lib/staff_sessions.dart`.
const maxDeviceLabelLength = 40;

final _controlCharacter = RegExp(r'[\x00-\x1F\x7F-\x9F]');

/// The server's token shape: 43 characters of base64url (32 random bytes).
/// Keep in step with `backend/lib/staff_sessions.dart`.
final _tokenShape = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// A signed-in session for the `X-Staff-Session` header.
class StaffSession {
  const StaffSession({required this.token, required this.expiresAt});

  /// The bearer-style token. Never put this in a URL, a log or an error.
  final String token;

  /// When the server stops accepting [token] (UTC).
  final DateTime expiresAt;

  /// The one request header this session grants.
  Map<String, String> get headers => {'X-Staff-Session': token};

  /// For storage; pairs with [tryFromJson].
  Map<String, Object?> toJson() => {
    'token': token,
    'expiresAt': expiresAt.toIso8601String(),
  };

  /// Null unless [json] has a `token` matching the server's shape (so a
  /// corrupted or tampered-with value is never sent on as a header; see
  /// `StaffCredentials.isSendable`, which guards the same kind of risk for
  /// the staff ID and password) and a parseable `expiresAt`. Ignores any
  /// other field, so a login reply's `lifetimeSeconds` is simply unused.
  static StaffSession? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final token = json['token'];
    final expiresAtText = json['expiresAt'];
    if (token is! String || !_tokenShape.hasMatch(token)) return null;
    if (expiresAtText is! String) return null;
    final expiresAt = DateTime.tryParse(expiresAtText);
    if (expiresAt == null) return null;
    return StaffSession(token: token, expiresAt: expiresAt.toUtc());
  }

  /// Never shows the token.
  @override
  String toString() => 'StaffSession(<hidden>)';
}

/// Staff sign-in for the restaurant app: `POST /api/staff/login` and
/// `POST /api/staff/logout`.
///
/// Restaurant-only, like [StaffCredentials] (not in `lib/shared/`): the
/// customer app never carries staff code. The token is never stored, printed
/// or put in an error by this client; only [StaffSessionController] persists
/// it (see `staff_session_storage.dart`).
class StaffSessionClient {
  StaffSessionClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Closes the underlying HTTP client. Call when done with this client.
  void close() => _client.close();

  /// Signs in and returns the new session. Throws [ArgumentError] (nothing
  /// sent) when [credentials] aren't sendable, or [deviceLabel] has a
  /// control character or is longer than [maxDeviceLabelLength]; throws
  /// [StaffSessionException] when the server says no, can't be reached, or
  /// sends a reply that isn't `{token: non-empty string, expiresAt:
  /// parseable date}`.
  Future<StaffSession> login(
    StaffCredentials credentials, {
    String? deviceLabel,
  }) async {
    if (!credentials.isSendable) {
      throw ArgumentError('Staff ID and password must be plain characters');
    }
    if (deviceLabel != null &&
        (deviceLabel.length > maxDeviceLabelLength ||
            _controlCharacter.hasMatch(deviceLabel))) {
      throw ArgumentError.value(
        deviceLabel,
        'deviceLabel',
        'too long or has a control character',
      );
    }

    final http.Response response;
    try {
      response = await _client.post(
        // A constant path: no user text in the URL.
        Uri(path: '/api/staff/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'id': credentials.id,
          'password': credentials.password,
          'deviceLabel': ?deviceLabel,
        }),
      );
    } on http.ClientException {
      throw const StaffSessionException(
        StaffSessionFailure.other,
        'POST /staff/login: no answer from the server',
      );
    }

    final status = response.statusCode;
    if (status != 200) {
      throw StaffSessionException(
        switch (status) {
          400 => StaffSessionFailure.invalid,
          401 => StaffSessionFailure.wrongCredentials,
          403 => StaffSessionFailure.disabled,
          429 => StaffSessionFailure.tooManyTries,
          _ => StaffSessionFailure.other,
        },
        'POST /staff/login failed with HTTP $status',
        statusCode: status,
        retryAfterSeconds: retryAfterSeconds(response.headers['retry-after']),
      );
    }

    final StaffSession? session;
    try {
      session = StaffSession.tryFromJson(jsonDecode(response.body));
    } on FormatException {
      throw const StaffSessionException(
        StaffSessionFailure.other,
        'POST /staff/login returned an unreadable reply',
        statusCode: 200,
      );
    }
    if (session == null) {
      throw const StaffSessionException(
        StaffSessionFailure.other,
        'POST /staff/login returned an invalid session',
        statusCode: 200,
      );
    }
    return session;
  }

  /// Ends [session] on the server. Best-effort: a missing/expired token, a
  /// disabled server, or no answer at all is silently ignored, since there is
  /// nothing useful the caller can do about a logout that didn't land (the
  /// session is already cleared on this device either way).
  Future<void> logout(StaffSession session) async {
    try {
      await _client.post(
        Uri(path: '/api/staff/logout'),
        headers: session.headers,
      );
    } on Object {
      // Best-effort; see the doc comment above.
    }
  }
}
