import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/api/staff_session_client.dart';
import 'package:food_orders/restaurant/state/staff_credentials.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Obviously fake test values.
const staffId = 'test-staff';
const password = 'test-password-1234';
const creds = StaffCredentials(id: staffId, password: password);
const token = 'test-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

http.Response json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<http.Request> sent;
  StaffSessionClient answering(Future<http.Response> Function() respond) {
    sent = [];
    return StaffSessionClient(
      client: MockClient((request) {
        sent.add(request);
        return respond();
      }),
    );
  }

  group('login', () {
    test('sends exactly id and password to /api/staff/login', () async {
      final client = answering(
        () async => json({
          'token': token,
          'expiresAt': '2026-11-29T00:00:00.000Z',
          'lifetimeSeconds': 57600,
        }),
      );
      final session = await client.login(creds);
      final request = sent.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/staff/login');
      expect(jsonDecode(request.body), {'id': staffId, 'password': password});
      expect(session.token, token);
      expect(session.expiresAt, DateTime.utc(2026, 11, 29));
    });

    test('a deviceLabel is sent when given', () async {
      final client = answering(
        () async => json({
          'token': token,
          'expiresAt': '2026-11-29T00:00:00.000Z',
          'lifetimeSeconds': 57600,
        }),
      );
      await client.login(creds, deviceLabel: 'Tablet bếp');
      expect(jsonDecode(sent.single.body), {
        'id': staffId,
        'password': password,
        'deviceLabel': 'Tablet bếp',
      });
    });

    test('no deviceLabel: the field is left out entirely', () async {
      final client = answering(
        () async => json({
          'token': token,
          'expiresAt': '2026-11-29T00:00:00.000Z',
          'lifetimeSeconds': 57600,
        }),
      );
      await client.login(creds);
      expect(jsonDecode(sent.single.body).containsKey('deviceLabel'), isFalse);
    });

    for (final (status, failure) in [
      (400, StaffSessionFailure.invalid),
      (401, StaffSessionFailure.wrongCredentials),
      (403, StaffSessionFailure.disabled),
      (500, StaffSessionFailure.other),
    ]) {
      test('$status -> ${failure.name}', () async {
        final client = answering(
          () async => http.Response('server text $token', status),
        );
        try {
          await client.login(creds);
          fail('should throw');
        } on StaffSessionException catch (e) {
          expect(e.failure, failure);
          expect(e.statusCode, status);
          for (final secret in [token, staffId, password]) {
            expect(e.toString(), isNot(contains(secret)));
            expect(e.message, isNot(contains(secret)));
          }
        }
      });
    }

    test('429 carries Retry-After when sent, null otherwise', () async {
      final client = answering(
        () async => http.Response('x', 429, headers: {'retry-after': '42'}),
      );
      try {
        await client.login(creds);
        fail('should throw');
      } on StaffSessionException catch (e) {
        expect(e.failure, StaffSessionFailure.tooManyTries);
        expect(e.retryAfterSeconds, 42);
      }
      final noHeader = answering(() async => http.Response('x', 429));
      try {
        await noHeader.login(creds);
        fail('should throw');
      } on StaffSessionException catch (e) {
        expect(e.retryAfterSeconds, isNull);
      }
    });

    test('no answer -> other, no status', () async {
      final client = answering(() async => throw http.ClientException('x'));
      try {
        await client.login(creds);
        fail('should throw');
      } on StaffSessionException catch (e) {
        expect(e.failure, StaffSessionFailure.other);
        expect(e.statusCode, isNull);
      }
    });

    for (final (label, body) in [
      ('not JSON', http.Response('<html>', 200)),
      ('a JSON list', json([1, 2])),
      (
        'an empty token',
        json({'token': '', 'expiresAt': '2026-11-29T00:00:00.000Z'}),
      ),
      ('a missing token', json({'expiresAt': '2026-11-29T00:00:00.000Z'})),
      (
        'a non-string token',
        json({'token': 5, 'expiresAt': '2026-11-29T00:00:00.000Z'}),
      ),
      (
        'a token with the wrong shape (too short)',
        json({'token': 'short', 'expiresAt': '2026-11-29T00:00:00.000Z'}),
      ),
      (
        'a token with a character base64url never has',
        json({
          'token': 'test-token-!AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
          'expiresAt': '2026-11-29T00:00:00.000Z',
        }),
      ),
      ('an unparseable expiresAt', json({'token': token, 'expiresAt': 'soon'})),
      ('a missing expiresAt', json({'token': token})),
    ]) {
      test('a 200 with $label -> other', () async {
        final client = answering(() async => body);
        try {
          await client.login(creds);
          fail('should throw');
        } on StaffSessionException catch (e) {
          expect(e.failure, StaffSessionFailure.other);
          expect(e.statusCode, 200);
        }
      });
    }

    test(
      'an extra field in the reply (lifetimeSeconds) is just ignored',
      () async {
        final client = answering(
          () async => json({
            'token': token,
            'expiresAt': '2026-11-29T00:00:00.000Z',
            'lifetimeSeconds': 57600,
            'somethingElse': 'x',
          }),
        );
        final session = await client.login(creds);
        expect(session.token, token);
      },
    );

    test('unsendable credentials: ArgumentError, nothing sent', () async {
      final client = answering(
        () async =>
            json({'token': token, 'expiresAt': '2026-11-29T00:00:00.000Z'}),
      );
      for (final bad in [
        const StaffCredentials(id: 'nhân-viên', password: password),
        const StaffCredentials(id: staffId, password: ''),
      ]) {
        expect(() => client.login(bad), throwsArgumentError);
      }
      expect(sent, isEmpty);
    });

    test('a bad deviceLabel: ArgumentError, nothing sent', () async {
      final client = answering(
        () async =>
            json({'token': token, 'expiresAt': '2026-11-29T00:00:00.000Z'}),
      );
      for (final bad in ['a' * 41, 'a\u0007b', 'a\nb']) {
        expect(
          () => client.login(creds, deviceLabel: bad),
          throwsArgumentError,
        );
      }
      expect(sent, isEmpty);
    });

    test('a 40-unit deviceLabel is fine', () async {
      final client = answering(
        () async =>
            json({'token': token, 'expiresAt': '2026-11-29T00:00:00.000Z'}),
      );
      await client.login(creds, deviceLabel: 'a' * 40);
      expect(sent, hasLength(1));
    });
  });

  group('logout', () {
    test('sends only the session header to /api/staff/logout', () async {
      final client = answering(() async => http.Response('', 204));
      final session = StaffSession(token: token, expiresAt: DateTime.utc(2026));
      await client.logout(session);
      final request = sent.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/staff/logout');
      expect(request.headers['X-Staff-Session'], token);
      expect(request.headers.containsKey('X-Staff-Id'), isFalse);
      expect(request.headers.containsKey('X-Staff-Password'), isFalse);
      expect(request.body, isEmpty);
    });

    test('a 401 on logout does not throw to the caller', () async {
      final client = answering(() async => http.Response('x', 401));
      final session = StaffSession(token: token, expiresAt: DateTime.utc(2026));
      await client.logout(session); // must not throw
    });

    test('a network error on logout does not throw to the caller', () async {
      final client = answering(() async => throw http.ClientException('x'));
      final session = StaffSession(token: token, expiresAt: DateTime.utc(2026));
      await client.logout(session); // must not throw
    });
  });

  test('StaffSession never shows the token', () {
    final session = StaffSession(token: token, expiresAt: DateTime.utc(2026));
    expect(session.toString(), isNot(contains(token)));
    expect(session.headers, {'X-Staff-Session': token});
  });
}
