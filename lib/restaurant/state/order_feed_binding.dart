import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../shared/api/order_repository.dart';
import 'staff_session_controller.dart';

/// Ties the order feed to the staff session: signed in, the feed runs with
/// the session's `X-Staff-Session` header; signed out (logout, a 401 from
/// anywhere, an expired session), it stops and the cached orders are
/// cleared, so a signed-out device holds no customer names.
///
/// Call once from `main()` after `StaffSessionController.instance.init()`.
/// It acts on the current state at once (a restored session starts the feed)
/// and then on every change. A new sign-in with a new token restarts the
/// feed with that token. A 401 on the feed ends only the session whose
/// token the feed used, so a late 401 for an old session never signs out a
/// newer one. The token is only passed to the repository and the controller;
/// nothing here prints it.
///
/// Returns a function that undoes the binding (tests; the apps keep it for
/// their whole life).
VoidCallback bindOrderFeed({
  StaffSessionController? controller,
  OrderRepository? repository,
}) {
  final session = controller ?? StaffSessionController.instance;
  final repo = repository ?? OrderRepository.instance;

  void sync() {
    final current = session.session;
    if (current == null) {
      unawaited(repo.stop());
      return;
    }
    final token = current.token;
    unawaited(
      repo.start(
        staffHeaders: current.headers,
        onUnauthorized: () => session.endLocally(token: token),
      ),
    );
  }

  session.addListener(sync);
  // A signed-out start has nothing to stop and no one to notify.
  if (session.signedIn) sync();
  return () => session.removeListener(sync);
}
