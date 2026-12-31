import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/menu_item.dart';
import '../models/order.dart';
import '../models/topping.dart';

/// Thin HTTP wrapper around the backend's /orders, /menu and /toppings routes.
///
/// All requests use the relative `/api` prefix. In dev this is same-origin
/// through Caddy (customer.local/api → localhost:3000, prefix stripped), so
/// no CORS. In prod the same relative URL works as long as the frontend and
/// backend are served under one domain (or you proxy /api at the edge).
///
/// Pass a [client] in tests (e.g. `MockClient` from `package:http/testing`);
/// the app uses the default.
class OrderApiClient {
  /// [retryDelay] is how long a live stream waits before it reconnects after
  /// a drop (2 seconds in the app; tests pass a shorter one).
  OrderApiClient({
    http.Client? client,
    this.retryDelay = const Duration(seconds: 2),
  }) : _client = client ?? http.Client();

  static const _baseUrl = '/api';

  final http.Client _client;

  /// The wait before a dropped live stream reconnects.
  final Duration retryDelay;

  /// Staff: the newest orders (`GET /orders`, staff session only). Each
  /// order is parsed on its own: one malformed order is skipped (and logged
  /// in debug builds) instead of emptying the whole list for everyone.
  /// [staffHeaders] (the `X-Staff-Session` header) are sent as request
  /// headers only, never stored, logged or put in an error.
  ///
  /// Throws [OrderRequestException] on a non-200 answer (401 / 403 is the
  /// staff session) or no answer; a 200 whose body isn't a JSON list throws
  /// a [FormatException] or [TypeError], like before.
  Future<List<Order>> fetchOrders({
    required Map<String, String> staffHeaders,
  }) => _orderListCall(
    'GET /orders',
    Uri.parse('$_baseUrl/orders'),
    staffHeaders,
  );

  /// Customer: the orders whose customer key is in [keys]
  /// (`GET /my-orders`, header `X-Order-Keys` with the keys joined by `,`;
  /// never in the URL). Newest first; unknown keys are skipped by the
  /// server. Errors like [fetchOrders]: 400 a bad key list. The keys are
  /// never put in an error.
  ///
  /// The reply also says which order ids the server's list held
  /// **before** parsing, so a caller can tell an order the server left out
  /// from one this client could not parse (an unknown status, say).
  Future<MyOrdersReply> fetchMyOrdersWithIds(List<String> keys) async {
    final list = await _rawListCall(
      'GET /my-orders',
      Uri.parse('$_baseUrl/my-orders'),
      _orderKeysHeaders(keys),
    );
    final ids = <String>{};
    var complete = true;
    final orders = <Order>[];
    for (final json in list) {
      final id = json is Map ? json['id'] : null;
      if (id is String) {
        ids.add(id);
      } else {
        complete = false;
      }
      final order = _parseOrder(json);
      if (order == null) {
        complete = false;
      } else {
        orders.add(order);
      }
    }
    return MyOrdersReply(orders, ids, complete: complete);
  }

  /// The one `X-Order-Keys` header for [keys].
  static Map<String, String> _orderKeysHeaders(List<String> keys) => {
    'X-Order-Keys': keys.join(','),
  };

  /// One GET that answers a JSON list of orders.
  Future<List<Order>> _orderListCall(
    String what,
    Uri url,
    Map<String, String> headers,
  ) async {
    final list = await _rawListCall(what, url, headers);
    return [for (final json in list) ?_parseOrder(json)];
  }

