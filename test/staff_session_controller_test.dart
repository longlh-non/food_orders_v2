import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/api/export_client.dart';
import 'package:food_orders/restaurant/api/staff_session_client.dart';
import 'package:food_orders/restaurant/state/staff_credentials.dart';
import 'package:food_orders/restaurant/state/staff_session_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const token = 'test-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
final future = DateTime.utc(2026, 11, 29, 23);
final past = DateTime.utc(2026, 11, 29, 7);
final now = DateTime.utc(2026, 11, 29, 8);

StaffSession session({DateTime? expiresAt}) =>
    StaffSession(token: token, expiresAt: expiresAt ?? future);

/// A fake storage backed by a map, shared by two controllers to simulate a
/// page reload reading what an earlier one wrote.
class _FakeStorage {
  StaffSession? value;
  StaffSession? read() => value;
  void write(StaffSession? session) => value = session;
}

void main() {
  test('signIn stores and notifies once', () {
    final storage = _FakeStorage();
    final controller = StaffSessionController(
      readSession: storage.read,
      writeSession: storage.write,
      now: () => now,
    );
    var calls = 0;
    controller.addListener(() => calls++);

    controller.signIn(session());
    expect(controller.signedIn, isTrue);
    expect(controller.session?.token, token);
    expect(controller.headers, {'X-Staff-Session': token});
    expect(calls, 1);
    expect(storage.value?.token, token);
  });

  test('starts signed out with no headers', () {
    final controller = StaffSessionController(
      readSession: () => null,
      writeSession: (_) {},
    );
    expect(controller.signedIn, isFalse);
    expect(controller.session, isNull);
    expect(controller.headers, isNull);
  });

  group('signOut', () {
    test(
      'clears memory and storage before the server call, and notifies',
      () async {
        final storage = _FakeStorage();
        var loggedOut = false;
        final client = StaffSessionClient(
          client: MockClient((_) async {
            // By the time the request is sent, the controller must already
            // show signed out.
            loggedOut = true;
            return http.Response('', 204);
          }),
        );
        final controller = StaffSessionController(
          client: client,
          readSession: storage.read,
          writeSession: storage.write,
        )..signIn(session());

        var calls = 0;
        controller.addListener(() => calls++);
        final signingOut = controller.signOut();
        // Already cleared synchronously, before the (async) server call lands.
        expect(controller.signedIn, isFalse);
        expect(storage.value, isNull);
        expect(calls, 1);
        await signingOut;
        expect(loggedOut, isTrue);
      },
    );

    test('a failed server call changes nothing visible', () async {
      final client = StaffSessionClient(
        client: MockClient((_) async => http.Response('x', 500)),
      );
      final controller = StaffSessionController(
        client: client,
        readSession: () => null,
        writeSession: (_) {},
      )..signIn(session());
      await controller.signOut();
      expect(controller.signedIn, isFalse);
    });

    test('tellServer: false skips the server call', () async {
      var sent = false;
      final client = StaffSessionClient(
        client: MockClient((_) async {
          sent = true;
          return http.Response('', 204);
        }),
      );
      final controller = StaffSessionController(
        client: client,
        readSession: () => null,
        writeSession: (_) {},
      )..signIn(session());
      await controller.signOut(tellServer: false);
      expect(controller.signedIn, isFalse);
      expect(sent, isFalse);
    });

    test(
      'a second call on an already-signed-out controller does nothing',
      () async {
        var sent = false;
        var wrote = false;
        final client = StaffSessionClient(
          client: MockClient((_) async {
            sent = true;
            return http.Response('', 204);
          }),
        );
        final controller = StaffSessionController(
          client: client,
          readSession: () => null,
          writeSession: (_) => wrote = true,
        );
        var calls = 0;
        controller.addListener(() => calls++);
        await controller.signOut();
        expect(calls, 0);
        expect(sent, isFalse);
        expect(wrote, isFalse);
      },
    );
  });

  test('endLocally clears and notifies without a request', () async {
    var sent = false;
    final client = StaffSessionClient(
      client: MockClient((_) async {
        sent = true;
        return http.Response('', 204);
      }),
    );
    final controller = StaffSessionController(
      client: client,
      readSession: () => null,
      writeSession: (_) {},
    )..signIn(session());
    var calls = 0;
    controller.addListener(() => calls++);

    controller.endLocally();
    expect(controller.signedIn, isFalse);
    expect(calls, 1);
    expect(sent, isFalse);

    // A second call on an already-signed-out controller does nothing.
    controller.endLocally();
    expect(calls, 1);
  });

  group('init', () {
    test('nothing stored: stays signed out', () {
      final controller = StaffSessionController(
        readSession: () => null,
        writeSession: (_) => fail('should not write'),
        now: () => now,
      )..init();
      expect(controller.signedIn, isFalse);
    });

    test('an expired session is deleted and leaves it signed out', () {
      StaffSession? written = session(); // pretend something is there
      final controller = StaffSessionController(
        readSession: () => session(expiresAt: past),
        writeSession: (s) => written = s,
        now: () => now,
      )..init();
      expect(controller.signedIn, isFalse);
      expect(written, isNull);
    });

    test('a session expiring exactly now is treated as expired', () {
      final controller = StaffSessionController(
        readSession: () => session(expiresAt: now),
        writeSession: (_) {},
        now: () => now,
      )..init();
      expect(controller.signedIn, isFalse);
    });

    test('a good value: signed in, nothing deleted', () {
      var wrote = false;
      final controller = StaffSessionController(
        readSession: () => session(),
        writeSession: (_) => wrote = true,
        now: () => now,
      )..init();
      expect(controller.signedIn, isTrue);
      expect(controller.session?.token, token);
      expect(wrote, isFalse);
    });

    test('a second controller (a reload) reads the same stored value', () {
      final storage = _FakeStorage();
      final first = StaffSessionController(
        readSession: storage.read,
        writeSession: storage.write,
        now: () => now,
      );
      first.signIn(session());

      final reload = StaffSessionController(
        readSession: storage.read,
        writeSession: storage.write,
        now: () => now,
      )..init();
      expect(reload.signedIn, isTrue);
      expect(reload.session?.token, token);
    });
  });

  test('toString never shows the token', () {
    final controller = StaffSessionController(
      readSession: () => null,
      writeSession: (_) {},
    )..signIn(session());
    expect(controller.toString(), isNot(contains(token)));
  });

  test('a 401 from ExportClient leaves a signed-in controller signed in '
      '(the two are entirely decoupled)', () async {
    final controller = StaffSessionController(
      readSession: () => null,
      writeSession: (_) {},
    )..signIn(session());
    final export = ExportClient(
      client: MockClient((_) async => http.Response('x', 401)),
    );
    await expectLater(
      export.fetchMonth(
        '2026-11',
        credentials: const StaffCredentials(id: 'a', password: 'b'),
      ),
      throwsA(
        isA<ExportException>().having(
          (e) => e.failure,
          'failure',
          ExportFailure.wrongCredentials,
        ),
      ),
    );
    expect(controller.signedIn, isTrue);
  });

  group('login, sessionEnded and endLocally(token:)', () {
    StaffSessionController make({
      Future<http.Response> Function(http.Request)? respond,
      _FakeStorage? storage,
    }) {
      final store = storage ?? _FakeStorage();
      return StaffSessionController(
        client: StaffSessionClient(
          client: MockClient(respond ?? (_) async => http.Response('', 204)),
        ),
        readSession: store.read,
        writeSession: store.write,
        now: () => now,
      );
    }

    test('login signs in with the reply and clears sessionEnded', () async {
      final storage = _FakeStorage();
      final controller =
          make(
              storage: storage,
              respond: (_) async => http.Response(
                '{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",'
                '"expiresAt":"2026-11-29T23:00:00Z","lifetimeSeconds":57600}',
                200,
              ),
            )
            ..signIn(session())
            ..endLocally();
      expect(controller.sessionEnded, isTrue);
      await controller.login(
        const StaffCredentials(id: 'test-staff', password: 'test-pass-1234'),
      );
      expect(controller.signedIn, isTrue);
      expect(controller.sessionEnded, isFalse);
      expect(storage.value?.token, 'A' * 43);
    });

    test('a refused login leaves the controller as it was', () async {
      final controller = make(respond: (_) async => http.Response('', 401));
      await expectLater(
        controller.login(
          const StaffCredentials(id: 'test-staff', password: 'test-pass-1234'),
        ),
        throwsA(isA<StaffSessionException>()),
      );
      expect(controller.signedIn, isFalse);
      expect(controller.sessionEnded, isFalse);
    });

    test('endLocally marks the session ended; signOut does not', () async {
      final controller = make()..signIn(session());
      controller.endLocally();
      expect(controller.sessionEnded, isTrue);
      controller.signIn(session());
      expect(controller.sessionEnded, isFalse);
      await controller.signOut();
      expect(controller.sessionEnded, isFalse);
    });

    test('init with an expired session marks it ended', () {
      final controller = make(
        storage: _FakeStorage()..value = session(expiresAt: past),
      )..init();
      expect(controller.signedIn, isFalse);
      expect(controller.sessionEnded, isTrue);
    });

    test('endLocally(token:) ignores a 401 meant for an older session', () {
      final controller = make()..signIn(session());
      var calls = 0;
      controller.addListener(() => calls++);
      controller.endLocally(token: 'an-older-token');
      expect(controller.signedIn, isTrue);
      expect(calls, 0);
      controller.endLocally(token: token);
      expect(controller.signedIn, isFalse);
      expect(calls, 1);
    });
  });
}
