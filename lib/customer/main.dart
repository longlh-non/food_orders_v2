import 'dart:async';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';

import '../shared/l10n.dart';
import '../shared/theme.dart';
import 'pages/menu_page.dart';
import 'state/menu_state.dart';
import 'state/my_orders.dart';
import 'widgets/first_visit_language_prompt.dart';

/// Entry point for the customer app.
///
/// Run with: `flutter run -t lib/customer/main.dart -d chrome --web-port=8080`
/// or press F5 in VS Code and pick "Customer app (Chrome)".
///
/// `runApp` happens immediately so the UI shows while the menu loads in the
/// background. The customer app never reads the full order list (it is staff
/// only): [MyOrders] loads and follows only the orders this browser placed,
/// by their stored keys.
void main() {
  // Restore the saved language first, so the first frame is already in it.
  LocaleController.instance.init();
  // Fire-and-forget: the menu page shows a spinner until it
  // arrives, or an error with Retry if the backend is down.
  MenuState.instance.load();
  // Fire-and-forget too: reads the stored order keys, loads those orders and
  // follows them. It never throws; with no stored keys it does nothing.
  unawaited(MyOrders.instance.start());
  runApp(const CustomerApp());
}

/// The root widget of the customer app: a `MaterialApp` with the customer
/// theme whose home screen is the menu page. The first visit also asks for the
/// language ([FirstVisitLanguagePrompt]).
class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key});

  /// Builds the `MaterialApp`. It watches only the chosen language; each page watches its own state.
  @override
  Widget build(BuildContext context) {
    // Rebuilds the MaterialApp when the user picks another language.
    return ListenableBuilder(
      listenable: LocaleController.instance,
      builder: (context, _) => MaterialApp(
        onGenerateTitle: (context) =>
            AppLocalizations.of(context)!.appTitleCustomer,
        theme: customerTheme(),
        locale: LocaleController.instance.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const FirstVisitLanguagePrompt(child: MenuPage()),
      ),
    );
  }
}
