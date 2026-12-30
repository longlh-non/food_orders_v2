import 'package:sqlite3/sqlite3.dart';

/// Who or what caused an order's status to change, for [OrderStatusLog.record].
/// Never holds a token, a password, or anything that identifies a customer
/// (AL6): only a session's public id and its device label, when there is one.
class Actor {
  const Actor._(this.kind, this.sessionId, this.label);

  /// `staff-session`, `staff-password`, `customer` or `system`.
  final String kind;

  /// The session's public id; only set for [kind] `staff-session`.
  final String? sessionId;

  /// The device label typed at that session's login; only possibly set for
  /// [kind] `staff-session` (and even then it may be null: no label given).
  final String? label;

  /// A customer action (an unauthenticated route): no identity exists.
  static const customer = Actor._('customer', null, null);

  /// The server itself (the expiry sweep or the lazy check).
  static const system = Actor._('system', null, null);

  /// A staff action proven with the password headers, not a session.
  static const staffPassword = Actor._('staff-password', null, null);

  /// A staff action proven with a session token. [sessionId] is the
  /// session's short public id (never the token); [label] is the device
  /// label typed at that session's login, if any.
  factory Actor.staffSession(String sessionId, String? label) =>
      Actor._('staff-session', sessionId, label);

  /// Never shows anything sensitive (there is nothing sensitive to show).
  @override
  String toString() => 'Actor($kind${sessionId != null ? ' $sessionId' : ''})';
}

/// The most rows [OrderStatusLog] keeps (AL5): a ring buffer, oldest out
/// first. Never blocks placing an order (unlike the 10,000-order cap, which
/// refuses new orders): past this many, the oldest rows are deleted, the
/// write itself is never refused.
const maxOrderStatusLogRows = 50000;

/// A record of every real order status change and every payment method switch
/// (which may keep the status): who or what did it, from
/// which status to which, through which route ("door"), and when (schema
/// step 12, table `order_status_log`). See CLAUDE.md "Storage" and "Known
/// limitations".
///
/// **Privacy (AL6):** never records a customer name, an item, an amount, a
/// token, a password or an IP address — only the order id, the two
/// statuses, the door, the actor kind, the session id and its device label.
/// **What's recorded (AL3):** every change that actually happens: order
/// creation, a PATCH that changes the status, the payment routes'
/// transitions, and the expiry cancel (sweep or lazy check). A failed
/// attempt (401, 403, 409, a no-op) is never recorded — [record] is only
/// ever called from `orders_api.dart` after a write has already matched a
/// row.
/// **Atomicity (AL4):** [record] does not manage its own transaction;
/// `orders_api.dart` calls it inside the same `BEGIN`/`COMMIT` as the
/// order's own `UPDATE`/`INSERT`, so a failed log write rolls back the order
/// change too — a change is never recorded without having happened, nor
/// does it happen without being recorded.
class OrderStatusLog {
  /// [now] is the clock for the `at` column; tests inject one. [cap]
  /// defaults to [maxOrderStatusLogRows]; tests lower it to exercise the
  /// ring buffer without inserting 50,000 rows.
  OrderStatusLog(this._db, {DateTime Function()? now, int? cap})
    : _now = now ?? DateTime.now,
      _cap = cap ?? maxOrderStatusLogRows;

  final Database _db;
  final DateTime Function() _now;
  final int _cap;

  /// Deletes the oldest rows past [_cap], then inserts one row for [orderId]
  /// moving from [fromStatus] (null only when [via] is `create`) to
  /// [toStatus], through [via], caused by [actor]. The caller runs this
  /// inside the same transaction as the write that made the change (AL4);
  /// never call it for a no-op or a refused request.
  void record({
    required String orderId,
    required String? fromStatus,
    required String toStatus,
    required String via,
    required Actor actor,
  }) {
    final count =
        _db.select('SELECT COUNT(*) AS n FROM order_status_log').first['n']
            as int;
    final excess = count - (_cap - 1);
    if (excess > 0) {
      _db.execute(
        'DELETE FROM order_status_log WHERE id IN '
        '(SELECT id FROM order_status_log ORDER BY id LIMIT ?)',
        [excess],
      );
    }
    _db.execute(
      'INSERT INTO order_status_log '
      '(at, order_id, from_status, to_status, via, actor_kind, session_id, '
      'device_label) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _now().toUtc().toIso8601String(),
        orderId,
        fromStatus,
        toStatus,
        via,
        actor.kind,
        actor.sessionId,
        actor.label,
      ],
    );
  }
}
