import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/api/payment_client.dart';
import 'package:food_orders/customer/download/image_save.dart' show SaveOutcome;
import 'package:food_orders/customer/pages/qr_image_viewer_page.dart';
import 'package:food_orders/customer/pages/static_qr_payment_page.dart';
import 'package:food_orders/customer/state/my_orders.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/l10n_app.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

const testOrderKey = 'k0123456789abcdefghijklmnopqrstuvwxyzABCD_-';
const pictureName = 'qr-shop.png';

Order order() => Order(
  id: 'o1',
  customerName: 'An',
  items: [OrderItem(name: 'Xôi thịt', quantity: 1, price: 15000)],
  status: OrderStatus.awaiting_payment,
  placedAt: DateTime(2026, 11, 19, 10),
  paymentMethod: PaymentMethod.bank_transfer_static,
);

http.Response json(Object? body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<String> imageUrls;
  late List<(String, String)> saves;
  late List<(String, String)> prepares;
  late SaveOutcome outcome;
  late Completer<SaveOutcome>? hold;
  late Future<http.Response> Function() onInfo;

  setUp(() {
    imageUrls = [];
    saves = [];
    prepares = [];
    outcome = SaveOutcome.shared;
    hold = null;
    onInfo = () async =>
        json({'transferEnabled': false, 'staticQrImage': pictureName});
    MyOrders.instance
      ..setApiForTest(OrderApiClient(client: MockClient((r) async => json([]))))
      ..clearForTest()
      ..seedForTest([order()], keys: {'o1': testOrderKey});
  });
  tearDown(() {
    MyOrders.instance
      ..clearForTest()
      ..setApiForTest(OrderApiClient());
  });

  Future<void> cachePng(WidgetTester tester) async {
    await tester.runAsync(() async {
      final done = Completer<void>();
      final stream = MemoryImage(png).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener((_, _) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.complete();
      });
      stream.addListener(listener);
      await done.future;
    });
  }

  Future<void> open(
    WidgetTester tester, {
    bool canSave = true,
    bool canShare = false,
    double width = 800,
    double height = 1400,
    double scale = 1.0,
    Locale locale = const Locale('vi'),
    ImageProvider Function(String url)? provider,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final client = PaymentClient(client: MockClient((r) => onInfo()));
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
          canShareFiles: canShare,
          saveImage: (url, name) {
            saves.add((url, name));
            return hold?.future ?? Future.value(outcome);
          },
          prepareImage: (url, name) async => prepares.add((url, name)),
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
    await tester.pump();
  }

  Finder picture() => find.byType(Image);
  Finder viewer() => find.byType(InteractiveViewer);
  Finder saveButton() => find.text('Tải mã QR');
  Finder closeButton() => find.widgetWithText(OutlinedButton, 'Đóng');

  Future<void> openViewer(WidgetTester tester) async {
    await tester.tap(picture());
    await tester.pumpAndSettle();
  }

  group('opening the viewer', () {
    testWidgets('tapping the loaded picture opens it with the same url', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      expect(viewer(), findsNothing);
      expect(find.text('Chạm vào mã QR để phóng to'), findsOneWidget);
      await openViewer(tester);
      expect(viewer(), findsOneWidget);
      final expected = OrderApiClient.imageUrlForName(pictureName);
      expect(expected, isNotNull);
      expect(imageUrls, isNotEmpty);
      expect(imageUrls.toSet(), {expected});
      expect(
        find.text('Dùng hai ngón tay để phóng to hoặc thu nhỏ'),
        findsOneWidget,
      );
    });

    testWidgets('while the info loads the picture is not tappable', (
      tester,
    ) async {
      final never = Completer<http.Response>();
      onInfo = () => never.future;
      await open(tester);
      expect(picture(), findsNothing);
      expect(find.text('Chạm vào mã QR để phóng to'), findsNothing);
      expect(viewer(), findsNothing);
      // The info request's own time limit is still running.
      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('while the picture itself loads it is not tappable', (
      tester,
    ) async {
      final never = Completer<ImageInfo>();
      await open(tester, provider: (url) => _SlowImage(never));
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      expect(find.text('Chạm vào mã QR để phóng to'), findsNothing);
      await tester.tap(find.byType(Image), warnIfMissed: false);
      await tester.pump();
      expect(viewer(), findsNothing);
    });

    testWidgets('unavailable state: no picture to tap, no viewer', (
      tester,
    ) async {
      onInfo = () async => http.Response('x', 500);
      await open(tester);
      expect(picture(), findsNothing);
      expect(find.text('Chạm vào mã QR để phóng to'), findsNothing);
      expect(viewer(), findsNothing);
    });

    testWidgets('the picture is a button for screen readers', (tester) async {
      await cachePng(tester);
      await open(tester);
      final handle = tester.ensureSemantics();
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Mã QR chuyển khoản của quán'),
        ),
        isNotNull,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.hint == 'Chạm vào mã QR để phóng to',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('closing the viewer', () {
    testWidgets('the close button pops only the viewer', (tester) async {
      await cachePng(tester);
      await open(tester);
      await openViewer(tester);
      await tester.tap(closeButton());
      await tester.pumpAndSettle();
      expect(viewer(), findsNothing);
      expect(picture(), findsOneWidget);
    });

    testWidgets('system back pops only the viewer', (tester) async {
      await cachePng(tester);
      await open(tester);
      await openViewer(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(viewer(), findsNothing);
      expect(picture(), findsOneWidget);
    });

    testWidgets('the app bar close arrow pops only the viewer', (tester) async {
      await cachePng(tester);
      await open(tester);
      await openViewer(tester);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(viewer(), findsNothing);
      expect(picture(), findsOneWidget);
    });

    testWidgets('a picture that fails to load: message and close only', (
      tester,
    ) async {
      await cachePng(tester);
      var fail = false;
      await open(
        tester,
        provider: (url) => fail ? NetworkImage(url) : MemoryImage(png),
      );
      fail = true;
      await tester.tap(picture());
      await tester.pump();
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Không tải được mã QR.'), findsOneWidget);
      expect(saveButton(), findsNothing);
      expect(
        find.text('Dùng hai ngón tay để phóng to hoặc thu nhỏ'),
        findsNothing,
      );
      expect(viewer(), findsNothing);
      await tester.tap(closeButton());
      await tester.pumpAndSettle();
      expect(find.text('Không tải được mã QR.'), findsNothing);
    });
  });

  group('pinch zoom', () {
    testWidgets('an InteractiveViewer, 1x to 4x, no rotation, scales', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester);
      await openViewer(tester);
      final iv = tester.widget<InteractiveViewer>(viewer());
      expect(iv.minScale, 1);
      expect(iv.maxScale, 4);
      final center = tester.getCenter(viewer());
      final a = await tester.startGesture(center - const Offset(20, 0));
      final b = await tester.startGesture(center + const Offset(20, 0));
      await tester.pump();
      await a.moveBy(const Offset(-60, 0));
      await b.moveBy(const Offset(60, 0));
      await tester.pump();
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      final transform = tester.widget<Transform>(
        find.descendant(of: viewer(), matching: find.byType(Transform)).first,
      );
      expect(transform.transform.getMaxScaleOnAxis(), greaterThan(1.5));
    });
  });

  group('saving', () {
    testWidgets('page: one call with (url, name); a double tap is one call', (
      tester,
    ) async {
      await cachePng(tester);
      hold = Completer<SaveOutcome>();
      await open(tester);
      final url = OrderApiClient.imageUrlForName(pictureName)!;
      await tester.tap(saveButton());
      await tester.pump();
      await tester.tap(saveButton(), warnIfMissed: false);
      await tester.pump();
      expect(saves, [(url, pictureName)]);
      // Busy: the button is disabled and shows a small spinner.
      final button = find.ancestor(
        of: saveButton(),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(
        find.descendant(
          of: button,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      hold!.complete(SaveOutcome.shared);
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    });

    testWidgets('viewer: one call with (url, name); a double tap is one call', (
      tester,
    ) async {
      await cachePng(tester);
      hold = Completer<SaveOutcome>();
      await open(tester);
      await openViewer(tester);
      final url = OrderApiClient.imageUrlForName(pictureName)!;
      final inViewer = find.descendant(
        of: find.byType(QrImageViewerPage),
        matching: saveButton(),
      );
      expect(inViewer, findsOneWidget);
      await tester.tap(inViewer);
      await tester.pump();
      await tester.tap(inViewer, warnIfMissed: false);
      await tester.pump();
      expect(saves, [(url, pictureName)]);
      hold!.complete(SaveOutcome.shared);
      await tester.pump();
    });

    for (final (o, text) in [
      (SaveOutcome.shared, null),
      (SaveOutcome.cancelled, null),
      (
        SaveOutcome.downloaded,
        'Đã tải mã QR về mục Tải xuống của trình duyệt. Bạn có thể mở ảnh đó '
            'và lưu vào thư viện ảnh.',
      ),
      (SaveOutcome.failed, 'Không tải xuống được mã QR'),
    ]) {
      for (final inViewer in [false, true]) {
        testWidgets('${o.name} in the ${inViewer ? 'viewer' : 'page'}', (
          tester,
        ) async {
          await cachePng(tester);
          outcome = o;
          await open(tester);
          if (inViewer) await openViewer(tester);
          await tester.tap(saveButton().last);
          await tester.pump();
          await tester.pump();
          expect(
            find.byType(SnackBar),
            text == null ? findsNothing : findsOneWidget,
          );
          if (text != null) expect(find.text(text), findsOneWidget);
          await tester.pumpAndSettle(const Duration(seconds: 10));
        });
      }
    }

    testWidgets('canSaveImage false: no button anywhere, viewer still opens', (
      tester,
    ) async {
      await cachePng(tester);
      await open(tester, canSave: false);
      expect(saveButton(), findsNothing);
      await openViewer(tester);
      expect(viewer(), findsOneWidget);
      expect(saveButton(), findsNothing);
      expect(prepares, isEmpty);
    });

    testWidgets('the share hint follows canShareFiles', (tester) async {
      const hint =
          'Trong bảng chia sẻ của điện thoại, chọn lưu ảnh để đưa mã QR vào '
          'thư viện ảnh.';
      await cachePng(tester);
      await open(tester, canShare: false);
      expect(find.text(hint), findsNothing);
      await openViewer(tester);
      expect(find.text(hint), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, canShare: true);
      expect(find.text(hint), findsOneWidget);
      await openViewer(tester);
      expect(find.text(hint), findsOneWidget);
    });
  });

  group('prepareImage', () {
    testWidgets('called once with (url, name) after the picture shows, and '
        'again after Retry', (tester) async {
      await cachePng(tester);
      await open(tester);
      final url = OrderApiClient.imageUrlForName(pictureName)!;
      expect(prepares, [(url, pictureName)]);
      await tester.pump();
      await tester.pump();
      expect(prepares, hasLength(1));

      // A failed picture, then Retry.
      var fail = true;
      await tester.pumpWidget(const SizedBox());
      prepares.clear();
      await open(
        tester,
        provider: (u) => fail ? NetworkImage(u) : MemoryImage(png),
      );
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pump();
      expect(prepares, isEmpty);
      fail = false;
      await tester.tap(find.widgetWithText(OutlinedButton, 'Thử lại'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(prepares, [(url, pictureName)]);
    });
  });

  group('layout at 360 px', () {
    for (final code in ['vi', 'lo', 'ja']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('page and viewer fit ($code, text x$scale)', (
          tester,
        ) async {
          await cachePng(tester);
          await open(
            tester,
            width: 360,
            height: 800,
            scale: scale,
            locale: Locale(code),
            canShare: true,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byType(Image));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Image));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(viewer(), findsOneWidget);
          final screen = tester.view.physicalSize;
          // Close and save buttons are on screen, not cut off.
          for (final type in [OutlinedButton, FilledButton]) {
            final rect = tester.getRect(find.byType(type).last);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(screen.width));
            expect(rect.bottom, lessThanOrEqualTo(screen.height));
          }
        });
      }
    }
  });
}

/// An image that never finishes loading (no timers, no errors).
class _SlowImage extends ImageProvider<_SlowImage> {
  _SlowImage(this.never);
  final Completer<ImageInfo> never;

  @override
  Future<_SlowImage> obtainKey(ImageConfiguration configuration) =>
      Future.value(this);

  @override
  ImageStreamCompleter loadImage(_SlowImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(never.future);
}
