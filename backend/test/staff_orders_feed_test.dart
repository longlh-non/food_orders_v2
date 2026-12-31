// The session-only order feed (staff-orders-feed-backend, decisions PS-10
// and PS-11): `GET /orders` and `GET /orders/stream` need a live
// `X-Staff-Session`; the password headers are ignored there, never counted
// toward the lock and never answered with 429. An open staff stream is
// closed by the server once its session ends.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/order_keys.dart';
import 'package:food_orders_backend/orders_api.dart';
import 'package:food_orders_backend/staff_api.dart';
import 'package:food_orders_backend/staff_gate.dart';
import 'package:food_orders_backend/staff_sessions.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const _staffId = 'test-staff';
const _staffPassword = 'staff-password-for-tests-1234';
const _passwordHeaders = {
  staffIdHeader: _staffId,
  staffPasswordHeader: _staffPassword,
};
const _wrongPasswordHeaders = {
  staffIdHeader: _staffId,
  staffPasswordHeader: 'wrong-password-1234',
};
const _sessionError = '{"error":"Missing, unknown or expired staff session"}';

Map<String, dynamic> _order(String id) => {
  'id': id,
  'customerName': 'Alice',
  'items': [
    {'id': 'xoi-thit', 'name': 'Xôi thịt', 'quantity': 1, 'price': 25000},
  ],
  'status': 'awaiting_payment',
  'placedAt': '2026-12-05T08:00:00.000',
};

/// A stand-in for `stderr` that keeps what is written to it.
class _CapturedStderr implements Stdout {
  final text = StringBuffer();
  @override
  void writeln([Object? object = '']) => text.writeln('$object');
  @override
  void write(Object? object) => text.write('$object');
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Database db;
  late StaffSessions sessions;
  late StaffGate gate;
  late OrdersApi api;
  late StaffApi staffApi;
  late Handler handler;
  // The sessions' clock and the gate's lock clock (the same one).
  late DateTime clock;
  // Every line `logRequests` writes, like `bin/server.dart`.
  late List<String> logLines;

  void open({String? id = _staffId, String? password = _staffPassword}) {
    clock = DateTime.utc(2026, 12, 5, 8, 0);
    db = openDatabase(':memory:');
    sessions = StaffSessions(db, id: id, password: password, now: () => clock);
    gate = StaffGate(
      id: id,
      password: password,
      now: () => clock,
      sessions: sessions,
    );
    api = OrdersApi(
      db,
      staffGate: gate,
      ssePingInterval: const Duration(milliseconds: 50),
    );
    staffApi = StaffApi(gate, sessions);
    logLines = [];
    handler = const Pipeline()
        .addMiddleware(
          logRequests(logger: (message, isError) => logLines.add(message)),
        )
        .addHandler(Cascade().add(staffApi.handler).add(api.handler).handler);
  }

  setUp(open);
  tearDown(() async {
    await api.close();
    db.close();
  });

