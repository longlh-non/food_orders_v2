import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/api/menu_admin_client.dart';
import 'package:food_orders/restaurant/pages/menu_edit_page.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';
import 'package:food_orders/restaurant/state/menu_admin_state.dart';
import 'package:food_orders/restaurant/state/staff_session_controller.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/l10n_app.dart';
import 'helpers/staff_session.dart';

Map<String, Object?> item(
  String id,
  String name, {
  num price = 4000,
  bool available = true,
}) => {
  'id': id,
  'name': name,
  'description': '',
  'price': price,
  'category': 'drink',
  'allowToppings': false,
  'image': null,
  'available': available,
};

http.Response json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<http.Request> patches;
  late Future<http.Response> Function(http.Request) onGet;
  late Future<http.Response> Function(http.Request) onPatch;
  late MenuAdminState state;

  setUp(() {
    patches = [];
    onGet = (_) async =>
        json([item('a', 'Trà đá'), item('b', 'Cà phê', price: 25000)]);
    onPatch = (r) async {
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      return json(
        item(
          r.url.pathSegments.last,
          r.url.pathSegments.last == 'a' ? 'Trà đá' : 'Cà phê',
          price: (body['price'] as num?) ?? 4000,
          available: (body['available'] as bool?) ?? true,
        ),
      );
    };
    useFakeStaffSession();
    final mock = MockClient((r) {
      if (r.method == 'GET') return onGet(r);
      patches.add(r);
      return onPatch(r);
    });
    state = MenuAdminState(
      api: OrderApiClient(client: mock),
      admin: MenuAdminClient(client: mock),
    );
  });
  tearDown(() {
    resetStaffSession();
    state.dispose();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    double width = 800,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      l10nApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: MenuEditPage(state: state),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder switchOf(String name) => find.descendant(
    of: find.widgetWithText(ListTile, name),
    matching: find.byType(Switch),
  );

  Finder editOf(String name) => find.byTooltip('Sửa giá $name');

  testWidgets('renders items with prices and switches', (tester) async {
    await pumpPage(tester);
    expect(find.text('Trà đá'), findsOneWidget);
    expect(find.textContaining('4.000 VNĐ'), findsOneWidget);
    expect(find.textContaining('25.000 VNĐ'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(2));
    expect(tester.widget<Switch>(switchOf('Trà đá')).value, isTrue);
  });

  testWidgets('shows a spinner while loading', (tester) async {
    final gate = Completer<http.Response>();
    onGet = (_) => gate.future;
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(l10nApp(home: MenuEditPage(state: state)));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete(json([item('a', 'Trà đá')]));
    await tester.pumpAndSettle();
    expect(find.text('Trà đá'), findsOneWidget);
  });

  testWidgets('error shows Retry, which reloads', (tester) async {
    onGet = (_) async => http.Response('x', 500);
    await pumpPage(tester);
    expect(find.text('Không tải được thực đơn.'), findsOneWidget);
    onGet = (_) async => json([item('a', 'Trà đá')]);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Trà đá'), findsOneWidget);
    expect(find.text('Không tải được thực đơn.'), findsNothing);
  });

  testWidgets('empty menu shows the empty message', (tester) async {
    onGet = (_) async => json([]);
    await pumpPage(tester);
    expect(find.text('Thực đơn đang trống.'), findsOneWidget);
  });

  testWidgets('a save sends the session at once: no credential dialog', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(switchOf('Trà đá'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(patches, hasLength(1));
    expect(jsonDecode(patches.single.body), {'available': false});
    expect(patches.single.headers['X-Staff-Session'], fakeStaffToken);
    expect(patches.single.headers.containsKey('X-Staff-Password'), isFalse);
    expect(tester.widget<Switch>(switchOf('Trà đá')).value, isFalse);
    expect(find.textContaining('Hết hàng'), findsOneWidget);
  });

  testWidgets('price dialog rejects bad input without calling the client', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(editOf('Trà đá'));
    await tester.pumpAndSettle();
    for (final bad in ['', 'abc', '-5', '1000001', '12.5']) {
      await tester.enterText(find.byType(TextField), bad);
      await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
      await tester.pump();
      expect(
        find.text('Nhập số nguyên từ 0 đến 1.000.000'),
        findsOneWidget,
        reason: bad,
      );
    }
    expect(patches, isEmpty);
    await tester.enterText(find.byType(TextField), '5000');
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
    await tester.pumpAndSettle();
    expect(jsonDecode(patches.single.body), {'price': 5000});
    expect(find.text('5.000 VNĐ · Còn hàng'), findsOneWidget);
  });

  for (final (label, act) in <(String, Future<void> Function(WidgetTester))>[
    ('sold-out switch', (tester) => tester.tap(switchOf('Trà đá'))),
    (
      'price',
      (tester) async {
        await tester.tap(editOf('Trà đá'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '5000');
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
      },
    ),
  ]) {
    testWidgets('401 on a $label save ends the session, sent once, no '
        'credential dialog', (tester) async {
      onPatch = (_) async => http.Response('x', 401);
      await pumpPage(tester);
      await act(tester);
      await tester.pumpAndSettle();
      expect(patches, hasLength(1));
      expect(StaffSessionController.instance.signedIn, isFalse);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Sai mã nhân viên hoặc mật khẩu'), findsNothing);
      expect(tester.widget<Switch>(switchOf('Trà đá')).value, isTrue);
    });
  }

  testWidgets('403 and 429 show their messages on the page', (tester) async {
    onPatch = (_) async => http.Response('x', 403);
    await pumpPage(tester);
    await tester.tap(switchOf('Trà đá'));
    await tester.pumpAndSettle();
    expect(
      find.text('Chức năng sửa thực đơn đang tắt trên máy chủ'),
      findsOneWidget,
    );
    expect(tester.widget<Switch>(switchOf('Trà đá')).value, isTrue);
    expect(StaffSessionController.instance.signedIn, isTrue);

    onPatch = (_) async =>
        http.Response('x', 429, headers: {'retry-after': '30'});
    await tester.tap(switchOf('Trà đá'));
    await tester.pumpAndSettle();
    expect(
      find.text('Thử sai quá nhiều lần. Thử lại sau 30 giây.'),
      findsOneWidget,
    );
  });

  testWidgets('the row is disabled while saving', (tester) async {
    final gate = Completer<http.Response>();
    onPatch = (_) => gate.future;
    await pumpPage(tester);
    await tester.tap(switchOf('Trà đá'));
    await tester.pump();
    expect(tester.widget<Switch>(switchOf('Trà đá')).onChanged, isNull);
    expect(editOf('Trà đá'), findsNothing);
    expect(tester.widget<Switch>(switchOf('Cà phê')).onChanged, isNotNull);
    gate.complete(json(item('a', 'Trà đá', available: false)));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(switchOf('Trà đá')).onChanged, isNotNull);
  });

  testWidgets('the token never appears in the widget tree', (tester) async {
    await pumpPage(tester);
    await tester.tap(switchOf('Trà đá'));
    await tester.pumpAndSettle();
    // Also after a failure that shows an error.
    onPatch = (_) async => http.Response(fakeStaffToken, 403);
    await tester.tap(switchOf('Trà đá'));
    await tester.pumpAndSettle();

    expect(find.textContaining(fakeStaffToken), findsNothing);
    expect(
      find.byWidgetPredicate((w) {
        if (w is Text) return (w.data ?? '').contains(fakeStaffToken);
        if (w is EditableText) {
          return w.controller.text.contains(fakeStaffToken);
        }
        if (w is Tooltip) return (w.message ?? '').contains(fakeStaffToken);
        return false;
      }),
      findsNothing,
    );
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('fits at 360 px (text x$scale), with an error and dialogs', (
      tester,
    ) async {
      onPatch = (_) async => http.Response('x', 403);
      await pumpPage(tester, width: 360, textScale: scale);
      expect(tester.takeException(), isNull);
      await tester.tap(switchOf('Trà đá'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Chức năng sửa thực đơn đang tắt trên máy chủ'),
        findsOneWidget,
      );
      await tester.tap(editOf('Trà đá'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'x');
      await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('OrdersPage', () {
    setUp(() => OrderRepository.instance.setOrdersForTest(const []));
    tearDown(() => OrderRepository.instance.setOrdersForTest(const []));

    testWidgets('the menu button opens the editing page', (tester) async {
      final mock = MockClient((_) async => json([item('a', 'Trà đá')]));
      OrderRepository.instance.setApiForTest(OrderApiClient(client: mock));
      addTearDown(
        () => OrderRepository.instance.setApiForTest(OrderApiClient()),
      );
      await tester.pumpWidget(l10nApp(home: OrdersPage(chime: () {})));
      expect(find.byTooltip('Chỉnh sửa thực đơn'), findsOneWidget);
      // The export and bell buttons are still there.
      expect(find.byTooltip('Xuất đơn hàng theo tháng'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none), findsOneWidget);
      await tester.tap(find.byTooltip('Chỉnh sửa thực đơn'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(MenuEditPage), findsOneWidget);
      expect(find.text('Chỉnh sửa thực đơn'), findsWidgets);
      // The page makes its own client; under flutter test it answers 400, so
      // the load fails and the page settles on its error state.
      await tester.pumpAndSettle();
      await goBack(tester);
      await tester.pumpAndSettle();
      expect(find.byType(MenuEditPage), findsNothing);
    });
  });
}
