import 'package:food_orders_backend/staff_gate.dart';
import 'package:food_orders_backend/staff_sessions.dart';
import 'package:sqlite3/sqlite3.dart';

/// Test helper for the session-only order feed (`staff-orders-feed-backend`,
/// PS-10): `GET /orders` and `GET /orders/stream` need a live
/// `X-Staff-Session`. [feedSession] builds a [StaffGate] that takes sessions
/// on [db] and signs one in; [withFeedSession] adds its token to a request
/// to the feed, the way the restaurant app does.
class FeedSession {
  FeedSession._(this.gate, this.sessions, this.token);

  /// The gate to hand to `OrdersApi` (same ID and password as before, plus
  /// sessions).
  final StaffGate gate;

  /// The sessions behind [gate], for tests that end or count them.
  final StaffSessions sessions;

  /// A live session token.
  final String token;

  /// `{X-Staff-Session: token}`.
  Map<String, String> get headers => {staffSessionHeader: token};

  /// [headers] plus `X-Staff-Session` when [method] and [path] are the order
  /// feed (`GET /orders`, `GET /orders/stream`); otherwise [headers] as is.
  /// A session header the test passed wins.
  Map<String, String>? withFeedSession(
    String method,
    String path,
    Map<String, String>? headers,
  ) {
    if (method != 'GET' || !isFeedPath(path)) return headers;
    if (headers != null && headers.containsKey(staffSessionHeader)) {
      return headers;
    }
    return {...?headers, staffSessionHeader: token};
  }
}

/// Whether [path] (no host) is `/orders` or `/orders/stream`.
bool isFeedPath(String path) {
  final bare = path.split('?').first;
  return bare == '/orders' || bare == '/orders/stream';
}

/// A [StaffGate] with sessions on [db] for [id] / [password], and one live
/// session. [now] is the clock of both; tests that move time inject one.
/// [sessionNow], when given, is the sessions' own clock instead (for tests
/// whose gate clock jumps days ahead but whose session must stay live).
FeedSession feedSession(
  Database db, {
  String id = 'test-staff',
  String password = 'staff-password-for-tests-1234',
  DateTime Function()? now,
  DateTime Function()? sessionNow,
}) {
  final sessions = StaffSessions(
    db,
    id: id,
    password: password,
    now: sessionNow ?? now,
  );
  final gate = StaffGate(
    id: id,
    password: password,
    now: now,
    sessions: sessions,
  );
  return FeedSession._(gate, sessions, sessions.create().token);
}
