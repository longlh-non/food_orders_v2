import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/api/menu_admin_client.dart';
import 'package:food_orders/restaurant/api/staff_session_client.dart';
import 'package:food_orders/restaurant/main.dart';
import 'package:food_orders/restaurant/pages/menu_edit_page.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';
import 'package:food_orders/restaurant/pages/staff_login_page.dart';
import 'package:food_orders/restaurant/state/menu_admin_state.dart';
import 'package:food_orders/restaurant/state/staff_session_controller.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:food_orders/shared/widgets/language_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/l10n_app.dart';
import 'helpers/orders_page.dart';
import 'helpers/staff_session.dart';

// Obviously fake test values.
const staffId = 'test-staff';
const password = 'test-password-1234';

http.Response loginReply({String token = fakeStaffToken}) => http.Response(
  jsonEncode({
    'token': token,
    'expiresAt': DateTime.now()
        .toUtc()
        .add(const Duration(hours: 16))
        .toIso8601String(),
    'lifetimeSeconds': 57600,
  }),
  200,
  headers: {'content-type': 'application/json'},
);

Finder field(String label) => find.widgetWithText(TextField, label);
Finder loginButton() => find.widgetWithText(FilledButton, 'Đăng nhập');

Future<void> typeLogin(
  WidgetTester tester, {
  String id = staffId,
  String pass = password,
  String? label,
}) async {
  await tester.enterText(field('Mã nhân viên'), id);
  await tester.enterText(field('Mật khẩu nhân viên'), pass);
  if (label != null) {
    await tester.enterText(field('Tên thiết bị (không bắt buộc)'), label);
  }
  await tester.pump();
}

/// True when [secret] shows anywhere on screen: a text, a field, a tooltip.
bool showsAnywhere(String secret) => find
    .byWidgetPredicate((w) {
      if (w is Text) return (w.data ?? '').contains(secret);
      if (w is EditableText) return w.controller.text.contains(secret);
      if (w is Tooltip) return (w.message ?? '').contains(secret);
      return false;
    })
    .evaluate()
    .isNotEmpty;

