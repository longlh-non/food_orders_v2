import 'package:flutter/foundation.dart';

import '../api/staff_session_client.dart';
import 'staff_credentials.dart';
import 'staff_session_storage.dart';

/// Reads the saved session; returns `null` when none is saved or it is
/// unreadable/malformed.
typedef ReadStaffSession = StaffSession? Function();

/// Saves the session after sign-in, or clears it (pass `null`) on sign-out.
typedef WriteStaffSession = void Function(StaffSession? session);

/// Holds the signed-in staff session for the restaurant app.
///
/// A `ChangeNotifier` singleton like `OrderRepository` and
/// `LocaleController`. The session is kept in memory and, on the web, in
/// `localStorage` (see `staff_session_storage.dart`), so a reload doesn't
/// sign staff out. Never prints, logs or exposes the token outside
/// [headers].
class StaffSessionController extends ChangeNotifier {
  /// Creates a controller. Tests pass [client], [readSession], [writeSession]
  /// and [now] to avoid the real network and browser storage; the app uses
  /// the defaults.
  StaffSessionController({
    StaffSessionClient? client,
    ReadStaffSession? readSession,
    WriteStaffSession? writeSession,
    DateTime Function()? now,
  }) : _client = client ?? StaffSessionClient(),
       _readSession = readSession ?? readStoredStaffSession,
       _writeSession = writeSession ?? writeStoredStaffSession,
       _now = now ?? DateTime.now;

  static StaffSessionController _instance = StaffSessionController();

  /// The one controller the restaurant app shares.
  static StaffSessionController get instance => _instance;

  /// Tests only: replaces [instance] (pass `null` for a fresh default one),
  /// so widget tests can sign in with a fake client and fake storage.
  @visibleForTesting
  static void setInstanceForTest(StaffSessionController? controller) =>
      _instance = controller ?? StaffSessionController();

  final StaffSessionClient _client;
  final ReadStaffSession _readSession;
  final WriteStaffSession _writeSession;
  final DateTime Function() _now;

  StaffSession? _session;
  bool _ended = false;

  /// True when the last session ended without staff logging out: a staff
  /// call answered 401 ([endLocally]) or the stored session had already
  /// expired ([init]). The login screen then says the session ended. Reset
  /// by [signIn] and [signOut].
  bool get sessionEnded => _ended;

  /// The signed-in session, or `null` when signed out.
  StaffSession? get session => _session;

  /// True when a session is held (not necessarily still valid on the
  /// server; the first 401 from any staff call is how the app learns that).
  bool get signedIn => _session != null;

  /// The `X-Staff-Session` header, or `null` when signed out. Callers check
  /// [signedIn] (or this being non-null) before making a staff call.
  Map<String, String>? get headers => _session?.headers;

  /// Restores a saved session, if there is one and it isn't already expired
  /// by this phone's clock. Call once from `main()` before `runApp`, like
  /// `LocaleController.init`. An unreadable or malformed stored value never
  /// becomes a session (storage itself deletes it, on the web; see
  /// `staff_session_storage_web.dart`); a well-formed but already-expired one
  /// is deleted here, so it doesn't linger and get read as "expired" forever
  /// after. Either way the controller ends up signed out. Does not notify
  /// (nothing has shown the old state yet).
  void init() {
    final stored = _readSession();
    if (stored == null) return;
    if (!stored.expiresAt.isAfter(_now())) {
      _writeSession(null);
      _ended = true;
      return;
    }
    _session = stored;
  }

  /// Sends the typed [credentials] (and the optional [deviceLabel]) to
  /// `POST /staff/login` and, on success, signs in with the new session.
  /// Throws what [StaffSessionClient.login] throws ([ArgumentError] when
  /// nothing could be sent, [StaffSessionException] when the server said
  /// no); the controller then stays as it was.
  Future<void> login(
    StaffCredentials credentials, {
    String? deviceLabel,
  }) async {
    signIn(await _client.login(credentials, deviceLabel: deviceLabel));
  }

  /// Stores [session] as the signed-in one and notifies.
  void signIn(StaffSession session) {
    _session = session;
    _ended = false;
    _writeSession(session);
    notifyListeners();
  }

  /// Signs out: clears the session from memory and storage and notifies,
  /// then (unless [tellServer] is false) best-effort ends it on the server.
  /// A failed server call changes nothing visible; the device is signed out
  /// either way. Does nothing (no write, no notify, no request) when already
  /// signed out.
  Future<void> signOut({bool tellServer = true}) async {
    final previous = _session;
    if (previous == null) return;
    _session = null;
    _ended = false;
    _writeSession(null);
    notifyListeners();
    if (tellServer) {
      await _client.logout(previous);
    }
  }

  /// Clears the session from memory and storage and notifies, without
  /// telling the server. Call this when any staff call answers 401 (the
  /// token is already dead on the server; there's nothing to end there).
  ///
  /// Pass the [token] the failed call sent: when the held session is no
  /// longer that one (staff already signed in again while the call was in
  /// flight), nothing happens, so a late 401 never ends a newer session.
  void endLocally({String? token}) {
    final current = _session;
    if (current == null) return;
    if (token != null && current.token != token) return;
    _session = null;
    _ended = true;
    _writeSession(null);
    notifyListeners();
  }

  /// Never shows the token.
  @override
  String toString() => 'StaffSessionController(signedIn: $signedIn)';
}
