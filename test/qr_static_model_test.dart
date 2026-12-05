import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/api/order_api_client.dart';
import 'package:food_orders/shared/api/order_repository.dart';
import 'package:food_orders/shared/l10n.dart';
import 'package:food_orders/shared/localized_labels.dart';
import 'package:food_orders/shared/models/order.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// qr-static-shared-model-client: PaymentMethod.bank_transfer_static,
// OrderStatus.paid and OrderApiClient.imageUrlForName.

Map<String, Object?> orderJson({
  String id = 'abc',
  Object? status = 'awaiting_payment',
  Object? method = 'bank_transfer_static',
  Object? due,
}) => {
  'id': id,
  'customerName': 'An',
  'items': [
    {'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': status,
  'placedAt': '2026-11-19T12:00:00.000',
  'paymentMethod': method,
  'paymentDueAt': due,
};

/// A fake staff session header; these tests only parse.
const staff = {'X-Staff-Session': 'test-session'};

void main() {
  group('bank_transfer_static', () {
    test('parses and serialises', () {
      final o = Order.fromJson(orderJson());
      expect(o.paymentMethod, PaymentMethod.bank_transfer_static);
      expect(o.toJson()['paymentMethod'], 'bank_transfer_static');
      expect(
        Order.fromJson(o.toJson()).paymentMethod,
        PaymentMethod.bank_transfer_static,
      );
    });

    test('an unknown method still throws', () {
      expect(
        () => Order.fromJson(orderJson(method: 'bank_transfer_qr')),
        throwsFormatException,
      );
      expect(
        () => Order.fromJson(orderJson(method: null)),
        throwsFormatException,
      );
    });

    test('never expires: no deadline, not expiredUnpaid, no renew window, '
        'also when cancelled', () {
      final waiting = Order.fromJson(orderJson());
      expect(waiting.paymentDueAt, isNull);
      expect(waiting.expiredUnpaid, isFalse);
      expect(waiting.renewableUntil, isNull);

      final cancelled = Order.fromJson(orderJson(status: 'cancelled'));
      expect(cancelled.expiredUnpaid, isFalse);
      expect(cancelled.renewableUntil, isNull);

      // Even if a server ever sent a deadline, a static order isn't the old
      // 5-minute flow.
      final odd = Order.fromJson(
        orderJson(status: 'cancelled', due: '2026-11-19T12:05:00.000Z'),
      );
      expect(odd.expiredUnpaid, isFalse);
      expect(odd.renewableUntil, isNull);
    });
  });

  group('paid', () {
    test('JSON round trip', () {
      final o = Order.fromJson(orderJson(status: 'paid'));
      expect(o.status, OrderStatus.paid);
      expect(o.toJson()['status'], 'paid');
      expect(Order.fromJson(o.toJson()).status, OrderStatus.paid);
    });

    test('an unknown status is still skipped by the list parser', () async {
      final api = OrderApiClient(
        client: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode([
                orderJson(id: '1', status: 'paid'),
                orderJson(id: '2', status: 'refunded'),
                orderJson(id: '3', status: 'preparing', method: 'cash'),
              ]),
            ),
            200,
          ),
        ),
      );
      final orders = await api.fetchOrders(staffHeaders: staff);
      expect(orders.map((o) => o.id), ['1', '3']);
      expect(orders.first.status, OrderStatus.paid);
    });

    test('the stream delivers paid / static orders, and skips one it can\'t '
        'parse without stopping', () async {
      final api = OrderApiClient(
        client: MockClient.streaming((request, body) async {
          final events = [
            ': connected\n\n',
            'data: ${jsonEncode(orderJson(id: 'x', method: 'crypto'))}\n\n',
            'data: ${jsonEncode(orderJson(id: 'y', status: 'paid'))}\n\n',
          ];
          return http.StreamedResponse(
            Stream.fromIterable([for (final e in events) utf8.encode(e)]),
            200,
          );
        }),
      );
      final first = await api
          .streamUpdates(staffHeaders: staff)
          .first
          .timeout(const Duration(seconds: 5));
      expect(first.id, 'y');
      expect(first.status, OrderStatus.paid);
      expect(first.paymentMethod, PaymentMethod.bank_transfer_static);
    });
  });

  group('labels', () {
    for (final (code, paid, methods) in [
      ('vi', 'Đã thanh toán', ['Tiền mặt', 'Chuyển khoản', 'Chuyển khoản']),
      ('en', 'Paid', null),
    ]) {
      test('every method and paid have a label in $code', () {
        final l10n = lookupAppLocalizations(Locale(code));
        expect(OrderStatus.paid.localized(l10n), paid);
        final texts = [for (final m in PaymentMethod.values) m.localized(l10n)];
        for (final t in texts) {
          expect(t.trim(), isNotEmpty);
        }
        if (methods != null) expect(texts, methods);
      });
    }

    test('every status and method has a label in all 10 languages', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        for (final s in OrderStatus.values) {
          expect(s.localized(l10n).trim(), isNotEmpty, reason: '$locale $s');
        }
        for (final m in PaymentMethod.values) {
          expect(m.localized(l10n).trim(), isNotEmpty, reason: '$locale $m');
        }
      }
      // The old Vietnamese-only labels cover the new values too.
      expect(OrderStatus.paid.label, 'Đã thanh toán');
      expect(PaymentMethod.bank_transfer_static.label, 'Chuyển khoản');
    });
  });

  group('imageUrlForName', () {
    test('a picture name becomes /api/images/<name>', () {
      expect(
        OrderApiClient.imageUrlForName('qr-shop.png'),
        '/api/images/qr-shop.png',
      );
    });

    test('null or a name breaking the rule gives null', () {
      for (final bad in <String?>[
        null,
        '',
        '../orders.db',
        'a/b.png',
        'QR.png',
        'qr shop.png',
        'qr.gif',
        'qr.png?x=1',
        '%2e%2e.png',
      ]) {
        expect(OrderApiClient.imageUrlForName(bad), isNull, reason: '$bad');
      }
    });
  });

  test('repository: a live update taking a static order from awaiting_payment '
      'to paid is merged and notifies once', () async {
    final events = StreamController<List<int>>();
    addTearDown(events.close);
    final repo = OrderRepository.instance;
    repo.setApiForTest(
      OrderApiClient(
        client: MockClient.streaming((request, body) async {
          if (request.url.path == '/api/orders/stream') {
            return http.StreamedResponse(events.stream, 200);
          }
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode([orderJson()]))),
            200,
          );
        }),
      ),
    );
    await repo.start(staffHeaders: staff, onUnauthorized: () {});
    addTearDown(repo.stop);
    expect(repo.orders.single.status, OrderStatus.awaiting_payment);

    var notified = 0;
    repo.addListener(() => notified++);
    final changed = Completer<void>();
    repo.addListener(() {
      if (!changed.isCompleted) changed.complete();
    });
    events.add(
      utf8.encode('data: ${jsonEncode(orderJson(status: 'paid'))}\n\n'),
    );
    await changed.future.timeout(const Duration(seconds: 5));
    // Let anything else queued for this event run, so a second notification
    // would be counted before the check below.
    await pumpEventQueue();

    expect(notified, 1);
    expect(repo.orders.single.status, OrderStatus.paid);
    expect(
      repo.orders.single.paymentMethod,
      PaymentMethod.bank_transfer_static,
    );
  });
}
