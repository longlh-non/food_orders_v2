import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'staff_gate.dart';
import 'staff_sessions.dart';

/// Biggest login body read. A real one is well under 200 bytes.
const maxLoginBodyBytes = 4096;

// Control characters, including the C1 range and DEL.
final _controlCharacter = RegExp(r'[\x00-\x1F\x7F-\x9F]');

/// `POST /staff/login` and `POST /staff/logout`: staff sign in with the
/// shared ID and password and get a session token for the `X-Staff-Session`
/// header (see [StaffSessions]).
///
/// **No CORS middleware here on purpose:** a page on another origin can't read
/// the reply, so it can't get the token. The wrong-password counter is the
/// gate's own, so a wrong login counts toward the same lock as wrong password
/// headers. Every error body is fixed text; nothing from the request is
/// echoed, and the token only ever appears in the 200 login reply.
///
/// `OPTIONS` on both routes is handled here too (plain, no `Access-Control-*`
/// header), so a cross-origin preflight for `POST /staff/login` is refused
/// and never falls through the `Cascade` into another API's permissive
/// `corsHeaders()` middleware, which would otherwise let a cross-origin page
/// send a blind login guess (credentials travel in the JSON body here, not a
/// header, so the usual "the staff headers aren't CORS-allowed" protection
/// doesn't cover this route). That preflight refusal only stops a "non-simple"
/// cross-origin request; the browser skips the preflight entirely for a
/// "simple" request (e.g. `Content-Type: text/plain`), which would otherwise
/// still reach this handler with a JSON-shaped body. `_readLoginBody` closes
/// that gap by requiring the real `application/json` content type — not one
/// of the CORS-safelisted simple-request types — before parsing anything, so
/// a genuine cross-origin JSON POST has no way to arrive without a preflight,
/// and that preflight is refused above.
class StaffApi {
  StaffApi(this._gate, this._sessions);

  final StaffGate _gate;
  final StaffSessions _sessions;

  /// The routes, to be added to the Cascade before the orders API.
  Handler get handler {
    final router = Router();

    // OPTIONS for both routes: a plain response with no `Access-Control-*`
    // header, so a cross-origin preflight is refused here and the request
    // never falls through the Cascade into another API's permissive
    // `corsHeaders()` middleware (which answers OPTIONS for any path,
    // including these, with headers that allow a cross-origin POST carrying
    // `content-type: application/json` — exactly what a blind login guess
    // needs, since the credentials travel in the body, not a header the
    // other staff routes are protected by). A same-origin call through the
    // proxy never sends a preflight, so this changes nothing for real
    // traffic.
    router.options('/staff/login', (Request req) => Response(204));
    router.options('/staff/logout', (Request req) => Response(204));

    // POST /staff/login. Checks in order: staff routes enabled (403), not
    // locked (429 + Retry-After), body (400: wrong or missing content type,
    // over 4 KB, not a JSON object, a missing, non-string or unknown field,
    // a bad deviceLabel), then the ID and password (401, counted toward the
    // lock). An `X-Staff-Session` header is ignored here: no lock exemption.
    // 200 carries the token.
    router.post('/staff/login', (Request req) async {
      final blocked = _gate.refusedWhileDisabledOrLocked();
      if (blocked != null) return blocked;
      if (!_sessions.enabled) {
        return staffError(403, 'Staff routes are disabled on this server');
      }

      final fields = await _readLoginBody(req);
      if (fields == null) return staffError(400, 'Invalid login request');

      final denied = _gate.checkPair(fields.id, fields.password);
      if (denied != null) return denied;

      final session = _sessions.create(label: fields.label);
      return Response.ok(
        jsonEncode({
          'token': session.token,
          'expiresAt': session.expiresAt.toIso8601String(),
          'lifetimeSeconds': staffSessionLifetime.inSeconds,
        }),
        headers: {
          'content-type': 'application/json',
          'cache-control': 'no-store',
        },
      );
    });

    // POST /staff/logout: ends the one session named by `X-Staff-Session`.
    // 204 ended, 401 missing / unknown / expired / already ended, 403 staff
    // routes disabled. Never counted toward the lock and never refused by it.
    router.post('/staff/logout', (Request req) {
      if (!_gate.enabled || !_sessions.enabled) {
        return staffError(403, 'Staff routes are disabled on this server');
      }
      if (_sessions.revoke(req.headers[staffSessionHeader])) {
        return Response(204);
      }
      return staffError(401, 'Missing, unknown or expired staff session');
    });

    return router.call;
  }
}

typedef _LoginFields = ({String id, String password, String? label});

/// Reads and checks the login body; null for anything wrong (the caller
/// answers one fixed 400). Reads at most [maxLoginBodyBytes] + 1 bytes.
///
/// Requires `Content-Type: application/json` (an optional `; charset=...` is
/// fine) before reading a single byte of the body. This isn't content
/// sniffing for its own sake: `application/json` is not one of the Fetch
/// spec's CORS-safelisted "simple request" content types, so demanding it
/// forces a cross-origin browser to send a preflight first — and that
/// preflight is refused by the plain `OPTIONS` handler above. Without this
/// check, a cross-origin page could send the same JSON text as a "simple"
/// request (e.g. `Content-Type: text/plain`) and skip the preflight
/// entirely, reaching [StaffGate.checkPair] and so the shared lock counter
/// without ever controlling a device on the shop's own network.
Future<_LoginFields?> _readLoginBody(Request req) async {
  final contentType = req.headers['content-type']?.toLowerCase().trim();
  if (contentType == null ||
      !(contentType == 'application/json' ||
          contentType.startsWith('application/json;'))) {
    return null;
  }

  final declared = req.contentLength;
  if (declared != null && declared > maxLoginBodyBytes) return null;

  final bytes = <int>[];
  await for (final chunk in req.read()) {
    bytes.addAll(chunk);
    if (bytes.length > maxLoginBodyBytes) return null;
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  const allowed = {'id', 'password', 'deviceLabel'};
  if (decoded.keys.any((k) => !allowed.contains(k))) return null;

  final id = decoded['id'];
  final password = decoded['password'];
  if (id is! String || password is! String) return null;

  String? label;
  if (decoded.containsKey('deviceLabel')) {
    final raw = decoded['deviceLabel'];
    if (raw is! String ||
        raw.length > maxDeviceLabelLength ||
        _controlCharacter.hasMatch(raw)) {
      return null;
    }
    label = raw.isEmpty ? null : raw;
  }
  return (id: id, password: password, label: label);
}
