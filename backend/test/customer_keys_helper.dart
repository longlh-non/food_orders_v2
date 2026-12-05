import 'dart:convert';

import 'package:food_orders_backend/order_keys.dart';
import 'package:shelf/shelf.dart';

/// Test helper for the customer order key (`order-key-backend`): remembers
/// the `customerKey` of every order placed through a test's `send` helper
/// and adds it as `X-Order-Key` to the three customer routes
/// (`switch-to-cash`, `renew-payment`, `payment-qr`), the way the customer
/// app does. A test that wants another key (or none) sets the header
/// itself, which wins.
class CustomerKeys {
  /// Order id -> its customer key, as handed out by `POST /orders`.
  final Map<String, String> keys = {};

  static final _customerRoute = RegExp(
    r'^/orders/([^/?]+)/(switch-to-cash|renew-payment|payment-qr)(\?|$)',
  );

  /// [headers] plus the order's `X-Order-Key` when [path] is a customer
  /// route of an order placed through [capture]. Headers the test passed
  /// win.
  Map<String, String>? headersFor(String path, Map<String, String>? headers) {
    final match = _customerRoute.firstMatch(path);
    if (match == null) return headers;
    if (headers != null && headers.containsKey(orderKeyHeader)) return headers;
    final key = keys[Uri.decodeComponent(match[1]!)];
    if (key == null) return headers;
    return {orderKeyHeader: key, ...?headers};
  }

  /// Notes the key of a `POST /orders` 200 reply and returns an equal
  /// response whose body can still be read once.
  Future<Response> capture(String method, String path, Response r) async {
    if (method != 'POST' || path != '/orders' || r.statusCode != 200) return r;
    final text = await r.readAsString();
    final order = jsonDecode(text) as Map<String, dynamic>;
    keys[order['id'] as String] = order['customerKey'] as String;
    return r.change(body: text);
  }
}

/// [order] without its `customerKey` (only the `POST /orders` reply has
/// one), for comparing with `GET /orders` and stream events.
Map<String, dynamic> withoutKey(Map order) =>
    Map<String, dynamic>.of(order.cast<String, dynamic>())
      ..remove('customerKey');
