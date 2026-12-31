import '../../shared/api/order_api_client.dart';
import '../state/staff_session_controller.dart';

/// How a staff order action ([runStaffAction]) ended.
enum StaffActionOutcome {
  /// The server said yes.
  ok,

  /// No session, or the server said 401: the session is now ended on this
  /// device and the app shows the login screen. Nothing more to show; the
  /// action is not retried.
  sessionEnded,

  /// 403: staff routes are switched off on the server.
  disabled,

  /// 429: the server is refusing staff calls for a while.
  tooManyTries,

  /// 409: the order has already moved on (another device, the customer).
  conflict,

  /// 503: the server can't do this now because something isn't set up (for
  /// example the picture of the transfer QR).
  notSetUp,

  /// Anything else: no answer, a server error, an unexpected status.
  other,
}

/// Sends one staff order call ([call] gets the `X-Staff-Session` header) and
/// maps the answer to a [StaffActionOutcome]. Used by every staff button on
/// the orders page (status change, payment method switch), so a
/// 401 is handled the same everywhere: the session ends here
/// ([StaffSessionController.endLocally]) and the login screen replaces the
/// app. There is no staff ID or password prompt, and the call is never
/// repeated, so a dead session can't loop requests.
///
/// Signed out: nothing is sent and the outcome is
/// [StaffActionOutcome.sessionEnded]. Never shows or logs the token or the
/// server's text.
Future<StaffActionOutcome> runStaffAction(
  Future<void> Function(Map<String, String> staffHeaders) call,
) async {
  final session = StaffSessionController.instance;
  final sent = session.session;
  if (sent == null) return StaffActionOutcome.sessionEnded;
  try {
    await call(sent.headers);
    return StaffActionOutcome.ok;
  } on OrderRequestException catch (e) {
    switch (e.statusCode) {
      case 401:
        // Only the session this call used; a newer login stays.
        session.endLocally(token: sent.token);
        return StaffActionOutcome.sessionEnded;
      case 403:
        return StaffActionOutcome.disabled;
      case 429:
        return StaffActionOutcome.tooManyTries;
      case 409:
        return StaffActionOutcome.conflict;
      case 503:
        return StaffActionOutcome.notSetUp;
      default:
        return StaffActionOutcome.other;
    }
  }
}
