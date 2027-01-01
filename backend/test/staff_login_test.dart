import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/menu_api.dart';
import 'package:food_orders_backend/no_sniff.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:food_orders_backend/staff_api.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:food_orders_backend/staff_sessions.dart';
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// Obviously fake test values; never real credentials.
const _id = 'test-staff';
const _password = 'test-password-123';
const _pw = {'x-staff-id': _id, 'x-staff-password': _password};
const _wrongPw = {'x-staff-id': _id, 'x-staff-password': 'wrong-password-123'};

// Obviously fake shop details; never real data. Only needed by the one test
// that checks `report=summary` answers 200 with the password headers.
final _shopEnv = <String, String?>{
  'SHOP_NAME': 'QUAN THU NGHIEM',
  'SHOP_TAX_CODE': '0000000000-999',
  'SHOP_ADDRESS': '99 Duong Gia Dinh',
  'SHOP_LOCATION': '100 Duong Demo',
  'SHOP_REPRESENTATIVE': 'Nguyen Van Mau',
};

/// A clock the test moves by hand.
class _Clock {
  DateTime time = DateTime.utc(2026, 11, 28, 8);
  DateTime call() => time;
  void advance(Duration d) => time = time.add(d);
}

/// The whole backend as `bin/server.dart` builds it (staff login first, then
/// menu, then orders), on one database, with a request log captured in [log].
class _Rig {
  _Rig({
    String? path,
    String? id = _id,
    String? password = _password,
    ShopSettings? shopSettings,
  }) {
    db = openDatabase(path ?? ':memory:');
    sessions = StaffSessions(db, id: id, password: password, now: clock.call);
    gate = StaffGate(
      id: id,
      password: password,
      now: clock.call,
      sessions: sessions,
    );
    orders = OrdersApi(
      db,
      staffGate: gate,
      now: clock.call,
      shopSettings: shopSettings,
    );
    final apis = Cascade()
        .add(StaffApi(gate, sessions).handler)
        .add(MenuApi(db, staffGate: gate).handler)
        .add(orders.handler)
        .handler;
    handler = const Pipeline()
        .addMiddleware(logRequests(logger: (m, isError) => log.add(m)))
        .addMiddleware(noSniff())
        .addHandler(apis);
  }

  final clock = _Clock();
  final log = <String>[];
  late final Database db;
  late final StaffSessions sessions;
  late final StaffGate gate;
  late final OrdersApi orders;
  late final Handler handler;

  Future<Response> send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => Future.sync(
    () => handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        // A real JSON-sending client always sets this; the tests below rely
        // on it to reach the body-shape checks rather than being stopped at
        // the content-type gate `/staff/login` now has (an explicit header
        // can still override it).
        headers: {
          if (body != null) 'content-type': 'application/json',
          ...?headers,
        },
        body: body is String || body == null ? body : jsonEncode(body),
      ),
    ),
  );

  Future<Response> login({
    String id = _id,
    String password = _password,
    Object? label,
    Map<String, String>? headers,
  }) => send(
    'POST',
    '/staff/login',
    body: {'id': id, 'password': password, 'deviceLabel': ?label},
    headers: headers,
  );

  /// Logs in with the right pair and returns the token.
  Future<String> token({String? label}) async {
    final r = await login(label: label);
    expect(r.statusCode, 200);
    return (jsonDecode(await r.readAsString()) as Map)['token'] as String;
  }

  Future<void> dispose() async {
    await orders.close();
    db.close();
  }
}

Map<String, String> _session(String token) => {'x-staff-session': token};

Future<Map> _json(Response r) async =>
    jsonDecode(await r.readAsString()) as Map;

Map<String, dynamic> _cashOrder(String id) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-11-28T12:00:00.000',
};