  Future<Response> send(
    String method,
    String path, {
    Map<String, String>? headers,
    Object? body,
  }) => Future.sync(
    () => handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      ),
    ),
  );

  Future<Response> list([Map<String, String>? headers]) =>
      send('GET', '/orders', headers: headers);

  String login() => sessions.create(label: 'Tablet bep').token;

  /// Five wrong password attempts: the global lock is on afterwards.
  Future<void> lockOut() async {
    for (var i = 0; i < maxStaffFailures; i++) {
      final r = await send(
        'GET',
        '/orders/export?month=2026-12',
        headers: _wrongPasswordHeaders,
      );
      expect(r.statusCode, 401);
    }
    final locked = await send(
      'GET',
      '/orders/export?month=2026-12',
      headers: _passwordHeaders,
    );
    expect(locked.statusCode, 429, reason: 'the lock is on');
  }

  Future<void> expectSessionRefused(Response r) async {
    expect(r.statusCode, 401);
    expect(await r.readAsString(), _sessionError);
  }

  group('GET /orders', () {
    test('a valid session: 200 with the newest orders first', () async {
      final token = login();
      expect(
        (await send('POST', '/orders', body: _order('1'))).statusCode,
        200,
      );
      expect(
        (await send('POST', '/orders', body: _order('2'))).statusCode,
        200,
      );

      final r = await list({staffSessionHeader: token});

      expect(r.statusCode, 200);
      final orders = jsonDecode(await r.readAsString()) as List;
      expect([for (final o in orders) (o as Map)['id']], ['2', '1']);
    });

    test('no header: 401', () async {
      await expectSessionRefused(await list());
    });

    test(
      'the right password headers alone: 401 (session only, PS-10)',
      () async {
        await expectSessionRefused(await list(_passwordHeaders));
      },
    );

    test('an unknown session: 401, also with the right password headers '
        'next to it', () async {
      login();
      await expectSessionRefused(
        await list({staffSessionHeader: 'not-a-real-token'}),
      );
      await expectSessionRefused(
        await list({staffSessionHeader: 'x', ..._passwordHeaders}),
      );
      await expectSessionRefused(await list({staffSessionHeader: ''}));
    });

    test('an ended session (POST /staff/logout): 401', () async {
      final token = login();
      expect((await list({staffSessionHeader: token})).statusCode, 200);

      final out = await send(
        'POST',
        '/staff/logout',
        headers: {staffSessionHeader: token},
      );
      expect(out.statusCode, 204);

      await expectSessionRefused(await list({staffSessionHeader: token}));
    });

    test('an expired session: 401 (16 hours after login)', () async {
      final token = login();
      clock = clock.add(staffSessionLifetime - const Duration(seconds: 1));
      expect((await list({staffSessionHeader: token})).statusCode, 200);

      clock = clock.add(const Duration(seconds: 1));

      await expectSessionRefused(await list({staffSessionHeader: token}));
    });

    test('staff routes disabled: 403, with or without a session', () async {
      await api.close();
      db.close();
      open(id: null, password: null);

      for (final headers in [
        null,
        {staffSessionHeader: 'anything'},
        _passwordHeaders,
      ]) {
        final r = await list(headers);
        expect(r.statusCode, 403);
        expect(
          await r.readAsString(),
          '{"error":"Staff routes are disabled on this server"}',
        );
      }
    });

    test('during a password lock: a valid session is 200, anything else is '
        '401, never 429', () async {
      final token = login();
      await lockOut();

      expect((await list({staffSessionHeader: token})).statusCode, 200);
      await expectSessionRefused(await list({staffSessionHeader: 'wrong'}));
      await expectSessionRefused(await list());
      await expectSessionRefused(await list(_passwordHeaders));
      await expectSessionRefused(await list(_wrongPasswordHeaders));
    });

    test(
      'wrong sessions and wrong password headers are never counted',
      () async {
        for (var i = 0; i < 20; i++) {
          await expectSessionRefused(
            await list({staffSessionHeader: 'wrong-$i'}),
          );
          await expectSessionRefused(await list(_wrongPasswordHeaders));
        }

        // No lock: a correct login still works.
        final r = await send(
          'POST',
          '/staff/login',
          headers: {'content-type': 'application/json'},
          body: {'id': _staffId, 'password': _staffPassword},
        );
        expect(r.statusCode, 200);
        final token =
            (jsonDecode(await r.readAsString()) as Map)['token'] as String;
        expect((await list({staffSessionHeader: token})).statusCode, 200);
      },
    );

    test('the 401 and the log never carry the token', () async {
      final token = login();
      await send('POST', '/staff/logout', headers: {staffSessionHeader: token});

      final r = await list({staffSessionHeader: token});

      expect(r.statusCode, 401);
      expect(await r.readAsString(), isNot(contains(token)));
      expect(r.headers.values.join(), isNot(contains(token)));
      expect(logLines.join('\n'), isNot(contains(token)));
    });
  });

  // SSE uses request.hijack(), which only works on a real socket, so these
  // tests start a loopback server on a free port.
  group('GET /orders/stream', () {
    late HttpServer server;
    late HttpClient client;
    late Uri base;

    setUp(() async {
      server = await io.serve(handler, InternetAddress.loopbackIPv4, 0);
      client = HttpClient();
      base = Uri.parse('http://${server.address.host}:${server.port}');
    });

    tearDown(() async {
      client.close(force: true);
      await server.close(force: true);
    });

    Future<HttpClientResponse> connect(Map<String, String>? headers) async {
      final request = await client.getUrl(base.resolve('/orders/stream'));
      headers?.forEach(request.headers.set);
      return request.close();
    }

    /// An open stream: every byte received is kept in [received], and
    /// [done] completes when the server ends the connection.
    Future<
      ({
        HttpClientResponse response,
        StringBuffer received,
        Future<void> done,
        StreamIterator<String> lines,
      })
    >
    openStream(String token) async {
      final response = await connect({staffSessionHeader: token});
      expect(response.statusCode, 200);
      expect(response.headers.contentType?.mimeType, 'text/event-stream');
      final received = StringBuffer();
      final done = Completer<void>();
      final lines = StreamController<String>();
      response
          .transform(utf8.decoder)
          .listen(
            (chunk) {
              received.write(chunk);
              for (final line in const LineSplitter().convert(chunk)) {
                if (line.isNotEmpty) lines.add(line);
              }
            },
            onDone: () {
              done.complete();
              lines.close();
            },
            onError: (Object _) {
              if (!done.isCompleted) done.complete();
              lines.close();
            },
          );
      return (
        response: response,
        received: received,
        done: done.future,
        lines: StreamIterator(lines.stream),
      );
    }

    Future<String> nextLine(StreamIterator<String> lines) async {
      expect(
        await lines.moveNext().timeout(const Duration(seconds: 5)),
        isTrue,
        reason: 'stream closed early',
      );
      return lines.current;
    }

    Future<void> place(String id) async {
      final r = await send('POST', '/orders', body: _order(id));
      expect(r.statusCode, 200);
    }

    for (final (label, headers, status) in [
      ('no header', null, 401),
      ('password headers only', _passwordHeaders, 401),
      ('an unknown session', {staffSessionHeader: 'nope'}, 401),
    ]) {
      test('$label: a normal $status before the hijack', () async {
        final r = await connect(headers);
        expect(r.statusCode, status);
        expect(r.headers.contentType?.mimeType, 'application/json');
        expect(await utf8.decodeStream(r), _sessionError);
      });
    }

    test('an ended or expired session: 401 before the hijack', () async {
      final ended = login();
      sessions.revoke(ended);
      expect((await connect({staffSessionHeader: ended})).statusCode, 401);

      final expired = login();
      clock = clock.add(staffSessionLifetime);
      expect((await connect({staffSessionHeader: expired})).statusCode, 401);
    });

    test('staff routes disabled: 403 before the hijack', () async {
      await api.close();
      db.close();
      open(id: null, password: null);
      await server.close(force: true);
      server = await io.serve(handler, InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');

      final r = await connect({staffSessionHeader: 'anything'});
      expect(r.statusCode, 403);
      await r.drain<void>();
    });

    test('during a password lock: a valid session still connects, an '
        'invalid one is 401, never 429', () async {
      final token = login();
      await lockOut();

      expect((await connect({staffSessionHeader: 'wrong'})).statusCode, 401);
      expect((await connect(_passwordHeaders)).statusCode, 401);
      final s = await openStream(token);
      expect(await nextLine(s.lines), ': connected');
      await s.lines.cancel();
    });

    test('a valid session receives events and pings (no token in the '
        'bytes)', () async {
      final token = login();
      final s = await openStream(token);
      expect(await nextLine(s.lines), ': connected');

      await place('42');
      var line = await nextLine(s.lines);
      while (line == ': ping') {
        line = await nextLine(s.lines);
      }
      expect(line, startsWith('data: '));
      expect((jsonDecode(line.substring('data: '.length)) as Map)['id'], '42');
      // The ping interval is injected (50 ms here).
      while (line != ': ping') {
        line = await nextLine(s.lines);
      }

      expect(s.received.toString(), isNot(contains(token)));
      await s.lines.cancel();
    });

    test('logout closes the stream at the next event', () async {
      // A long ping, so only the event can notice the logout.
      await api.close();
      api = OrdersApi(
        db,
        staffGate: gate,
        ssePingInterval: const Duration(hours: 1),
      );
      handler = Cascade().add(staffApi.handler).add(api.handler).handler;
      await server.close(force: true);
      server = await io.serve(handler, InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');

      final token = login();
      final other = login();
      final s = await openStream(token);
      final kept = await openStream(other);
      expect(await nextLine(s.lines), ': connected');
      expect(await nextLine(kept.lines), ': connected');

      final out = await send(
        'POST',
        '/staff/logout',
        headers: {staffSessionHeader: token},
      );
      expect(out.statusCode, 204);
      await place('after-logout');

      await s.done.timeout(const Duration(seconds: 5));
      expect(s.received.toString(), isNot(contains('after-logout')));
      expect(s.received.toString(), isNot(contains(token)));
      // Another device's session is untouched and gets the event.
      expect(await nextLine(kept.lines), startsWith('data: '));
      await kept.lines.cancel();
    });

    test('expiry closes the stream at the next ping', () async {
      final token = login();
      final s = await openStream(token);
      expect(await nextLine(s.lines), ': connected');
      expect(await nextLine(s.lines), ': ping');

      clock = clock.add(staffSessionLifetime);

      await s.done.timeout(const Duration(seconds: 5));
      expect(s.received.toString(), isNot(contains(token)));
      // A new connect with the same token is now a normal 401.
      expect((await connect({staffSessionHeader: token})).statusCode, 401);
    });

    test(
      'a session check that throws closes the stream (fail closed)',
      () async {
        // Review follow-up (execute-staff-orders-feed-backend, code P2-1): the
        // database behind the sessions goes away, so `stillAllowed` throws at
        // the next ping; the server must end the connection, not keep it.
        final token = login();
        final s = await openStream(token);
        expect(await nextLine(s.lines), ': connected');
        db.close();
        // tearDown closes `db` again; give it a fresh one to close.
        db = openDatabase(':memory:');

        await s.done.timeout(const Duration(seconds: 5));
        expect(s.received.toString(), isNot(contains(token)));
      },
    );

    test('the token appears in no stream byte, log line or stderr', () async {
      final captured = _CapturedStderr();
      await IOOverrides.runZoned(() async {
        // The server is started inside the zone, so its handlers' stderr is
        // captured too.
        await server.close(force: true);
        server = await io.serve(handler, InternetAddress.loopbackIPv4, 0);
        base = Uri.parse('http://${server.address.host}:${server.port}');
        final token = login();
        final s = await openStream(token);
        expect(await nextLine(s.lines), ': connected');
        await place('7');
        await nextLine(s.lines);
        sessions.revoke(token);
        await s.done.timeout(const Duration(seconds: 5));
        // A refused connect afterwards.
        expect((await connect({staffSessionHeader: token})).statusCode, 401);

        expect(s.received.toString(), isNot(contains(token)));
        expect(logLines, isNotEmpty);
        expect(logLines.join('\n'), isNot(contains(token)));
        expect(captured.text.toString(), isNot(contains(token)));
      }, stderr: () => captured);
    });
  });

  test('the customer stream is never cut by the session check', () async {
    // `/my-orders/stream` shares `_serveSse` but has no session to check:
    // it keeps its pings however the staff sessions change.
    final server = await io.serve(handler, InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final placed = await send('POST', '/orders', body: _order('c'));
    final key =
        (jsonDecode(await placed.readAsString()) as Map)['customerKey']
            as String;

    final request = await client.getUrl(
      Uri.parse('http://localhost:${server.port}/my-orders/stream'),
    );
    request.headers.set(orderKeysHeader, key);
    final response = await request.close();
    expect(response.statusCode, 200);
    final lines = StreamIterator(
      response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .where((l) => l.isNotEmpty),
    );
    Future<String> next() async {
      expect(
        await lines.moveNext().timeout(const Duration(seconds: 5)),
        isTrue,
      );
      return lines.current;
    }

    expect(await next(), ': connected');
    clock = clock.add(const Duration(days: 2));
    expect(await next(), ': ping');
    expect(await next(), ': ping');
    await lines.cancel();
  });
}
