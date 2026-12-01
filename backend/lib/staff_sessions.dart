import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'staff_gate.dart';

/// How long a staff session lives, from the login. No refresh.
const staffSessionLifetime = Duration(hours: 16);

/// Most live sessions at once; the 21st login ends the oldest.
const maxStaffSessions = 20;

/// Longest label a device can give itself, in UTF-16 units.
const maxDeviceLabelLength = 40;

/// Longest token worth hashing (a real one is 43 characters); anything longer
/// can't be a token and is refused without work.
const _maxTokenLength = 256;

/// A live session as the gate sees it: the public [id] (for the audit log)
/// and the optional device [label]. Never holds the token.
class StaffSession {
  const StaffSession({required this.id, this.label});
  final String id;
  final String? label;

  @override
  String toString() => 'StaffSession($id)';
}

/// What `create` returns: the one and only time the [token] exists in
/// memory next to its session. Its `toString` hides the token.
class NewStaffSession {
  const NewStaffSession({
    required this.token,
    required this.id,
    required this.expiresAt,
  });
  final String token;
  final String id;
  final DateTime expiresAt;

  @override
  String toString() => 'NewStaffSession($id)';
}

/// The staff login sessions, kept in the `staff_sessions` table (schema step
/// 11). A token is 32 random bytes from `Random.secure()` as base64url (43
/// characters). Only `HMAC-SHA256(key = id + newline + password, token)` is
/// stored, as hex, so a copy of the database holds no usable token and no
/// password verifier.
///
/// Every session is deleted whenever a [StaffSessions] is created (the backend
/// starts), so staff log in again after each restart, and a changed staff ID
/// or password takes effect at that restart. Nothing derived from the key is
/// written anywhere else in the database, and changing a password and then
/// changing it back can never revive an old token.
///
/// With an unusable staff ID or password ([enabled] is false) nothing can be
/// created or validated. Borrows [db]; the caller closes it.
class StaffSessions {
  /// [id] and [password] are the configured staff ID and password (trimmed
  /// and checked here by the same rules as [StaffGate]). [now] is the clock;
  /// tests inject one.
  StaffSessions(
    this._db, {
    String? id,
    String? password,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure(),
       _key = _keyFor(
         StaffGate.usableId(id?.trim()),
         StaffGate.usablePassword(password?.trim()),
       ) {
    // Everyone is signed out whenever the backend starts.
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM staff_sessions');
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  final Database _db;
  final DateTime Function() _now;
  final Random _random;
  final List<int>? _key;

  static List<int>? _keyFor(String? id, String? password) =>
      (id == null || password == null) ? null : utf8.encode('$id\n$password');

  /// Whether sessions can be made and checked (the staff ID and password are
  /// both usable). Safe to print.
  bool get enabled => _key != null;

  /// How many sessions are stored (never a token).
  int get count =>
      _db.select('SELECT COUNT(*) AS n FROM staff_sessions').first['n'] as int;

  /// The keyed hash of [token], as hex.
  String _hash(String token) =>
      Hmac(sha256, _key!).convert(utf8.encode(token)).toString();

  String _hex(int byteCount) => [
    for (var i = 0; i < byteCount; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// Starts a session: a new token, valid for [staffSessionLifetime]. Throws
  /// [StateError] when [enabled] is false. Removes expired rows first, and
  /// ends the oldest session if 20 are live (unexpired).
  NewStaffSession create({String? label}) {
    if (!enabled) throw StateError('staff sessions are disabled');
    final now = _now().toUtc();
    final expiresAt = now.add(staffSessionLifetime);
    final bytes = [for (var i = 0; i < 32; i++) _random.nextInt(256)];
    final token = base64Url.encode(bytes).replaceAll('=', '');
    final id = _hex(8);

    _db.execute('BEGIN IMMEDIATE');
    try {
      for (final row in _db.select('SELECT * FROM staff_sessions')) {
        if (!_isLive(row, now)) {
          _db.execute('DELETE FROM staff_sessions WHERE id = ?', [row['id']]);
        }
      }
      // Every remaining row is live (unexpired).
      final excess = count - (maxStaffSessions - 1);
      if (excess > 0) {
        _db.execute(
          'DELETE FROM staff_sessions WHERE id IN '
          '(SELECT id FROM staff_sessions '
          'ORDER BY created_at, rowid LIMIT ?)',
          [excess],
        );
      }
      _db.execute(
        'INSERT INTO staff_sessions '
        '(id, token_hash, created_at, expires_at, device_label) '
        'VALUES (?, ?, ?, ?, ?)',
        [
          id,
          _hash(token),
          now.toIso8601String(),
          expiresAt.toIso8601String(),
          label,
        ],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return NewStaffSession(token: token, id: id, expiresAt: expiresAt);
  }

  /// The matching row of [token] (expired or not), found by comparing the
  /// hashes of every stored row with [constantTimeEquals], without stopping at
  /// the first match. Null when none.
  Row? _find(String token) {
    if (!enabled || token.isEmpty || token.length > _maxTokenLength) {
      return null;
    }
    final hash = _hash(token);
    Row? found;
    for (final row in _db.select('SELECT * FROM staff_sessions')) {
      if (constantTimeEquals(hash, row['token_hash'] as String)) found = row;
    }
    return found;
  }

  bool _isLive(Row row, [DateTime? at]) {
    final expires = DateTime.tryParse(row['expires_at'] as String);
    return expires != null && expires.isAfter(at ?? _now());
  }

  /// The live session behind [token], or null (unknown, ended, expired, or
  /// sessions disabled). An expired row found here is deleted. Never extends
  /// a session.
  StaffSession? validate(String? token) {
    if (token == null) return null;
    final row = _find(token);
    if (row == null) return null;
    if (!_isLive(row)) {
      _db.execute('DELETE FROM staff_sessions WHERE id = ?', [row['id']]);
      return null;
    }
    return StaffSession(
      id: row['id'] as String,
      label: row['device_label'] as String?,
    );
  }

  /// Ends the session behind [token]. True when a live one was ended; an
  /// expired row is removed too but gives false.
  bool revoke(String? token) {
    if (token == null) return false;
    final row = _find(token);
    if (row == null) return false;
    final live = _isLive(row);
    _db.execute('DELETE FROM staff_sessions WHERE id = ?', [row['id']]);
    return live;
  }

  @override
  String toString() => 'StaffSessions()';
}
