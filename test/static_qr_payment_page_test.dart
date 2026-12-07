import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/download/image_save.dart' show SaveOutcome;
import 'package:food_orders/customer/pages/static_qr_payment_page.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'helpers/l10n_app.dart';

/// A 1 x 1 PNG, so the "picture loaded" state can be shown without a
/// network.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

const message =
    'Vui lòng chuyển khoản 25.000 VNĐ vào tài khoản dưới đây hoặc quét mã '
    'được dán tại quán sau đó thông báo với chủ quán. Rất chân thành cảm ơn!';
const noteLine = 'Nội dung chuyển khoản: 1 Xoi thit (Them cha)';
const note = '1 Xoi thit (Them cha)';
const received = 'Đã nhận thanh toán. Cảm ơn bạn!';
const copyFailed =
    'Không sao chép được. Vui lòng tự gõ nội dung trên khi chuyển khoản.';
const cashView = 'Đơn của bạn sẽ được thanh toán bằng tiền mặt.';
const cancelledView = 'Đơn của bạn đã bị hủy.';
const qrFailed = 'Không tải được mã QR.';
const notFoundHere =
    'Không tìm thấy đơn này trên thiết bị. Vui lòng hỏi chủ quán.';
const switchFailed = 'Không thực hiện được. Vui lòng thử lại.';
const awaitingLine = 'Sau khi chuyển khoản, hãy báo với chủ quán để xác nhận.';

Order order({
  OrderStatus status = OrderStatus.awaiting_payment,
  PaymentMethod method = PaymentMethod.bank_transfer_static,
}) => Order(
  id: 'o1',
  customerName: 'An',
  items: [
    OrderItem(
      name: 'Xôi thịt',
      quantity: 1,
      price: 15000,
      toppings: const [OrderTopping(name: 'Thêm chả', price: 10000)],
    ),
  ],
  status: status,
  placedAt: DateTime(2026, 11, 19, 10),
  paymentMethod: method,
);

