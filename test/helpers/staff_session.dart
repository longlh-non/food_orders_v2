import 'package:food_orders/restaurant/api/staff_session_client.dart';
import 'package:food_orders/restaurant/state/staff_session_controller.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A token in the server's shape (43 base64url characters). Tests check it
/// never shows on screen.
const fakeStaffToken = 'FAKEtokenAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// The header a signed-in staff call carries in these tests.
const fakeStaffHeaders = {'X-Staff-Session': fakeStaffToken};

/// A session that is still valid for a day.
StaffSession fakeStaffSession({String token = fakeStaffToken}) => StaffSession(
  token: token,
  expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
);

/// Fake browser storage for one test: what the controller wrote last.
class FakeStaffStorage {
  StaffSession? value;
  StaffSession? read() => value;
  void write(StaffSession? session) => value = session;
}

/// Replaces [StaffSessionController.instance] with one that uses [storage]
/// and answers `/api/staff/*` with [respond] (default: logout 204). Signed
/// in with [fakeStaffSession] unless [signedIn] is false. Pair with
/// [resetStaffSession] in `tearDown`. Signed in, the order repository is
/// also marked as running the staff feed with [fakeStaffHeaders] (no
/// network), as the signed-in app would be, so its `refresh` reads
/// `GET /orders`.
StaffSessionController useFakeStaffSession({
  bool signedIn = true,
  FakeStaffStorage? storage,
  Future<http.Response> Function(http.Request request)? respond,
  List<http.Request>? requests,
}) {
  final store = storage ?? FakeStaffStorage();
  final controller = StaffSessionController(
    client: StaffSessionClient(
      client: MockClient((request) async {
        requests?.add(request);
        return respond == null
            ? http.Response('', 204)
            : await respond(request);
      }),
    ),
    readSession: store.read,
    writeSession: store.write,
  );
  if (signedIn) controller.signIn(fakeStaffSession());
  StaffSessionController.setInstanceForTest(controller);
  OrderRepository.instance.setFeedForTest(signedIn ? fakeStaffHeaders : null);
  return controller;
}

/// Puts back a fresh default controller (signed out, stub storage) and
/// marks the repository's feed as stopped.
void resetStaffSession() {
  StaffSessionController.setInstanceForTest(null);
  OrderRepository.instance.setFeedForTest(null);
}