  Future<List<Object?>> _rawListCall(
    String what,
    Uri url,
    Map<String, String> headers,
  ) async {
    final http.Response response;
    try {
      response = await _client.get(url, headers: headers);
    } on http.ClientException {
      throw OrderRequestException('$what: no answer from the server');
    }
    if (response.statusCode != 200) {
      throw OrderRequestException(
        '$what failed with HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    return (jsonDecode(response.body) as List).cast<Object?>();
  }

  /// Parses one order from the server, or returns null if it's malformed.
  /// Catch-all on purpose: orders echo whatever a client posted, so any
  /// wrong type (TypeError from a cast, FormatException from a check) must
  /// cost only that order.
  static Order? _parseOrder(Object? json) {
    try {
      return Order.fromJson(json as Map<String, dynamic>);
    } on Object catch (e) {
      if (kDebugMode) debugPrint('Skipped a malformed order: $e');
      return null;
    }
  }

  /// Sends a new order (`POST /orders`) and returns the server's copy with
  /// its customer key (`customerKey`, in this one reply only).
  ///
  /// Throws [OrderRequestException] when the order was not accepted: any
  /// non-2xx answer (400 invalid, 409 duplicate id, 500 ...), no answer at
  /// all, or a 2xx whose body isn't a valid order or has no well-formed
  /// `customerKey` (43 base64url characters). The key is never put in the
  /// exception.
  Future<PlacedOrder> placeOrder(Order order) async {
    String? key;
    final placed = await _orderCall(
      'POST /orders',
      () => _client.post(
        Uri.parse('$_baseUrl/orders'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(order.toJson()),
      ),
      check: (json) {
        final value = json['customerKey'];
        if (value is! String || !_wellFormedKey.hasMatch(value)) {
          throw const FormatException('missing or malformed customer key');
        }
        key = value;
      },
    );
    return PlacedOrder(placed, key!);
  }

  /// The shape of a customer key: 32 bytes as base64url, no padding.
  static final _wellFormedKey = RegExp(r'^[A-Za-z0-9_-]{43}$');

  /// Changes an order's status (`PATCH /orders/{id}`) and returns the
  /// updated order. Staff only: [staffHeaders] are sent as request headers
  /// and never stored, logged or put in an error. Throws
  /// [OrderRequestException] like [placeOrder]: 401, 403 and 429 are the staff
  /// gate, 404 an unknown id, 409 a status change the server refuses, 400 an
  /// invalid request; tell them apart by `statusCode`.
  Future<Order> updateStatus(
    String id,
    OrderStatus status, {
    required Map<String, String> staffHeaders,
  }) => _orderCall(
    'PATCH /orders/{id}',
    () => _client.patch(
      // Ids come from whoever placed the order, so encode it: a `/`, `?` or
      // `%` in an id must not change the path or query.
      Uri(path: '$_baseUrl/orders/${Uri.encodeComponent(id)}'),
      headers: {...staffHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({'status': status.name}),
    ),
  );

  /// Customer: switches an unpaid (or just expired) transfer order to cash
  /// (`POST /orders/{id}/switch-to-cash`), proving it with the order's
  /// customer [key] (header `X-Order-Key`, never in the URL or an error).
  /// Errors like [updateStatus]; 404 an unknown id or a wrong key, 409 too
  /// late or the wrong state.
  Future<Order> switchToCash(String id, {required String key}) => _paymentCall(
    'POST /orders/{id}/switch-to-cash',
    id,
    'switch-to-cash',
    headers: {'X-Order-Key': key},
  );

  /// Customer: asks for a fresh payment window on an expired transfer order
  /// (`POST /orders/{id}/renew-payment`), with the customer [key] like
  /// [switchToCash]. 404 an unknown id or a wrong key, 409 too late or the
  /// wrong state; 503 means bank transfer isn't set up.
  Future<Order> renewPayment(String id, {required String key}) => _paymentCall(
    'POST /orders/{id}/renew-payment',
    id,
    'renew-payment',
    headers: {'X-Order-Key': key},
  );

  /// Staff: switches an unpaid or expired order to cash
  /// (`POST /orders/{id}/staff-switch-to-cash`). [staffHeaders] are sent as
  /// request headers only; they are never stored, logged or put in an error.
  Future<Order> staffSwitchToCash(
    String id, {
    required Map<String, String> staffHeaders,
  }) => _paymentCall(
    'POST /orders/{id}/staff-switch-to-cash',
    id,
    'staff-switch-to-cash',
    headers: staffHeaders,
  );

  /// Staff: turns an unpaid cash order into a no-amount transfer order
  /// (`POST /orders/{id}/staff-switch-to-static-transfer`). Headers as for
  /// [staffSwitchToCash]. 409 any other state; 503 always means the static QR
  /// isn't set up on the server.
  Future<Order> staffSwitchToStaticTransfer(
    String id, {
    required Map<String, String> staffHeaders,
  }) => _paymentCall(
    'POST /orders/{id}/staff-switch-to-static-transfer',
    id,
    'staff-switch-to-static-transfer',
    headers: staffHeaders,
  );

  /// Staff: confirms the bank transfer arrived
  /// (`POST /orders/{id}/confirm-payment`). Headers as for
  /// [staffSwitchToCash]. 409 includes an expired (cancelled) order.
  Future<Order> confirmPayment(
    String id, {
    required Map<String, String> staffHeaders,
  }) => _paymentCall(
    'POST /orders/{id}/confirm-payment',
    id,
    'confirm-payment',
    headers: staffHeaders,
  );

  /// One `POST /orders/{id}/<action>` call with no body. Ids are encoded like
  /// in [updateStatus]. [headers] (staff headers or the customer key) are
  /// sent as request headers only.
  Future<Order> _paymentCall(
    String what,
    String id,
    String action, {
    required Map<String, String> headers,
  }) => _orderCall(
    what,
    () => _client.post(
      Uri(path: '$_baseUrl/orders/${Uri.encodeComponent(id)}/$action'),
      headers: headers,
    ),
  );

  /// Runs one order request and parses the order it returns, turning every
  /// kind of failure into one [OrderRequestException], so UI code catches a
  /// single type. The response body is never copied into the message: the
  /// server's text isn't meant for customers. [check] may look at the
  /// decoded reply first and throw a [FormatException] to refuse it.
  static Future<Order> _orderCall(
    String what,
    Future<http.Response> Function() send, {
    void Function(Map<String, dynamic> json)? check,
  }) async {
    final http.Response response;
    try {
      response = await send();
    } on http.ClientException {
      throw OrderRequestException('$what: no answer from the server');
    }
    final status = response.statusCode;
    if (status < 200 || status > 299) {
      throw OrderRequestException(
        '$what failed with HTTP $status',
        statusCode: status,
      );
    }
    // Bad JSON is a FormatException, a wrong type a TypeError, and a status
    // this app doesn't know (`OrderStatus.values.byName`) an ArgumentError.
    OrderRequestException invalid() => OrderRequestException(
      '$what returned an invalid order',
      statusCode: status,
    );
    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      check?.call(json);
      return Order.fromJson(json);
    } on FormatException {
      throw invalid();
    } on TypeError {
      throw invalid();
    } on ArgumentError {
      throw invalid();
    }
  }

  /// Where [item]'s picture is served (`/api/images/<name>`), or null when
  /// it has none. Relative, so it stays same-origin through Caddy and in
  /// deploy. The name is checked again here, so an item built in code with
  /// a bad name gets no URL rather than a strange one.
  static String? imageUrlFor(MenuItem item) => imageUrlForName(item.image);

  /// The address of the picture file [name] in the images folder (a menu
  /// picture, or the static payment QR named by `staticQrImage` in
  /// `GET /payment-info`), or null when [name] is null or breaks the
  /// picture-name rule ([menuImageName]), so no unchecked text ever reaches a
  /// URL.
  static String? imageUrlForName(String? name) {
    if (name == null || !menuImageName.hasMatch(name)) return null;
    return '$_baseUrl/images/$name';
  }

  /// The menu, in the order the backend lists it.
  ///
  /// Anything but 200 throws an [http.ClientException]. A body that isn't a JSON list
  /// of valid items with unique ids throws a [FormatException] (see
  /// [MenuItem.fromJson]).
  Future<List<MenuItem>> fetchMenu() async {
    final response = await _client.get(Uri.parse('$_baseUrl/menu'));
    if (response.statusCode != 200) {
      throw http.ClientException(
        'GET /menu failed with HTTP ${response.statusCode}',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('GET /menu must return a JSON list');
    }
    final items = decoded.map(MenuItem.fromJson).toList();
    // Items are equal by id, so duplicates would silently merge in the cart.
    if (items.map((i) => i.id).toSet().length != items.length) {
      throw const FormatException('GET /menu returned duplicate item ids');
    }
    return items;
  }

  /// The toppings foods can take. Same checks as [fetchMenu]: anything but
  /// 200 throws an [http.ClientException]; a body that isn't a JSON list of
  /// valid toppings with unique ids throws a [FormatException].
  Future<List<Topping>> fetchToppings() async {
    final response = await _client.get(Uri.parse('$_baseUrl/toppings'));
    if (response.statusCode != 200) {
      throw http.ClientException(
        'GET /toppings failed with HTTP ${response.statusCode}',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('GET /toppings must return a JSON list');
    }
    final toppings = decoded.map(Topping.fromJson).toList();
    if (toppings.map((t) => t.id).toSet().length != toppings.length) {
      throw const FormatException('GET /toppings returned duplicate ids');
    }
    return toppings;
  }

  /// Staff: every order event, live (`GET /orders/stream`, staff session
  /// only), with [staffHeaders] sent on every connect (never stored, logged
  /// or put in an error).
  ///
  /// A **401 or 403** ends the stream with a [StreamRefusedException]
  /// carrying that status (no reconnect, so a dead session doesn't hammer the
  /// server). Any other failure reconnects after [retryDelay]. Cancelling
  /// the subscription aborts the open request at once.
  Stream<Order> streamUpdates({required Map<String, String> staffHeaders}) =>
      _sse(Uri.parse('$_baseUrl/orders/stream'), staffHeaders, const {
        401,
        403,
      });

  /// Customer: the live events of the orders whose key is in [keys]
  /// (`GET /my-orders/stream`, header `X-Order-Keys` like [fetchMyOrdersWithIds]).
  ///
  /// A refusal ends the stream with a [StreamRefusedException] carrying the
  /// status, with no reconnect (CLAUDE.md, "When the stream is refused"):
  /// **503** too many open streams, **404** none of the keys matches an
  /// order, **400** a bad key list. The caller then polls
  /// [fetchMyOrdersWithIds]. Any other failure (a dropped connection, another 5xx)
  /// reconnects after [retryDelay]. Cancelling aborts the open request.
  Stream<Order> streamMyOrders(List<String> keys) => _sse(
    Uri.parse('$_baseUrl/my-orders/stream'),
    _orderKeysHeaders(keys),
    const {400, 404, 503},
  );

  /// The Server-Sent Events reader behind both streams.
  ///
  /// SSE wire format is lines of `data: <json>\n\n` separated by blank
  /// lines. We buffer bytes, split on `\n\n`, pick out the `data:` lines,
  /// and emit parsed Orders. Comments (`:` lines) and ping events are
  /// ignored.
  ///
  /// A status in [finalStatuses] adds one [StreamRefusedException] and
  /// closes the stream. Any other failure (no answer, another status, the
  /// connection dropping) waits [retryDelay] and reconnects. A real app
  /// should use exponential backoff and a max retry budget.
  ///
  /// Every request is an [http.AbortableRequest] tied to the subscription:
  /// cancelling the subscription aborts the request in flight (the browser closes the
  /// `fetch`, so the server frees the stream slot at once) and ends the loop.
  Stream<Order> _sse(
    Uri url,
    Map<String, String> headers,
    Set<int> finalStatuses,
  ) {
    var cancelled = false;
    // One fresh trigger per request or wait, so nothing piles up on a
    // long-lived stream that reconnects many times. Cancelling completes the
    // current one.
    var trigger = Completer<void>();
    late final StreamController<Order> controller;

    void dropBody(http.StreamedResponse response) =>
        unawaited(response.stream.listen(null).cancel());

    Future<void> run() async {
      while (!cancelled) {
        trigger = Completer<void>();
        try {
          final request = http.AbortableRequest(
            'GET',
            url,
            abortTrigger: trigger.future,
          )..headers.addAll(headers);
          final response = await _client.send(request);
          final status = response.statusCode;
          if (finalStatuses.contains(status)) {
            dropBody(response);
            if (cancelled) return;
            controller.addError(StreamRefusedException(status));
            await controller.close();
            return;
          }
          if (status != 200) {
            dropBody(response);
            throw http.ClientException('SSE status $status');
          }
          var buffer = '';
          await for (final chunk in response.stream.transform(utf8.decoder)) {
            if (cancelled) break;
            buffer += chunk;
            while (buffer.contains('\n\n')) {
              final eventEnd = buffer.indexOf('\n\n');
              final rawEvent = buffer.substring(0, eventEnd);
              buffer = buffer.substring(eventEnd + 2);
              for (final line in rawEvent.split('\n')) {
                if (!line.startsWith('data: ')) continue;
                final payload = line.substring(6);
                // One bad event is skipped; the stream carries on, so orders
                // that arrive after it in the same chunk aren't lost.
                Object? decoded;
                try {
                  decoded = jsonDecode(payload);
                } on FormatException {
                  if (kDebugMode) debugPrint('Skipped an unreadable event');
                  continue;
                }
                final order = _parseOrder(decoded);
                if (order != null && !cancelled) controller.add(order);
              }
            }
          }
        } catch (_) {
          // Dropped, aborted, or refused for a passing reason.
        }
        if (cancelled) return;
        // Wait before reconnecting; a cancel ends the wait (and its timer).
        trigger = Completer<void>();
        final wait = trigger;
        final timer = Timer(retryDelay, () {
          if (!wait.isCompleted) wait.complete();
        });
        await wait.future;
        timer.cancel();
      }
    }

    controller = StreamController<Order>(
      onListen: () => unawaited(run()),
      onCancel: () {
        cancelled = true;
        if (!trigger.isCompleted) trigger.complete();
      },
    );
    return controller.stream;
  }
}

/// The reply to `POST /orders`: the stored [order] and its customer [key].
///
/// [key] is a secret: [toString] never shows it.
class PlacedOrder {
  const PlacedOrder(this.order, this.key);

  /// The server's copy of the order (menu names and prices).
  final Order order;

  /// The order's customer key (43 base64url characters), returned once.
  final String key;

  /// Never shows the key.
  @override
  String toString() => 'PlacedOrder(${order.id})';
}

/// A live stream the server refused for a reason that a reconnect won't fix
/// ([statusCode]: 401 / 403 on the staff stream; 400, 404 or 503 on the
/// customer stream). The stream ends after it.
class StreamRefusedException implements Exception {
  const StreamRefusedException(this.statusCode);

  /// The HTTP status of the refusal.
  final int statusCode;

  @override
  String toString() => 'StreamRefusedException: HTTP $statusCode';
}

/// An order call (`placeOrder`, `updateStatus`, a payment call, a list
/// fetch) that didn't succeed.
///
/// [message] is for developers (logs, test failures). Never show it to
/// customers or staff: UI code shows its own short fixed text instead.
class OrderRequestException implements Exception {
  const OrderRequestException(this.message, {this.statusCode});

  final String message;

  /// The HTTP status the server answered with, or null when there was no
  /// answer at all (backend down, network error).
  final int? statusCode;

  @override
  String toString() => 'OrderRequestException: $message';
}

/// A `GET /my-orders` answer: the parsed [orders], the ids the raw list held
/// ([rawIds]) and whether every entry was read ([complete] is false when an
/// entry could not be parsed or had no readable id).
class MyOrdersReply {
  const MyOrdersReply(this.orders, this.rawIds, {required this.complete});

  final List<Order> orders;
  final Set<String> rawIds;
  final bool complete;
}
