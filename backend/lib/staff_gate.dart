import 'dart:convert';

import 'package:shelf/shelf.dart';

import 'staff_sessions.dart';

/// The headers a staff request carries the shared staff ID and password in.
const staffIdHeader = 'x-staff-id';
const staffPasswordHeader = 'x-staff-password';

/// The header a staff session token is sent in (never `Authorization`: the
/// proxy strips it).
const staffSessionHeader = 'x-staff-session';

/// Longest staff ID accepted.
const maxStaffIdLength = 64;

/// Shorter configured passwords turn staff routes off. A human-chosen
/// password is weaker than a long random token, so it can't be shorter.
const minStaffPasswordLength = 12;

/// Wrong attempts allowed within [lockoutWindow] before staff routes lock.
const maxStaffFailures = 5;

/// How long the wrong attempts are counted, and how long the lock lasts.
const lockoutWindow = Duration(seconds: 60);

// Header values must stay plain: browsers refuse other characters there.
final _printableAscii = RegExp(r'^[\x20-\x7E]+$');

/// The check in front of staff-only routes (the month export, menu writes,
/// both staff payment method switches, confirm payment, order status changes,
/// and the
/// session-only order feed, see [StaffGate.checkSessionOnly]).
///
/// The backend reads `STAFF_ID` and `STAFF_PASSWORD` from its environment and
/// passes them here; both are trimmed. It fails closed: unless the ID is 1 to
/// [maxStaffIdLength] printable ASCII characters and the password at least
/// [minStaffPasswordLength], every staff request gets 403.
///
/// Both halves are always compared, in constant time, and a wrong pair gets
/// one fixed 401 that never says which half was wrong. After
/// [maxStaffFailures] wrong attempts within [lockoutWindow], every staff
/// request (even a correct one) gets 429 for the next [lockoutWindow]. The
/// limit is global, not per address: behind the proxy every request comes
/// from 127.0.0.1. Anyone who can reach the apps can therefore lock staff out
/// for a minute at a time; accepted (owner, 2026-11-19).
///
/// One shared ID and password for all staff, kept in plain text in the
/// process environment, and sent over plain HTTP on the wifi. Real staff
/// login is still needed before real customers.
class StaffGate {
  /// [id] and [password] normally come from `STAFF_ID` and `STAFF_PASSWORD`.
  /// A value that is missing or breaks the rules is dropped, which leaves the
  /// gate disabled. [now] is the clock for the lockout; tests inject one.
  ///
  /// [sessions] are the staff login sessions the six session-accepting
  /// routes also take (see [check]); without them a request carrying
  /// `X-Staff-Session` is always refused.
  StaffGate({
    String? id,
    String? password,
    DateTime Function()? now,
    this._sessions,
  }) : _id = usableId(id?.trim()),
       _password = usablePassword(password?.trim()),
       _now = now ?? DateTime.now;

  final StaffSessions? _sessions;

  /// [id] if it is 1 to [maxStaffIdLength] printable ASCII characters, else
  /// null.
  static String? usableId(String? id) =>
      (id != null &&
          id.isNotEmpty &&
          id.length <= maxStaffIdLength &&
          _printableAscii.hasMatch(id))
      ? id
      : null;

  /// [password] if it is at least [minStaffPasswordLength] printable ASCII
  /// characters, else null.
  static String? usablePassword(String? password) =>
      (password != null &&
          password.length >= minStaffPasswordLength &&
          _printableAscii.hasMatch(password))
      ? password
      : null;

  /// The configured ID and password; null when missing or unusable. Never
  /// printed, logged or sent.
  final String? _id;
  final String? _password;

  /// The clock for the lockout (tests inject one).
  final DateTime Function() _now;

  /// Times of the recent wrong attempts; never more than [maxStaffFailures].
  final List<DateTime> _failures = [];

  /// While the clock is before this, every request gets 429; null = not
  /// locked. Held in memory only, so a restart clears it.
  DateTime? _lockedUntil;

  /// Whether staff routes can be used at all. Safe to print: it says
  /// nothing about the ID or password.
  bool get enabled => _id != null && _password != null;

  /// The staff check for the six routes that also take a session (menu
  /// price and sold-out, adding a menu item, confirm payment, staff switch to
  /// cash, staff switch to static transfer, order status change). Null when [req] may go on; otherwise the
  /// 403, 429 or 401 response. Same as [checkRequest] without the session id.
  ///
  /// **If `X-Staff-Session` is present it alone is judged** and the password
  /// headers are ignored: valid goes on (even during a lock), anything else is
  /// the fixed 401, never counted toward the lock and never refused by it.
  /// Disabled staff routes are still 403. Without the header it is exactly
  /// [checkPassword].
  Response? check(Request req) => checkRequest(req).denied;

