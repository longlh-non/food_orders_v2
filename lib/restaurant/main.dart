import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../shared/api/order_repository.dart';
import '../shared/l10n.dart';
import '../shared/theme.dart';
import 'pages/orders_page.dart';
import 'state/staff_session_controller.dart';
import 'widgets/staff_login_gate.dart';

/// Entry point for the restaurant app.
///
/// Run with: `flutter run -t lib/restaurant/main.dart -d chrome --web-port=8081`
/// or press F5 in VS Code and pick "Restaurant app (Chrome)".
///
/// Fire-and-forget setup while the UI comes up, then runApp. The order feed
/// is staff session only, so it starts only with a restored session (see
/// [_startOrderFeed]); only the OrdersPage uses the data.
void main() {
  // Restore the saved language first, so the first frame is already in it.
  LocaleController.instance.init();
  // Restore a saved staff session (if not expired), so the first frame is
  // already the right screen: the orders, or the login screen.
  StaffSessionController.instance.init();
  _startOrderFeed();
  runApp(const RestaurantApp());
}

/// Starts the staff order feed when a session was restored at startup.
/// Temporary: a sign-in after startup doesn't start it, and a sign-out
/// doesn't stop it, until `order-privacy-restaurant-feed` wires that.
void _startOrderFeed() {
  final controller = StaffSessionController.instance;
  final session = controller.session;
  if (session == null) return;
  unawaited(
    OrderRepository.instance.start(
      staffHeaders: session.headers,
      onUnauthorized: () => controller.endLocally(token: session.token),
    ),
  );
}

/// Root widget of the restaurant app: a [MaterialApp] with the restaurant
/// theme whose home screen is [OrdersPage], behind the staff login gate
/// ([StaffLoginGate]): signed out, the login screen shows instead of the
/// whole Navigator. It holds no state of its own.
class RestaurantApp extends StatelessWidget {
  const RestaurantApp({super.key});

  /// Builds the app shell (title, theme, language, login gate, home screen).
  /// It watches [LocaleController]; the gate watches the staff session and
  /// [OrdersPage] listens to the orders itself.
  @override
  Widget build(BuildContext context) {
    // Rebuilds the MaterialApp when the user picks another language.
    return ListenableBuilder(
      listenable: LocaleController.instance,
      builder: (context, _) => MaterialApp(
        onGenerateTitle: (context) =>
            AppLocalizations.of(context)!.appTitleRestaurant,
        theme: restaurantTheme(),
        locale: LocaleController.instance.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // The gate wraps the Navigator, so ending the session removes every
        // pushed page and dialog, not only the home screen.
        builder: (context, child) => StaffLoginGate(child: child!),
        home: const OrdersPage(),
      ),
    );
  }
}