void main() {
  late List<http.Request> staffRequests;
  late List<http.Request> orderRequests;
  late Future<http.Response> Function(http.Request) onOrderCall;

  setUp(() {
    staffRequests = [];
    orderRequests = [];
    onOrderCall = (_) async => http.Response('x', 500);
    OrderRepository.instance
      ..setApiForTest(
        OrderApiClient(
          client: MockClient((r) {
            orderRequests.add(r);
            return onOrderCall(r);
          }),
        ),
      )
      ..setOrdersForTest(const []);
    LocaleController.instance.setLocale(LocaleController.defaultLocale);
  });
  tearDown(() {
    resetStaffSession();
    OrderRepository.instance
      ..setApiForTest(OrderApiClient())
      ..setOrdersForTest(const []);
    LocaleController.instance.setLocale(LocaleController.defaultLocale);
  });

  /// A signed-out controller whose `/staff/*` calls answer with [respond].
  StaffSessionController signedOut(
    Future<http.Response> Function(http.Request) respond, {
    FakeStaffStorage? storage,
  }) => useFakeStaffSession(
    signedIn: false,
    storage: storage,
    respond: respond,
    requests: staffRequests,
  );

  group('the gate', () {
    testWidgets('signed out: the login screen, not the orders page', (
      tester,
    ) async {
      signedOut((_) async => loginReply());
      await tester.pumpWidget(const RestaurantApp());
      expect(find.byType(StaffLoginPage), findsOneWidget);
      expect(find.byType(OrdersPage), findsNothing);
      expect(find.text('Đăng nhập nhân viên'), findsOneWidget);
      // The language picker stays available.
      expect(find.byType(LanguagePicker), findsOneWidget);
      // No "session ended" note on a first visit.
      expect(
        find.text('Phiên đăng nhập đã hết, vui lòng đăng nhập lại'),
        findsNothing,
      );
    });

    testWidgets('signing in shows the orders page; the fields are cleared', (
      tester,
    ) async {
      final storage = FakeStaffStorage();
      final printed = <String>[];
      final previousPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add('$message');
      addTearDown(() => debugPrint = previousPrint);

      // Restored in the body too: Flutter 3.47.7 checks the debug variables
      // before tear-downs run (addTearDown stays as a backstop).
      try {
        final session = signedOut((_) async => loginReply(), storage: storage);
        await tester.pumpWidget(const RestaurantApp());
        await typeLogin(tester);
        await tester.tap(loginButton());
        await tester.pumpAndSettle();

        expect(find.byType(OrdersPage), findsOneWidget);
        expect(find.byType(StaffLoginPage), findsNothing);
        expect(session.signedIn, isTrue);
        expect(storage.value?.token, fakeStaffToken);
        final request = staffRequests.single;
        expect(request.url.path, '/api/staff/login');
        expect(jsonDecode(request.body), {'id': staffId, 'password': password});
        // The token is never shown or printed.
        expect(find.textContaining(fakeStaffToken), findsNothing);
        expect(showsAnywhere(fakeStaffToken), isFalse);
        expect(printed.join('\n'), isNot(contains(fakeStaffToken)));
        expect(showsAnywhere(password), isFalse);
      } finally {
        debugPrint = previousPrint;
      }
    });

    testWidgets('a stored valid session goes straight to the orders page', (
      tester,
    ) async {
      final storage = FakeStaffStorage()..value = fakeStaffSession();
      final controller = signedOut((_) async => loginReply(), storage: storage)
        ..init();
      expect(controller.signedIn, isTrue);
      await tester.pumpWidget(const RestaurantApp());
      expect(find.byType(OrdersPage), findsOneWidget);
      expect(find.byType(StaffLoginPage), findsNothing);
    });

    testWidgets('a stored expired session shows the login screen, saying the '
        'session ended', (tester) async {
      final storage = FakeStaffStorage()
        ..value = StaffSession(
          token: fakeStaffToken,
          expiresAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
        );
      signedOut((_) async => loginReply(), storage: storage).init();
      await tester.pumpWidget(const RestaurantApp());
      expect(find.byType(StaffLoginPage), findsOneWidget);
      expect(find.byType(OrdersPage), findsNothing);
      expect(storage.value, isNull);
      expect(
        find.text('Phiên đăng nhập đã hết, vui lòng đăng nhập lại'),
        findsOneWidget,
      );
    });
  });

  group('the login screen', () {
    Future<void> pumpLogin(WidgetTester tester) =>
        tester.pumpWidget(const RestaurantApp());

    for (final (status, headers, message) in [
      (401, <String, String>{}, 'Sai mã nhân viên hoặc mật khẩu'),
      (403, <String, String>{}, 'Máy chủ chưa bật đăng nhập nhân viên'),
      (
        429,
        {'retry-after': '37'},
        'Thử sai quá nhiều lần. Thử lại sau 37 giây.',
      ),
      (429, <String, String>{}, 'Thử sai quá nhiều lần. Vui lòng thử lại sau.'),
      (500, <String, String>{}, 'Không đăng nhập được, vui lòng thử lại'),
      (400, <String, String>{}, 'Không đăng nhập được, vui lòng thử lại'),
    ]) {
      testWidgets('HTTP $status ${headers.isEmpty ? '' : 'with $headers '}'
          'shows "$message"', (tester) async {
        final session = signedOut(
          (_) async => http.Response('server text', status, headers: headers),
        );
        await pumpLogin(tester);
        await typeLogin(tester);
        await tester.tap(loginButton());
        await tester.pumpAndSettle();

        expect(find.text(message), findsOneWidget);
        expect(find.textContaining('server text'), findsNothing);
        expect(session.signedIn, isFalse);
        expect(find.byType(StaffLoginPage), findsOneWidget);
      });
    }

    testWidgets('a wrong password clears the password field, keeps the ID', (
      tester,
    ) async {
      signedOut((_) async => http.Response('x', 401));
      await pumpLogin(tester);
      await typeLogin(tester);
      await tester.tap(loginButton());
      await tester.pumpAndSettle();
      String text(String label) =>
          tester.widget<TextField>(field(label)).controller!.text;
      expect(text('Mật khẩu nhân viên'), isEmpty);
      expect(text('Mã nhân viên'), staffId);
    });

    testWidgets('no answer shows the failed text', (tester) async {
      signedOut((_) async => throw http.ClientException('refused'));
      await pumpLogin(tester);
      await typeLogin(tester);
      await tester.tap(loginButton());
      await tester.pumpAndSettle();
      expect(
        find.text('Không đăng nhập được, vui lòng thử lại'),
        findsOneWidget,
      );
    });

    testWidgets('the password field is obscured, with no autofill', (
      tester,
    ) async {
      signedOut((_) async => loginReply());
      await pumpLogin(tester);
      final pass = tester.widget<TextField>(field('Mật khẩu nhân viên'));
      expect(pass.obscureText, isTrue);
      expect(pass.autofillHints, isEmpty);
      final id = tester.widget<TextField>(field('Mã nhân viên'));
      expect(id.obscureText, isFalse);
      expect(id.autofillHints, isEmpty);
    });

    testWidgets('the button is off until both fields are filled', (
      tester,
    ) async {
      signedOut((_) async => loginReply());
      await pumpLogin(tester);
      expect(tester.widget<FilledButton>(loginButton()).onPressed, isNull);
      await tester.enterText(field('Mã nhân viên'), staffId);
      await tester.pump();
      expect(tester.widget<FilledButton>(loginButton()).onPressed, isNull);
      await tester.enterText(field('Mật khẩu nhân viên'), password);
      await tester.pump();
      expect(tester.widget<FilledButton>(loginButton()).onPressed, isNotNull);
    });

    testWidgets('a double tap sends one request; busy while waiting', (
      tester,
    ) async {
      final hold = Completer<http.Response>();
      signedOut((_) => hold.future);
      await pumpLogin(tester);
      await typeLogin(tester);
      await tester.tap(loginButton());
      await tester.pump();
      expect(find.text('Đang đăng nhập...'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Đang đăng nhập...'),
        warnIfMissed: false,
      );
      // Submitting from the keyboard is ignored too.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(staffRequests, hasLength(1));
      hold.complete(loginReply());
      await tester.pumpAndSettle();
      expect(staffRequests, hasLength(1));
      expect(find.byType(OrdersPage), findsOneWidget);
    });

    testWidgets('non-plain characters are refused before any request', (
      tester,
    ) async {
      signedOut((_) async => loginReply());
      await pumpLogin(tester);
      await typeLogin(tester, id: 'nhân-viên');
      await tester.tap(loginButton());
      await tester.pumpAndSettle();
      expect(
        find.text('Chỉ dùng chữ không dấu, số và ký hiệu thông thường'),
        findsOneWidget,
      );
      expect(staffRequests, isEmpty);
    });

    testWidgets('the device label is sent only when typed, trimmed', (
      tester,
    ) async {
      signedOut((_) async => loginReply());
      await pumpLogin(tester);
      await typeLogin(tester, label: '  Tablet bếp  ');
      await tester.tap(loginButton());
      await tester.pumpAndSettle();
      expect(jsonDecode(staffRequests.single.body), {
        'id': staffId,
        'password': password,
        'deviceLabel': 'Tablet bếp',
      });
    });

    testWidgets('the device label field keeps at most 40 characters', (
      tester,
    ) async {
      signedOut((_) async => loginReply());
      await pumpLogin(tester);
      await tester.enterText(field('Tên thiết bị (không bắt buộc)'), 'x' * 60);
      await tester.pump();
      expect(
        tester
            .widget<TextField>(field('Tên thiết bị (không bắt buộc)'))
            .controller!
            .text,
        hasLength(40),
      );
    });

    for (final locale in ['vi', 'de', 'ru', 'lo']) {
      testWidgets('fits at 360 px, text x2.0 ($locale), with the note and an '
          'error', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        // Signed in, then ended by a 401, so the note shows; the next login
        // is refused (429), so an error shows too.
        signedOut((_) async => http.Response('x', 429))
          ..signIn(fakeStaffSession())
          ..endLocally();
        await tester.pumpWidget(
          l10nApp(
            locale: Locale(locale),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
            home: const StaffLoginPage(),
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField).at(0), staffId);
        await tester.enterText(find.byType(TextField).at(1), password);
        await tester.pump();
        final button = find.byType(FilledButton);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final l10n = lookupAppLocalizations(Locale(locale));
        expect(find.text(l10n.tooManyTriesLater), findsOneWidget);
      });
    }
  });

  group('logout', () {
    testWidgets('the button signs out at once and tells the server', (
      tester,
    ) async {
      final storage = FakeStaffStorage();
      useFakeStaffSession(storage: storage, requests: staffRequests);
      await tester.pumpWidget(const RestaurantApp());
      expect(find.byType(OrdersPage), findsOneWidget);

      await tester.tap(find.byTooltip('Đăng xuất'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(StaffLoginPage), findsOneWidget);
      expect(find.byType(OrdersPage), findsNothing);
      expect(storage.value, isNull);
      expect(staffRequests.single.url.path, '/api/staff/logout');
      expect(staffRequests.single.headers['X-Staff-Session'], fakeStaffToken);
      // A plain logout is not "the session ended".
      expect(
        find.text('Phiên đăng nhập đã hết, vui lòng đăng nhập lại'),
        findsNothing,
      );
    });

    testWidgets('a failed server call changes nothing visible', (tester) async {
      useFakeStaffSession(
        requests: staffRequests,
        respond: (_) async => throw http.ClientException('down'),
      );
      await tester.pumpWidget(const RestaurantApp());
      await tester.tap(find.byTooltip('Đăng xuất'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(StaffLoginPage), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(StaffSessionController.instance.signedIn, isFalse);
    });
  });

  group('a 401 on a staff action', () {
    final now = DateTime.utc(2026, 11, 19, 10);
    Order transfer() => Order(
      id: 'order-482913',
      customerName: 'An',
      items: [OrderItem(name: 'Trà đá', quantity: 1, price: 4000)],
      status: OrderStatus.awaiting_payment,
      placedAt: DateTime(2026, 11, 19),
      paymentMethod: PaymentMethod.bank_transfer,
      paymentDueAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );

    testWidgets('confirm payment: the login screen shows with the ended note; '
        'not retried; no credential dialog', (tester) async {
      useFakeStaffSession(requests: staffRequests);
      onOrderCall = (_) async => http.Response('x', 401);
      OrderRepository.instance.setOrdersForTest([transfer()]);
      await tester.pumpWidget(const RestaurantApp());
      await tester.tap(find.widgetWithText(FilledButton, 'Đã nhận thanh toán'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chuyển sang Đang chuẩn bị'));
      await tester.pumpAndSettle();

      expect(find.byType(StaffLoginPage), findsOneWidget);
      expect(find.byType(OrdersPage), findsNothing);
      expect(
        find.text('Phiên đăng nhập đã hết, vui lòng đăng nhập lại'),
        findsOneWidget,
      );
      expect(orderRequests, hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
      // No logout call: the token is already dead on the server.
      expect(staffRequests, isEmpty);

      // After the next login the action is not replayed.
      StaffSessionController.instance.signIn(fakeStaffSession());
      await tester.pumpAndSettle();
      expect(find.byType(OrdersPage), findsOneWidget);
      expect(orderRequests, hasLength(1));
    });

    testWidgets('a menu save with the editor open: the editor is gone after '
        'the 401, and the orders page starts fresh after the next login', (
      tester,
    ) async {
      useFakeStaffSession();
      final menuCalls = <http.Request>[];
      final mock = MockClient((r) async {
        if (r.method == 'GET') {
          return http.Response(
            '[{"id":"a","name":"Trà đá","description":"","price":4000,'
            '"category":"drink","allowToppings":false,"image":null,'
            '"available":true}]',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        menuCalls.add(r);
        return http.Response('x', 401);
      });
      final state = MenuAdminState(
        api: OrderApiClient(client: mock),
        admin: MenuAdminClient(client: mock),
      );
      addTearDown(state.dispose);
      await tester.pumpWidget(const RestaurantApp());
      // Open the editor on the app's own Navigator, as the AppBar button
      // does, but with a state whose calls the test controls.
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (_) => MenuEditPage(state: state),
              ),
            ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MenuEditPage), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(menuCalls, hasLength(1));
      expect(find.byType(MenuEditPage), findsNothing);
      expect(find.byType(StaffLoginPage), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      StaffSessionController.instance.signIn(fakeStaffSession());
      await tester.pumpAndSettle();
      expect(find.byType(OrdersPage), findsOneWidget);
      expect(find.byType(MenuEditPage), findsNothing);
      expect(menuCalls, hasLength(1));
    });

    testWidgets('an open dialog (the export) is gone when the session ends', (
      tester,
    ) async {
      useFakeStaffSession();
      await tester.pumpWidget(const RestaurantApp());
      await tester.tap(find.byTooltip('Xuất đơn hàng theo tháng'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      StaffSessionController.instance.endLocally();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(StaffLoginPage), findsOneWidget);
    });

    testWidgets('the existing badge still counts with a signed-in session', (
      tester,
    ) async {
      useFakeStaffSession();
      OrderRepository.instance.setOrdersForTest([transfer()]);
      await tester.pumpWidget(l10nApp(home: OrdersPage(now: () => now)));
      expect(bellCount(1), findsOneWidget);
    });
  });
}
