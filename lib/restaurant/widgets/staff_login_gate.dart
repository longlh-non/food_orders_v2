// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../pages/staff_login_page.dart';
import '../state/staff_session_controller.dart';

/// Shows [child] (the restaurant app) only while a staff session is held,
/// otherwise the [StaffLoginPage].
///
/// Watches [StaffSessionController.instance]. When the session ends (logout,
/// or a 401 from any staff call), [child] leaves the tree, so everything in
/// it goes too: in the app, [child] is the `MaterialApp`'s Navigator (the
/// gate sits in `MaterialApp.builder`), so the menu editor and any open
/// dialog are gone and the orders page starts fresh after the next login.
///
/// The login screen gets its own small Navigator (the language picker's
/// menu needs one), outside any hero controller: the app's Navigator is
/// never in the tree at the same time.
class StaffLoginGate extends StatelessWidget {
  const StaffLoginGate({super.key, required this.child});

  /// What signed-in staff see.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final session = StaffSessionController.instance;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => session.signedIn
          ? child
          : HeroControllerScope.none(
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => const StaffLoginPage(),
                ),
              ),
            ),
    );
  }
}