http.Response json(Object? body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// A well-formed customer key (43 base64url characters).
const testOrderKey = 'k0123456789abcdefghijklmnopqrstuvwxyzABCD_-';

void main() {
  late List<String> imageUrls;
  late List<(String, String)> saves;
  late SaveOutcome saveResult;
  late int infoCalls;
  late Future<http.Response> Function() onInfo;
  late List<http.Request> posts;
  late Future<http.Response> Function(http.Request) onPost;
  late Future<http.Response> Function(http.Request) onGet;
  late List<String> clipboard;

  setUp(() {
    imageUrls = [];
    saves = [];
    saveResult = SaveOutcome.shared;
    infoCalls = 0;
    onInfo = () async =>
        json({'transferEnabled': false, 'staticQrImage': 'qr-shop.png'});
    posts = [];
    onPost = (_) async => json(
      order(status: OrderStatus.preparing, method: PaymentMethod.cash).toJson(),
    );
    // The store's own `GET /my-orders`: answers with what it holds.
    onGet = (_) async =>
        json([for (final o in MyOrders.instance.orders) o.toJson()]);
    clipboard = [];
    MyOrders.instance
      ..setApiForTest(
        OrderApiClient(
          client: MockClient((r) {
            if (r.method == 'GET') return onGet(r);
            posts.add(r);
            return onPost(r);
          }),
        ),
      )
      ..clearForTest();
    // As if this browser placed o1: the store holds it with its key.
    MyOrders.instance.seedForTest([order()], keys: {'o1': testOrderKey});
  });
  tearDown(() {
    MyOrders.instance
      ..clearForTest()
      ..setApiForTest(OrderApiClient());
  });

  /// Puts the test PNG into the image cache, so the page shows it at once.
  Future<void> cachePng(WidgetTester tester) async {
    await tester.runAsync(() async {
      final done = Completer<void>();
      final stream = MemoryImage(png).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, _) {
          stream.removeListener(listener);
          if (!done.isCompleted) done.complete();
        },
        onError: (e, _) {
          if (!done.isCompleted) done.completeError(e);
        },
      );
      stream.addListener(listener);
      await done.future;
    });
  }

  Future<void> open(
    WidgetTester tester, {
    bool canSave = true,
    double width = 800,
    double height = 1400,
    double scale = 1.0,
    Locale locale = const Locale('vi'),
    ImageProvider Function(String url)? provider,
    CopyText? copy,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final client = PaymentClient(
      client: MockClient((r) {
        infoCalls++;
        return onInfo();
      }),
    );
    await tester.pumpWidget(
      l10nApp(
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: StaticQrPaymentPage(
          orderId: 'o1',
          paymentClient: client,
          canSaveImage: canSave,
          saveImage: (url, name) async {
            saves.add((url, name));
            return saveResult;
          },
          prepareImage: (_, _) async {},
          copyText: copy,
          imageProvider:
              provider ??
              (url) {
                imageUrls.add(url);
                return MemoryImage(png);
              },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Finder downloadButton() => find.text('Tải mã QR');
  Finder retry() => find.widgetWithText(OutlinedButton, 'Thử lại');
  Finder cashButton() =>
      find.widgetWithText(OutlinedButton, 'Chuyển sang tiền mặt');

  void setOrder(Order o) =>
      MyOrders.instance.seedForTest([o], keys: {'o1': testOrderKey});

  group('waiting for the transfer', () {
    testWidgets('message with the amount, the picture from imageUrlForName, '
        'the note, copy, download, the helper line and switch to cash', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      expect(find.text(message), findsOneWidget);
      expect(imageUrls, isNotEmpty);
      expect(imageUrls.toSet(), {'/api/images/qr-shop.png'});
      expect(imageUrls.first, OrderApiClient.imageUrlForName('qr-shop.png'));
      final image = tester.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.contain);
      expect(image.semanticLabel, 'Mã QR chuyển khoản của quán');
      expect(find.text(noteLine), findsOneWidget);
      expect(find.text('Sao chép nội dung'), findsOneWidget);
      expect(downloadButton(), findsOneWidget);
      expect(find.text(awaitingLine), findsOneWidget);
      expect(cashButton(), findsOneWidget);
      // No countdown, no renew question.
      expect(find.textContaining('Còn lại'), findsNothing);
      expect(find.text('Tạo mã QR mới'), findsNothing);
    });

    testWidgets('the download button is hidden when the platform can\'t save', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester, canSave: false);
      expect(downloadButton(), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('no bank name, account number or holder; no drawn QR', (
      tester,
    ) async {
      onInfo = () async => json({
        'transferEnabled': true,
        'bankName': 'ACB',
        'accountNumber': '123456789',
        'accountName': 'QUAN XOI',
        'staticQrImage': 'qr-shop.png',
      });
      await cachePng(tester);
      await open(tester);
      for (final text in ['ACB', '123456789', 'QUAN XOI', 'Ngân hàng']) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('copy puts exactly the items text on the clipboard', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(clipboard, [note]);
      expect(find.text('Đã sao chép'), findsOneWidget);
    });

    testWidgets('a refused clipboard shows the failure text, not "copied"', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.setData'
            ? throw PlatformException(code: 'denied')
            : null,
      );
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(find.text('Đã sao chép'), findsNothing);
      expect(find.text(copyFailed), findsOneWidget);
      expect(
        find.text('Không thực hiện được. Vui lòng thử lại.'),
        findsNothing,
      );
    });

    testWidgets('a copy that fails in every way asks to type the note', (
      tester,
    ) async {
      await cachePng(tester);
      final copied = <String>[];
      await open(
        tester,
        copy: (text) async {
          copied.add(text);
          return false;
        },
      );
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(copied, [note]);
      expect(find.text('Đã sao chép'), findsNothing);
      expect(find.text(copyFailed), findsOneWidget);
      expect(
        find.text('Không thực hiện được. Vui lòng thử lại.'),
        findsNothing,
      );
    });

    testWidgets('a copy that works (e.g. the http fallback) says "copied" '
        'and clears the failure text', (tester) async {
      await cachePng(tester);
      var result = false;
      final copied = <String>[];
      await open(
        tester,
        copy: (text) async {
          copied.add(text);
          return result;
        },
      );
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(find.text(copyFailed), findsOneWidget);
      result = true;
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(copied, [note, note]);
      expect(find.text('Đã sao chép'), findsOneWidget);
      expect(find.text(copyFailed), findsNothing);
      expect(clipboard, isEmpty);
    });

    testWidgets('the copy failure text is cleared when the order changes', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester, copy: (_) async => false);
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(find.text(copyFailed), findsOneWidget);
      setOrder(order(status: OrderStatus.paid));
      await tester.pump();
      setOrder(order());
      await tester.pump();
      expect(find.text(copyFailed), findsNothing);
    });

    testWidgets('"copied" is cleared when the order changes', (tester) async {
      await cachePng(tester);
      await open(tester);
      await tester.tap(find.text('Sao chép nội dung'));
      await tester.pump();
      expect(find.text('Đã sao chép'), findsOneWidget);
      setOrder(order(status: OrderStatus.paid));
      await tester.pump();
      setOrder(order());
      await tester.pump();
      expect(find.text('Đã sao chép'), findsNothing);
      expect(find.text('Sao chép nội dung'), findsOneWidget);
    });

    testWidgets('download saves the picture once, under its own name; a '
        'failure says so', (tester) async {
      await cachePng(tester);
      await open(tester);
      await tester.tap(downloadButton());
      await tester.pump();
      expect(saves, [('/api/images/qr-shop.png', 'qr-shop.png')]);
      expect(find.text('Không tải xuống được mã QR'), findsNothing);

      saveResult = SaveOutcome.failed;
      await tester.tap(downloadButton());
      await tester.pump();
      expect(saves, hasLength(2));
      expect(find.text('Không tải xuống được mã QR'), findsOneWidget);
    });

    for (final (code, amount) in [('en', '25.000 VNĐ'), ('ja', '25.000 VNĐ')]) {
      testWidgets('the message renders in $code with the amount', (
        tester,
      ) async {
        await cachePng(tester);
        await open(tester, locale: Locale(code));
        expect(find.textContaining(amount), findsOneWidget);
        expect(find.text(message), findsNothing);
      });
    }
  });

  group('switch to cash', () {
    testWidgets('success shows the cash view, no picture', (tester) async {
      await cachePng(tester);
      await open(tester);
      await tester.tap(cashButton());
      await tester.pumpAndSettle();
      expect(posts.single.url.path, '/api/orders/o1/switch-to-cash');
      expect(posts.single.headers['X-Order-Key'], testOrderKey);
      expect(find.text(cashView), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a 404: the not-found-here text, no failure text', (
      tester,
    ) async {
      onPost = (_) async => http.Response('x', 404);
      await cachePng(tester);
      await open(tester);
      await tester.tap(cashButton());
      await tester.pumpAndSettle();
      expect(find.text(notFoundHere), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.text(switchFailed), findsNothing);
    });

    testWidgets('no stored key: the not-found-here text, nothing sent', (
      tester,
    ) async {
      MyOrders.instance.clearForTest();
      await open(tester);
      expect(find.text(notFoundHere), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(posts, isEmpty);
    });

    testWidgets('409: re-reads the orders and shows the new state', (
      tester,
    ) async {
      onPost = (_) async => http.Response('x', 409);
      onGet = (_) async => json([order(status: OrderStatus.paid).toJson()]);
      await cachePng(tester);
      await open(tester);
      await tester.tap(cashButton());
      await tester.pumpAndSettle();
      expect(find.text(received), findsOneWidget);
    });

    testWidgets('409 with nothing changed shows the short note', (
      tester,
    ) async {
      onPost = (_) async => http.Response('x', 409);
      onGet = (_) async => json([order().toJson()]);
      await cachePng(tester);
      await open(tester);
      await tester.tap(cashButton());
      await tester.pump();
      await tester.pump();
      expect(find.text('Đơn vừa thay đổi, đang kiểm tra lại'), findsOneWidget);
    });

    testWidgets('409 with a re-read that never answers: the button comes '
        'back after the timeout', (tester) async {
      onPost = (_) async => http.Response('x', 409);
      final never = Completer<http.Response>();
      onGet = (_) => never.future;
      await cachePng(tester);
      await open(tester);
      await tester.tap(cashButton());
      await tester.pump();
      expect(tester.widget<OutlinedButton>(cashButton()).onPressed, isNull);
      await tester.pump(const Duration(seconds: 16));
      expect(tester.widget<OutlinedButton>(cashButton()).onPressed, isNotNull);
    });

    testWidgets('a failure shows the failure text; the picture stays', (
      tester,
    ) async {
      onPost = (_) async => http.Response('x', 500);
      await cachePng(tester);
      await open(tester);
      await tester.tap(cashButton());
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Không thực hiện được. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsOneWidget);
    });
  });

  group('the order changes while the page is open', () {
    for (final status in [
      OrderStatus.paid,
      OrderStatus.preparing,
      OrderStatus.finished,
    ]) {
      testWidgets('${status.name}: the received view, no picture', (
        tester,
      ) async {
        await cachePng(tester);
        await open(tester);
        setOrder(order(status: status));
        await tester.pump();
        expect(find.text(received), findsOneWidget);
        expect(find.byType(Image), findsNothing);
        expect(find.text('Về menu'), findsOneWidget);
      });
    }

    testWidgets('switched to cash by staff: the cash view', (tester) async {
      await cachePng(tester);
      await open(tester);
      setOrder(
        order(status: OrderStatus.preparing, method: PaymentMethod.cash),
      );
      await tester.pump();
      expect(find.text(cashView), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('cancelled: a plain cancelled view, no question', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      setOrder(order(status: OrderStatus.cancelled));
      await tester.pump();
      expect(find.text(cancelledView), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(cashButton(), findsNothing);
    });

    testWidgets('paid back to awaiting_payment: the picture again', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      setOrder(order(status: OrderStatus.paid));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      setOrder(order());
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text(message), findsOneWidget);
    });
  });

  group('QR unavailable', () {
    Future<void> expectUnavailable(WidgetTester tester) async {
      expect(find.text(qrFailed), findsOneWidget);
      expect(retry(), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(downloadButton(), findsNothing);
      // The note, copy and switch to cash stay usable.
      expect(find.text(noteLine), findsOneWidget);
      expect(find.text('Sao chép nội dung'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(cashButton()).onPressed, isNotNull);
    }

    testWidgets('the info fetch fails; Retry refetches and shows the picture', (
      tester,
    ) async {
      onInfo = () async => http.Response('x', 500);
      await cachePng(tester);
      await open(tester);
      await expectUnavailable(tester);
      expect(infoCalls, 1);

      onInfo = () async =>
          json({'transferEnabled': false, 'staticQrImage': 'qr-shop.png'});
      await tester.tap(retry());
      await tester.pump();
      await tester.pump();
      expect(infoCalls, 2);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text(qrFailed), findsNothing);
      expect(downloadButton(), findsOneWidget);
    });

    for (final (label, body) in [
      ('staticQrImage null', {'transferEnabled': false, 'staticQrImage': null}),
      (
        'staticQrImage absent',
        {
          'transferEnabled': true,
          'bankName': 'A',
          'accountNumber': '1',
          'accountName': 'B',
        },
      ),
      ('a bad name', {'transferEnabled': false, 'staticQrImage': '../x.png'}),
    ]) {
      testWidgets('$label: the unavailable state, no picture', (tester) async {
        onInfo = () async => json(body);
        await open(tester);
        await expectUnavailable(tester);
        expect(find.byType(Image), findsNothing);
        expect(imageUrls, isEmpty);
      });
    }

    testWidgets('the picture fails to load: the unavailable state; Retry '
        'loads it again', (tester) async {
      var fail = true;
      await cachePng(tester);
      await open(
        tester,
        provider: (url) {
          imageUrls.add(url);
          // The test environment answers every network request with an
          // error, like a missing file.
          return fail ? NetworkImage(url) : MemoryImage(png);
        },
      );
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pump();
      await expectUnavailable(tester);

      fail = false;
      await tester.tap(retry());
      await tester.pump();
      await tester.pump();
      expect(find.text(qrFailed), findsNothing);
      expect(downloadButton(), findsOneWidget);
    });
  });

  group('the key is stored but the order is not loaded', () {
    testWidgets('spinner, checking text and a Menu button', (tester) async {
      MyOrders.instance.seedForTest(
        const [],
        keys: {'o1': testOrderKey},
        unloadedIds: {'o1'},
      );
      await open(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Đang kiểm tra thanh toán…'), findsOneWidget);
      expect(find.text('Về menu'), findsOneWidget);
      expect(find.text(notFoundHere), findsNothing);
      expect(downloadButton(), findsNothing);
    });

    testWidgets('the order arriving replaces the spinner', (tester) async {
      await cachePng(tester);
      MyOrders.instance.seedForTest(
        const [],
        keys: {'o1': testOrderKey},
        unloadedIds: {'o1'},
      );
      await open(tester);
      MyOrders.instance.seedForTest([order()], keys: {'o1': testOrderKey});
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Đang kiểm tra thanh toán…'), findsNothing);
    });

    testWidgets('a 404 text clears when the order changes', (tester) async {
      onPost = (_) async => http.Response('x', 404);
      await cachePng(tester);
      await open(tester);
      await tester.tap(find.text('Chuyển sang tiền mặt'));
      await tester.pumpAndSettle();
      expect(find.text(notFoundHere), findsOneWidget);
      MyOrders.instance.seedForTest(
        [order(status: OrderStatus.paid)],
        keys: {'o1': testOrderKey},
      );
      await tester.pump();
      expect(find.text(notFoundHere), findsNothing);
      expect(find.text(received), findsOneWidget);
    });
  });

  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    testWidgets('fits at 360 px (text x$scale); no timers left', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester, width: 360, height: 800, scale: scale);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The unavailable state too.
      onInfo = () async => http.Response('x', 500);
      // A fresh page (the same widget in the same place would keep its state).
      await tester.pumpWidget(const SizedBox());
      await open(tester, width: 360, height: 800, scale: scale);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(qrFailed), findsOneWidget);
      // The checking view and the not-found view.
      await tester.pumpWidget(const SizedBox());
      MyOrders.instance.seedForTest(
        const [],
        keys: {'o1': testOrderKey},
        unloadedIds: {'o1'},
      );
      await open(tester, width: 360, height: 800, scale: scale);
      expect(find.text('Đang kiểm tra thanh toán…'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      MyOrders.instance.clearForTest();
      await open(tester, width: 360, height: 800, scale: scale);
      await tester.pumpAndSettle();
      expect(find.text(notFoundHere), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