void main() {
  late _Rig rig;
  setUp(() => rig = _Rig());
  tearDown(() => rig.dispose());

  group('schema step 11', () {
    test('a version 10 database gets staff_sessions and keeps its orders', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);
      db.execute('DROP TABLE staff_sessions');
      db.execute('DROP TABLE order_status_log'); // step 12 runs again
      // Step 13 runs again.
      db.execute('DROP INDEX orders_customer_key_hash');
      db.execute('ALTER TABLE orders DROP COLUMN customer_key_hash');
      // Step 14 runs again.
      db.execute('DROP TABLE menu_name_translations'); // step 15 again
      db.execute('ALTER TABLE orders DROP COLUMN payment_finished_at');
      db.userVersion = 10;
      db.execute(
        "INSERT INTO orders (id, customer_name, status, placed_at, items_json) "
        "VALUES ('keep', 'N', 'preparing', '2026-11-28T10:00:00', '[]')",
      );
      migrate(db);
      expect(db.userVersion, 15);
      expect(db.select('SELECT id FROM orders').single['id'], 'keep');
      expect(
        db
            .select('PRAGMA table_info(staff_sessions)')
            .map((r) => '${r['name']}:${r['type']}:${r['notnull']}:${r['pk']}')
            .toList(),
        [
          'id:TEXT:0:1',
          'token_hash:TEXT:1:0',
          'created_at:TEXT:1:0',
          'expires_at:TEXT:1:0',
          'device_label:TEXT:0:0',
        ],
      );
      db.execute(
        "INSERT INTO staff_sessions VALUES ('a', 'h', 'c', 'e', NULL)",
      );
      expect(
        () => db.execute(
          "INSERT INTO staff_sessions VALUES ('b', 'h', 'c', 'e', NULL)",
        ),
        throwsA(isA<SqliteException>()),
      );
      migrate(db); // a second run changes nothing
      expect(db.userVersion, 15);
    });
  });

  group('POST /staff/login', () {
    test('the right pair: 200, token, exact expiry, no-store', () async {
      final r = await rig.login(label: 'Tablet bếp');
      expect(r.statusCode, 200);
      expect(r.headers['cache-control'], 'no-store');
      final body = await _json(r);
      expect(body.keys, {'token', 'expiresAt', 'lifetimeSeconds'});
      expect(body['token'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(body['lifetimeSeconds'], 57600);
      expect(
        DateTime.parse(body['expiresAt'] as String),
        rig.clock.time.add(const Duration(hours: 16)),
      );
      expect((body['expiresAt'] as String).endsWith('Z'), isTrue);
    });

    test('wrong ID, wrong password, both wrong: the same 401 body', () async {
      final bodies = <String>[];
      for (final (id, password) in [
        ('other', _password),
        (_id, 'wrong-password-123'),
        ('other', 'wrong-password-123'),
      ]) {
        final r = await rig.login(id: id, password: password);
        expect(r.statusCode, 401);
        bodies.add(await r.readAsString());
      }
      expect(bodies.toSet(), hasLength(1));
      expect(bodies.first, isNot(contains('other')));
    });

    test('the 401 text is the one the gate uses', () async {
      final login = await (await rig.login(password: 'wrong-password-123'))
          .readAsString();
      final gate = await (await rig.send(
        'PATCH',
        '/menu/xoi-thit',
        headers: _wrongPw,
      )).readAsString();
      expect(login, gate);
    });

    test('staff routes disabled: 403, no session can be made', () async {
      final off = _Rig(id: null, password: null);
      addTearDown(off.dispose);
      final r = await off.login();
      expect(r.statusCode, 403);
      expect(off.sessions.enabled, isFalse);
      expect(() => off.sessions.create(), throwsStateError);
      expect(off.sessions.validate('anything'), isNull);
      // A weak password also disables it.
      final weak = _Rig(password: 'short');
      addTearDown(weak.dispose);
      expect((await weak.login(password: 'short')).statusCode, 403);
    });

    for (final (name, body) in <(String, Object?)>[
      ('not JSON', 'nope'),
      ('empty body', ''),
      ('a JSON list', '[]'),
      ('a JSON string', '"x"'),
      ('no id', {'password': _password}),
      ('no password', {'id': _id}),
      ('id not a string', {'id': 1, 'password': _password}),
      ('password not a string', {'id': _id, 'password': 12}),
      ('unknown field', {'id': _id, 'password': _password, 'role': 'admin'}),
      (
        'deviceLabel null',
        {'id': _id, 'password': _password, 'deviceLabel': null},
      ),
      (
        'deviceLabel a number',
        {'id': _id, 'password': _password, 'deviceLabel': 5},
      ),
      (
        'deviceLabel 41 units',
        {'id': _id, 'password': _password, 'deviceLabel': 'a' * 41},
      ),
      (
        'deviceLabel with a control character',
        {'id': _id, 'password': _password, 'deviceLabel': 'a\u0007b'},
      ),
      (
        'deviceLabel with a newline',
        {'id': _id, 'password': _password, 'deviceLabel': 'a\nb'},
      ),
    ]) {
      test('400: $name', () async {
        final r = await rig.send('POST', '/staff/login', body: body);
        expect(r.statusCode, 400);
        expect(await r.readAsString(), '{"error":"Invalid login request"}');
      });
    }

    test(
      'deviceLabel null is 400 (only absent or a string is allowed)',
      () async {
        final r = await rig.send(
          'POST',
          '/staff/login',
          body: {'id': _id, 'password': _password, 'deviceLabel': null},
        );
        expect(r.statusCode, 400);
      },
    );

    test(
      'closes the cross-origin "simple request" gap: a valid-looking '
      'JSON body sent with a CORS-safelisted content type (no preflight '
      'needed) is rejected before the credentials are even checked',
      () async {
        final goodBody = jsonEncode({'id': _id, 'password': _password});
        for (final contentType in [
          null, // no header at all
          'text/plain', // CORS-safelisted "simple request" type
          'application/x-www-form-urlencoded', // also safelisted
          'multipart/form-data', // also safelisted
          'application/json-ish', // not a prefix match either
        ]) {
          final r = await rig.handler(
            Request(
              'POST',
              Uri.parse('http://localhost/staff/login'),
              headers: contentType == null
                  ? null
                  : {'content-type': contentType},
              body: goodBody,
            ),
          );
          expect(r.statusCode, 400, reason: '$contentType');
          expect(
            await r.readAsString(),
            '{"error":"Invalid login request"}',
            reason: '$contentType',
          );
        }
        // The real pair still works once the content type is right.
        expect((await rig.login()).statusCode, 200);
      },
    );

    test('a charset parameter on application/json is still accepted', () async {
      final r = await rig.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/staff/login'),
          headers: const {'content-type': 'application/json; charset=utf-8'},
          body: jsonEncode({'id': _id, 'password': _password}),
        ),
      );
      expect(r.statusCode, 200);
    });

    test('a wrong content type is never counted as a wrong password', () async {
      for (var i = 0; i < 20; i++) {
        await rig.handler(
          Request(
            'POST',
            Uri.parse('http://localhost/staff/login'),
            headers: const {'content-type': 'text/plain'},
            body: jsonEncode({'id': _id, 'password': _password}),
          ),
        );
      }
      expect((await rig.login()).statusCode, 200);
    });

    test('an empty deviceLabel is accepted and stored as NULL', () async {
      final r = await rig.login(label: '');
      expect(r.statusCode, 200);
      expect(
        rig.db
            .select('SELECT device_label AS l FROM staff_sessions')
            .single['l'],
        isNull,
      );
    });

    test('a 40-unit label is fine and is stored', () async {
      final r = await rig.login(label: 'a' * 40);
      expect(r.statusCode, 200);
      expect(
        rig.db
            .select('SELECT device_label AS l FROM staff_sessions')
            .single['l'],
        'a' * 40,
      );
    });

    test('a body over 4 KB is 400 (not 413), however it is sent', () async {
      final big = jsonEncode({
        'id': _id,
        'password': _password,
        'deviceLabel': 'x',
        'pad': 'p' * 5000,
      });
      expect(
        (await rig.send('POST', '/staff/login', body: big)).statusCode,
        400,
      );
      // No Content-Length: a stream of chunks.
      final streamed = Request(
        'POST',
        Uri.parse('http://localhost/staff/login'),
        headers: const {'content-type': 'application/json'},
        body: Stream.fromIterable([
          utf8.encode('{"id":"'),
          utf8.encode('a' * 5000),
          utf8.encode('"}'),
        ]),
      );
      expect((await rig.handler(streamed)).statusCode, 400);
    });

    test('bad bodies are never counted as wrong passwords', () async {
      for (var i = 0; i < 20; i++) {
        await rig.send('POST', '/staff/login', body: 'nope');
      }
      expect((await rig.login()).statusCode, 200);
    });

    test('the staff routes disabled answer before the body is read', () async {
      final off = _Rig(id: null, password: null);
      addTearDown(off.dispose);
      var read = false;
      final stream = Stream<List<int>>.fromIterable([utf8.encode('{}')])
          .map((c) {
            read = true;
            return c;
          });
      final r = await off.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/staff/login'),
          body: stream,
        ),
      );
      expect(r.statusCode, 403);
      expect(read, isFalse);
    });

    test('a locked login (429) leaves the body unread', () async {
      for (var i = 0; i < 5; i++) {
        await rig.login(password: 'wrong-password-123');
      }
      var read = false;
      final stream = Stream<List<int>>.fromIterable([utf8.encode('{}')])
          .map((c) {
            read = true;
            return c;
          });
      final r = await rig.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/staff/login'),
          body: stream,
        ),
      );
      expect(r.statusCode, 429);
      expect(read, isFalse);
    });

    test('an old-style login cannot send the pair in headers', () async {
      final r = await rig.send(
        'POST',
        '/staff/login',
        body: {'id': 'x', 'password': 'y'},
        headers: _pw,
      );
      expect(r.statusCode, 401);
    });

    test('two logins give two different tokens that both work', () async {
      final a = await rig.token();
      final b = await rig.token();
      expect(a, isNot(b));
      for (final t in [a, b]) {
        final r = await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _session(t),
        );
        expect(r.statusCode, 200);
      }
    });
  });

  group('the lock', () {
    test(
      '5 wrong logins lock; a correct one is 429; works after 60 s',
      () async {
        for (var i = 0; i < 5; i++) {
          expect(
            (await rig.login(password: 'wrong-password-123')).statusCode,
            401,
          );
        }
        final locked = await rig.login();
        expect(locked.statusCode, 429);
        expect(locked.headers['retry-after'], '60');
        rig.clock.advance(const Duration(seconds: 59));
        expect((await rig.login()).statusCode, 429);
        rig.clock.advance(const Duration(seconds: 1));
        expect((await rig.login()).statusCode, 200);
      },
    );

    test('wrong logins and wrong password headers share one counter', () async {
      for (var i = 0; i < 3; i++) {
        await rig.login(password: 'wrong-password-123');
      }
      for (var i = 0; i < 2; i++) {
        await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _wrongPw,
        );
      }
      expect((await rig.login()).statusCode, 429);
      // The password headers are locked out too.
      final r = await rig.send(
        'PATCH',
        '/menu/xoi-thit',
        body: {'available': true},
        headers: _pw,
      );
      expect(r.statusCode, 429);
    });

    test(
      'a valid session still works on a staff route during a lock',
      () async {
        final t = await rig.token();
        for (var i = 0; i < 5; i++) {
          await rig.login(password: 'wrong-password-123');
        }
        expect((await rig.login()).statusCode, 429);
        final r = await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _session(t),
        );
        expect(r.statusCode, 200);
        // Password headers on the same route are locked.
        expect(
          (await rig.send(
            'PATCH',
            '/menu/xoi-thit',
            body: {'available': true},
            headers: _pw,
          )).statusCode,
          429,
        );
      },
    );

    test('wrong tokens never count: 20 of them, then a login works', () async {
      for (var i = 0; i < 20; i++) {
        final r = await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _session('wrong-token-$i'),
        );
        expect(r.statusCode, 401);
      }
      expect((await rig.login()).statusCode, 200);
      // And password headers are not locked either.
      expect(
        (await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _pw,
        )).statusCode,
        200,
      );
    });

    test('a wrong token is not refused by a lock', () async {
      for (var i = 0; i < 5; i++) {
        await rig.login(password: 'wrong-password-123');
      }
      final r = await rig.send(
        'PATCH',
        '/menu/xoi-thit',
        body: {'available': true},
        headers: _session('nope'),
      );
      expect(r.statusCode, 401); // not 429
    });

    test('wrong password headers on a staff route count and lock', () async {
      for (var i = 0; i < 5; i++) {
        final r = await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _wrongPw,
        );
        expect(r.statusCode, 401);
      }
      final r = await rig.send(
        'PATCH',
        '/menu/xoi-thit',
        body: {'available': true},
        headers: _pw,
      );
      expect(r.statusCode, 429);
    });

    test('a junk X-Staff-Session on login gives no exemption', () async {
      for (var i = 0; i < 5; i++) {
        final r = await rig.login(
          password: 'wrong-password-123',
          headers: _session('x'),
        );
        expect(r.statusCode, 401);
      }
      expect((await rig.login(headers: _session('x'))).statusCode, 429);
      expect((await rig.login()).statusCode, 429);
    });

    test('a junk X-Staff-Session on the export gives no exemption', () async {
      for (var i = 0; i < 5; i++) {
        final r = await rig.send(
          'GET',
          '/orders/export?month=2026-11',
          headers: {..._wrongPw, ..._session('x')},
        );
        expect(r.statusCode, 401);
      }
      final r = await rig.send(
        'GET',
        '/orders/export?month=2026-11',
        headers: {..._pw, ..._session('x')},
      );
      expect(r.statusCode, 429);
    });

    test(
      'even a valid session on the export is ignored and locked out',
      () async {
        final t = await rig.token();
        for (var i = 0; i < 5; i++) {
          await rig.send(
            'GET',
            '/orders/export?month=2026-11',
            headers: _wrongPw,
          );
        }
        final r = await rig.send(
          'GET',
          '/orders/export?month=2026-11',
          headers: {..._pw, ..._session(t)},
        );
        expect(r.statusCode, 429);
      },
    );

    test('logout is never counted nor refused by the lock', () async {
      final t = await rig.token();
      for (var i = 0; i < 5; i++) {
        await rig.login(password: 'wrong-password-123');
      }
      for (var i = 0; i < 10; i++) {
        expect(
          (await rig.send(
            'POST',
            '/staff/logout',
            headers: _session('bad$i'),
          )).statusCode,
          401,
        );
      }
      expect(
        (await rig.send(
          'POST',
          '/staff/logout',
          headers: _session(t),
        )).statusCode,
        204,
      );
      rig.clock.advance(const Duration(seconds: 60));
      expect((await rig.login()).statusCode, 200);
    });
  });

  group('expiry', () {
    Future<int> use(String t) async => (await rig.send(
      'PATCH',
      '/menu/xoi-thit',
      body: {'available': true},
      headers: _session(t),
    )).statusCode;

    test('works at 15 h 59 m, 401 at 16 h 00 m 00 s, row removed', () async {
      final t = await rig.token();
      rig.clock.advance(const Duration(hours: 15, minutes: 59));
      expect(await use(t), 200);
      rig.clock.advance(const Duration(minutes: 1));
      expect(await use(t), 401);
      expect(rig.sessions.count, 0);
      rig.clock.advance(const Duration(days: 3));
      expect(await use(t), 401);
    });

    test('one second before the end still works', () async {
      final t = await rig.token();
      rig.clock.advance(const Duration(hours: 16) - const Duration(seconds: 1));
      expect(await use(t), 200);
    });

    test('a request never extends the session', () async {
      final t = await rig.token();
      final before = rig.db
          .select('SELECT expires_at AS e FROM staff_sessions')
          .single['e'];
      rig.clock.advance(const Duration(hours: 10));
      expect(await use(t), 200);
      expect(
        rig.db.select('SELECT expires_at AS e FROM staff_sessions').single['e'],
        before,
      );
      rig.clock.advance(const Duration(hours: 6));
      expect(await use(t), 401);
    });

    test('an expired token on logout is 401 and the row is removed', () async {
      final t = await rig.token();
      rig.clock.advance(const Duration(hours: 16));
      expect(
        (await rig.send(
          'POST',
          '/staff/logout',
          headers: _session(t),
        )).statusCode,
        401,
      );
      expect(rig.sessions.count, 0);
    });

    test('expired rows are purged at the next login', () async {
      await rig.token();
      await rig.token();
      rig.clock.advance(const Duration(hours: 17));
      await rig.token();
      expect(rig.sessions.count, 1);
    });
  });

  group('logout', () {
    test('204, then the same token is 401 on a staff route', () async {
      final t = await rig.token();
      final r = await rig.send('POST', '/staff/logout', headers: _session(t));
      expect(r.statusCode, 204);
      expect(await r.readAsString(), isEmpty);
      expect(
        (await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _session(t),
        )).statusCode,
        401,
      );
      expect(rig.sessions.count, 0);
    });

    test('a second logout is 401; no header is 401', () async {
      final t = await rig.token();
      await rig.send('POST', '/staff/logout', headers: _session(t));
      expect(
        (await rig.send(
          'POST',
          '/staff/logout',
          headers: _session(t),
        )).statusCode,
        401,
      );
      expect((await rig.send('POST', '/staff/logout')).statusCode, 401);
      expect(
        (await rig.send(
          'POST',
          '/staff/logout',
          headers: _session(''),
        )).statusCode,
        401,
      );
    });

    test('password headers are not a logout', () async {
      expect(
        (await rig.send('POST', '/staff/logout', headers: _pw)).statusCode,
        401,
      );
    });

    test('other sessions of the account are unaffected', () async {
      final a = await rig.token();
      final b = await rig.token();
      await rig.send('POST', '/staff/logout', headers: _session(a));
      expect(rig.sessions.validate(a), isNull);
      expect(rig.sessions.validate(b), isNotNull);
      expect(rig.sessions.count, 1);
    });

    test('staff routes disabled: 403', () async {
      final off = _Rig(id: null, password: null);
      addTearDown(off.dispose);
      expect(
        (await off.send(
          'POST',
          '/staff/logout',
          headers: _session('x'),
        )).statusCode,
        403,
      );
    });
  });

  group('the cap of 20', () {
    test('the 21st login ends the first; the table never passes 20', () async {
      final tokens = <String>[];
      for (var i = 0; i < 21; i++) {
        rig.clock.advance(const Duration(seconds: 1));
        tokens.add(await rig.token());
        expect(rig.sessions.count, lessThanOrEqualTo(20));
      }
      expect(rig.sessions.validate(tokens.first), isNull);
      for (final t in tokens.skip(1)) {
        expect(rig.sessions.validate(t), isNotNull);
      }
      expect(rig.sessions.count, 20);
    });

    test('expired rows do not count against the cap', () async {
      final first = await rig.token();
      rig.clock.advance(const Duration(hours: 17));
      final others = [for (var i = 0; i < 20; i++) await rig.token()];
      expect(rig.sessions.validate(first), isNull);
      expect(rig.sessions.validate(others.first), isNotNull);
      expect(rig.sessions.count, 20);
    });
  });

  group('restart signs everyone out (a file database)', () {
    late Directory dir;
    late String path;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('staff_login_test');
      path = '${dir.path}/orders.db';
    });
    tearDown(() => dir.deleteSync(recursive: true));

    Future<String> loginOn(_Rig r) => r.token();

    Future<Response> patchWith(_Rig r, String t) => r.send(
      'PATCH',
      '/menu/xoi-thit',
      body: {'available': true},
      headers: _session(t),
    );

    for (final (name, id, password) in <(String, String, String)>[
      ('same ID and password', _id, _password),
      ('a different password', _id, 'another-password-456'),
      ('a different ID', 'someone-else', _password),
    ]) {
      test('$name: rows present at startup are all deleted', () async {
        final a = _Rig(path: path);
        final t = await loginOn(a);
        await a.dispose();
        final b = _Rig(path: path, id: id, password: password);
        addTearDown(b.dispose);
        expect(b.sessions.count, 0);
        expect(b.db.select('SELECT * FROM staff_sessions'), isEmpty);
        expect(b.sessions.validate(t), isNull);
        expect((await patchWith(b, t)).statusCode, 401);
      });
    }

    test('a login after a restart: new token works, old one is 401', () async {
      final a = _Rig(path: path);
      final old = await loginOn(a);
      await a.dispose();
      final b = _Rig(path: path);
      addTearDown(b.dispose);
      final fresh = await loginOn(b);
      expect(fresh, isNot(old));
      expect((await patchWith(b, fresh)).statusCode, 200);
      expect((await patchWith(b, old)).statusCode, 401);
    });

    test(
      'password A -> B -> A across restarts never revives a token',
      () async {
        final a = _Rig(path: path);
        final t = await loginOn(a);
        await a.dispose();
        final b = _Rig(path: path, password: 'another-password-456');
        await b.dispose();
        final c = _Rig(path: path);
        addTearDown(c.dispose);
        expect(c.sessions.validate(t), isNull);
        expect((await patchWith(c, t)).statusCode, 401);
      },
    );

    test('nothing password-derived is left in the database header', () async {
      final a = _Rig(path: path);
      await loginOn(a);
      expect(a.db.select('PRAGMA application_id').first.values.first, 0);
      await a.dispose();
      // Two different passwords leave the same header value.
      final b = _Rig(path: path, password: 'another-password-456');
      expect((await b.login(password: 'another-password-456')).statusCode, 200);
      expect(b.db.select('PRAGMA application_id').first.values.first, 0);
      await b.dispose();
    });

    test('disabled gate: a stored token is not accepted', () async {
      final a = _Rig(path: path);
      final t = await loginOn(a);
      await a.dispose();
      final b = _Rig(path: path, id: null, password: null);
      addTearDown(b.dispose);
      expect(b.sessions.validate(t), isNull);
      expect((await patchWith(b, t)).statusCode, 403);
    });
  });

  group('only a hash is stored', () {
    test('no column holds the token in any form; it is an HMAC', () async {
      final t = await rig.token(label: 'Tablet');
      final rows = rig.db.select('SELECT * FROM staff_sessions');
      expect(rows, hasLength(1));
      final row = rows.single;
      final forms = <String>{
        t,
        base64.encode(base64Url.decode(base64Url.normalize(t))),
        hex(base64Url.decode(base64Url.normalize(t))),
        base64Url.normalize(t),
      };
      for (final value in row.values) {
        for (final form in forms) {
          expect('$value', isNot(contains(form)));
        }
      }
      final hash = row['token_hash'] as String;
      expect(hash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(hash, isNot(sha256.convert(utf8.encode(t)).toString()));
      expect(
        hash,
        isNot(
          sha256.convert(base64Url.decode(base64Url.normalize(t))).toString(),
        ),
      );
      final key = utf8.encode('$_id\n$_password');
      expect(hash, Hmac(sha256, key).convert(utf8.encode(t)).toString());
      expect(row['id'], matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(row['id'], isNot(t));
    });

    test('two sessions never share a hash or an id', () async {
      for (var i = 0; i < 10; i++) {
        await rig.token();
      }
      final rows = rig.db.select('SELECT id, token_hash FROM staff_sessions');
      expect(rows.map((r) => r['token_hash']).toSet(), hasLength(10));
      expect(rows.map((r) => r['id']).toSet(), hasLength(10));
    });

    test('the key includes the ID: another ID gives another hash', () {
      final other = _Rig(id: 'other-staff');
      addTearDown(other.dispose);
      final a = rig.sessions.create();
      final b = other.sessions.create();
      expect(
        rig.db.select('SELECT token_hash AS h FROM staff_sessions').single['h'],
        isNot(
          other.db
              .select('SELECT token_hash AS h FROM staff_sessions')
              .single['h'],
        ),
      );
      expect(a.token, isNot(b.token));
    });

    test('tokens are 43 chars of base64url, random each time', () {
      final tokens = {for (var i = 0; i < 50; i++) rig.sessions.create().token};
      expect(tokens, hasLength(50));
      for (final t in tokens) {
        expect(t, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
        expect(base64Url.decode(base64Url.normalize(t)), hasLength(32));
      }
    });
  });

  group('the token never leaks', () {
    test('not in other responses, the request log or toString', () async {
      final t = await rig.token();
      final responses = <Response>[
        await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _session(t),
        ),
        await rig.send(
          'PATCH',
          '/menu/xoi-thit',
          body: {'available': true},
          headers: _session('${t}x'),
        ),
        await rig.send(
          'POST',
          '/orders/nope/confirm-payment',
          headers: _session(t),
        ),
        await rig.send(
          'GET',
          '/orders/export?month=2026-11',
          headers: _session(t),
        ),
        await rig.send('POST', '/staff/logout', headers: _session(t)),
        await rig.send('POST', '/staff/logout', headers: _session(t)),
        await rig.send('GET', '/menu', headers: _session(t)),
      ];
      for (final r in responses) {
        expect(await r.readAsString(), isNot(contains(t)));
        for (final v in r.headers.values) {
          expect(v, isNot(contains(t)));
        }
      }
      expect(rig.log, isNotEmpty);
      expect(rig.log.join('\n'), isNot(contains(t)));
      expect(rig.log.join('\n'), isNot(contains(_password)));
      expect(rig.sessions.toString(), isNot(contains(t)));
      expect(rig.gate.toString(), isNot(contains(t)));
      final created = rig.sessions.create();
      expect(created.toString(), isNot(contains(created.token)));
      expect(
        rig.sessions.validate(created.token).toString(),
        isNot(contains(created.token)),
      );
    });

    test('a bad session error echoes nothing from the request', () async {
      final r = await rig.send(
        'PATCH',
        '/menu/xoi-thit',
        body: {'available': true},
        headers: _session('secret-looking-value'),
      );
      final body = await r.readAsString();
      expect(r.statusCode, 401);
      expect(body, isNot(contains('secret-looking-value')));
    });

    test('the password is never in a login reply or log', () async {
      final r = await rig.login(password: 'wrong-password-123');
      expect(await r.readAsString(), isNot(contains('wrong-password-123')));
      expect(rig.log.join('\n'), isNot(contains('wrong-password-123')));
    });
  });

  group('constant-time comparison', () {
    test('equal-length strings that differ in the last byte do not match', () {
      expect(constantTimeEquals('a' * 42 + 'b', 'a' * 42 + 'c'), isFalse);
      expect(constantTimeEquals('a' * 43, 'a' * 43), isTrue);
      expect(constantTimeEquals('a' * 43, 'a' * 42), isFalse);
    });

    test('the code compares hashes and both login halves with it', () {
      final sessions = File('lib/staff_sessions.dart').readAsStringSync();
      expect(sessions, contains('constantTimeEquals(hash'));
      final gate = File('lib/staff_gate.dart').readAsStringSync();
      expect(gate, contains('constantTimeEquals(id, expectedId)'));
      expect(gate, contains('constantTimeEquals(password, expectedPassword)'));
      expect(gate, contains('idMatches & passwordMatches'));
      // No plain == on a token or hash in the sessions file.
      expect(sessions, isNot(contains("token_hash'] ==")));
    });
  });

  group('the six session-accepting routes', () {
    // (name, method, path, body, status when it passes the gate)
    final routes = <(String, String, String, Object?, int)>[
      ('PATCH /menu/{id}', 'PATCH', '/menu/xoi-thit', {'available': true}, 200),
      (
        'POST /menu',
        'POST',
        '/menu',
        {'name': 'Món thử', 'price': 1000, 'category': 'drink'},
        201,
      ),
      ('confirm-payment', 'POST', '/orders/o1/confirm-payment', null, 404),
      (
        'staff-switch-to-cash',
        'POST',
        '/orders/o1/staff-switch-to-cash',
        null,
        404,
      ),
      (
        'staff-switch-to-static-transfer',
        'POST',
        '/orders/o1/staff-switch-to-static-transfer',
        null,
        404,
      ),
      (
        'PATCH /orders/{id}',
        'PATCH',
        '/orders/o1',
        {'status': 'finished'},
        200,
      ),
    ];

    for (final (name, method, path, body, ok) in routes) {
      group(name, () {
        setUp(() async {
          // An order for the order routes to find.
          await rig.send('POST', '/orders', body: _cashOrder('o1'));
          if (ok == 404) {
            // These answer 404 for an unknown id; use one.
          }
        });
        final target = ok == 404 ? path.replaceFirst('o1', 'unknown') : path;

        test('works with a session', () async {
          final t = await rig.token();
          final r = await rig.send(
            method,
            target,
            body: body,
            headers: _session(t),
          );
          expect(r.statusCode, ok);
        });

        test('works with the password headers', () async {
          final r = await rig.send(method, target, body: body, headers: _pw);
          expect(r.statusCode, ok);
        });

        test('is 401 with neither', () async {
          final r = await rig.send(method, target, body: body);
          expect(r.statusCode, 401);
        });

        test(
          'a present but invalid session is 401 even with the right password',
          () async {
            for (final bad in ['nope', '', 'a' * 5000]) {
              final r = await rig.send(
                method,
                target,
                body: body,
                headers: {..._pw, ..._session(bad)},
              );
              expect(r.statusCode, 401);
            }
            // And the password was not counted: still not locked.
            expect(
              (await rig.send(
                method,
                target,
                body: body,
                headers: _pw,
              )).statusCode,
              ok,
            );
          },
        );

        test('a valid session wins over wrong password headers', () async {
          final t = await rig.token();
          final r = await rig.send(
            method,
            target,
            body: body,
            headers: {..._wrongPw, ..._session(t)},
          );
          expect(r.statusCode, ok);
          // The wrong headers were ignored, not counted.
          for (var i = 0; i < 10; i++) {
            await rig.send(
              method,
              target,
              body: body,
              headers: {..._wrongPw, ..._session(t)},
            );
          }
          expect(
            (await rig.send(
              method,
              target,
              body: body,
              headers: _pw,
            )).statusCode,
            ok == 201
                ? anyOf(201, 409)
                : ok, // a repeated add is a duplicate: past the gate
          );
        });

        test('an ended session is 401', () async {
          final t = await rig.token();
          await rig.send('POST', '/staff/logout', headers: _session(t));
          final r = await rig.send(
            method,
            target,
            body: body,
            headers: _session(t),
          );
          expect(r.statusCode, 401);
        });

        test(
          'staff routes disabled: 403, also with a session header',
          () async {
            final off = _Rig(id: null, password: null);
            addTearDown(off.dispose);
            expect(
              (await off.send(
                method,
                target,
                body: body,
                headers: _session('x'),
              )).statusCode,
              403,
            );
            expect(
              (await off.send(
                method,
                target,
                body: body,
                headers: _pw,
              )).statusCode,
              403,
            );
          },
        );

        test('the gate answers before the body is read', () async {
          var read = false;
          final stream = Stream<List<int>>.fromIterable([utf8.encode('{}')])
              .map((c) {
                read = true;
                return c;
              });
          final r = await rig.handler(
            Request(method, Uri.parse('http://localhost$target'), body: stream),
          );
          expect(r.statusCode, 401);
          expect(read, isFalse);
          final bad = await rig.handler(
            Request(
              method,
              Uri.parse('http://localhost$target'),
              headers: _session('nope'),
              body: stream,
            ),
          );
          expect(bad.statusCode, 401);
          expect(read, isFalse);
        });
      });
    }

    test('checkRequest tells which session let the request in', () async {
      final t = await rig.token();
      final id = rig.sessions.validate(t)!.id;
      final viaSession = rig.gate.checkRequest(
        Request('GET', Uri.parse('http://localhost/x'), headers: _session(t)),
      );
      expect(viaSession.denied, isNull);
      expect(viaSession.sessionId, id);
      final viaPassword = rig.gate.checkRequest(
        Request('GET', Uri.parse('http://localhost/x'), headers: _pw),
      );
      expect(viaPassword.denied, isNull);
      expect(viaPassword.sessionId, isNull);
    });
  });

  group('GET /orders/export needs the password headers', () {
    for (final query in [
      'month=2026-11',
      'month=2026-11&report=detail',
      'month=2026-11&report=summary',
    ]) {
      test('$query: 401 with a session only', () async {
        final t = await rig.token();
        final r = await rig.send(
          'GET',
          '/orders/export?$query',
          headers: _session(t),
        );
        expect(r.statusCode, 401);
      });
    }

    test('200 with the password headers (CSV and detail)', () async {
      expect(
        (await rig.send(
          'GET',
          '/orders/export?month=2026-11',
          headers: _pw,
        )).statusCode,
        200,
      );
      expect(
        (await rig.send(
          'GET',
          '/orders/export?month=2026-11&report=detail',
          headers: _pw,
        )).statusCode,
        200,
      );
    });

    test('200 with the password headers (summary)', () async {
      final withShop = _Rig(shopSettings: ShopSettings(_shopEnv));
      addTearDown(withShop.dispose);
      expect(
        (await withShop.send(
          'GET',
          '/orders/export?month=2026-11&report=summary',
          headers: _pw,
        )).statusCode,
        200,
      );
    });

    test('a wrong export password does not end the session', () async {
      final t = await rig.token();
      await rig.send('GET', '/orders/export?month=2026-11', headers: _wrongPw);
      expect(rig.sessions.validate(t), isNotNull);
    });
  });

  group('CORS', () {
    test('a preflight to a menu or orders staff route does not allow '
        'x-staff-session', () async {
      for (final path in ['/menu/xoi-thit', '/orders/o1/confirm-payment']) {
        final r = await rig.send(
          'OPTIONS',
          path,
          headers: {
            'origin': 'https://evil.example',
            'access-control-request-method': 'PATCH',
            'access-control-request-headers': 'x-staff-session',
          },
        );
        final allowed = (r.headers['access-control-allow-headers'] ?? '')
            .toLowerCase();
        expect(allowed, isNot(contains('x-staff-session')), reason: path);
        expect(r.statusCode, 200, reason: path);
      }
    });

    test('a preflight to /staff/login or /staff/logout is refused outright '
        '(no Access-Control-* header), so a cross-origin page cannot pass a '
        'blind login guess through the body', () async {
      for (final path in ['/staff/login', '/staff/logout']) {
        final r = await rig.send(
          'OPTIONS',
          path,
          headers: {
            'origin': 'https://evil.example',
            'access-control-request-method': 'POST',
            'access-control-request-headers': 'content-type',
          },
        );
        expect(
          r.headers.keys.map((k) => k.toLowerCase()),
          everyElement(isNot(startsWith('access-control-'))),
          reason: path,
        );
      }
    });

    test(
      'the two /staff/* routes send no access-control-allow-origin',
      () async {
        final t = await rig.token();
        final replies = [
          await rig.send(
            'POST',
            '/staff/login',
            body: {'id': _id, 'password': _password},
            headers: {'origin': 'https://evil.example'},
          ),
          await rig.send(
            'POST',
            '/staff/login',
            body: 'bad',
            headers: {'origin': 'https://evil.example'},
          ),
          await rig.send(
            'POST',
            '/staff/logout',
            headers: {..._session(t), 'origin': 'https://evil.example'},
          ),
          await rig.send(
            'POST',
            '/staff/logout',
            headers: {..._session('x'), 'origin': 'https://evil.example'},
          ),
        ];
        for (final r in replies) {
          expect(
            r.headers.keys.map((k) => k.toLowerCase()),
            isNot(contains('access-control-allow-origin')),
          );
        }
      },
    );
  });
}

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