  /// Like [check], and also tells which session let the request through
  /// (`sessionId` is null when the password headers did; `label` is that
  /// session's device label, for the audit log, null unless `sessionId` is
  /// set and a label was given at login).
  ({Response? denied, String? sessionId, String? label}) checkRequest(
    Request req,
  ) {
    if (!req.headers.containsKey(staffSessionHeader)) {
      return (denied: checkPassword(req), sessionId: null, label: null);
    }
    if (!enabled) return (denied: _disabled(), sessionId: null, label: null);
    final session = _sessions?.validate(req.headers[staffSessionHeader]);
    if (session == null) {
      return (
        denied: staffError(401, 'Missing, unknown or expired staff session'),
        sessionId: null,
        label: null,
      );
    }
    return (denied: null, sessionId: session.id, label: session.label);
  }

  /// The check for the two **session-only** routes, the order feed (`GET
  /// /orders` and `GET /orders/stream`, decision PS-10). Null when [req] may
  /// go on; otherwise 403 (staff routes disabled) or the fixed 401 (the
  /// `X-Staff-Session` header is missing, unknown, expired or ended).
  ///
  /// **The password headers are ignored here**: they never let a request
  /// through, a wrong pair is never counted toward the lock, and this check
  /// never answers 429, so the kitchen's feed keeps working during a lock.
  Response? checkSessionOnly(Request req) {
    if (!enabled) return _disabled();
    if (!isLiveSession(req.headers[staffSessionHeader])) {
      return staffError(401, 'Missing, unknown or expired staff session');
    }
    return null;
  }

  /// Whether [token] is a live staff session right now (not unknown, ended
  /// or expired) and staff routes are enabled. Never counted, never locked.
  /// The staff order stream calls it again at each event and ping (PS-11).
  bool isLiveSession(String? token) =>
      enabled && token != null && _sessions?.validate(token) != null;

  /// The password-header check, for routes that never take a session (the
  /// month export). **Ignores `X-Staff-Session` completely**: a session alone
  /// is 401, and a junk session header gives no exemption from the lock.
  ///
  /// Bodies are fixed text, so neither the configured nor the sent values can
  /// ever appear in a response. No `WWW-Authenticate` header, so browsers
  /// never pop up their own login box.
  Response? checkPassword(Request req) {
    final blocked = refusedWhileDisabledOrLocked();
    if (blocked != null) return blocked;
    return checkPair(
      req.headers[staffIdHeader] ?? '',
      req.headers[staffPasswordHeader] ?? '',
    );
  }

  Response _disabled() =>
      staffError(403, 'Staff routes are disabled on this server');

  /// The 403 (staff routes disabled) or 429 (locked) response, or null. Used
  /// by every password-based check and by the login, before any body is read.
  Response? refusedWhileDisabledOrLocked() {
    if (!enabled) return _disabled();
    final now = _now();
    final lockedUntil = _lockedUntil;
    if (lockedUntil != null && now.isBefore(lockedUntil)) {
      final seconds = (lockedUntil.difference(now).inMilliseconds / 1000)
          .ceil();
      return staffError(
        429,
        'Too many wrong attempts; try again later',
        headers: {'retry-after': '$seconds'},
      );
    }
    return null;
  }

  /// Compares [id] and [password] with the configured pair (both halves
  /// always, in constant time). Null when right; otherwise counts a wrong
  /// attempt toward the one lock (this is the single counter, shared by the
  /// password headers and `POST /staff/login`) and returns the fixed 401. Call
  /// [refusedWhileDisabledOrLocked] first.
  Response? checkPair(String id, String password) {
    final expectedId = _id;
    final expectedPassword = _password;
    if (expectedId == null || expectedPassword == null) return _disabled();
    final now = _now();
    final idMatches = constantTimeEquals(id, expectedId);
    final passwordMatches = constantTimeEquals(password, expectedPassword);
    if (idMatches & passwordMatches) return null;

    _failures
      ..removeWhere((t) => now.difference(t) >= lockoutWindow)
      ..add(now);
    if (_failures.length >= maxStaffFailures) {
      _lockedUntil = now.add(lockoutWindow);
      _failures.clear();
    }
    return staffError(401, 'Missing or wrong staff ID or password');
  }
}

/// A JSON `{"error": message}` reply with a fixed [message], plus any extra
/// [headers] (the 429 adds `retry-after`). Shared by the staff routes.
Response staffError(
  int status,
  String message, {
  Map<String, String>? headers,
}) => Response(
  status,
  body: jsonEncode({'error': message}),
  headers: {'content-type': 'application/json', ...?headers},
);

/// Compares [sent] with [expected] in a time that depends only on the
/// length of [sent], so response timing doesn't reveal how many leading
/// characters of a guess were right. Compares UTF-8 bytes.
bool constantTimeEquals(String sent, String expected) {
  final a = utf8.encode(sent);
  final b = utf8.encode(expected);
  var diff = a.length ^ b.length;
  for (var i = 0; i < a.length; i++) {
    // Past the end of [b] keep comparing against 0, so the loop always runs
    // a.length times; the length check above already marks a mismatch.
    diff |= a[i] ^ (i < b.length ? b[i] : 0);
  }
  return diff == 0;
}
