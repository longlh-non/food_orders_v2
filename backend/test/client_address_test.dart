// The client address and `TRUSTED_PROXIES` (order-abuse-limits-backend,
// decisions PS-12 and PS-14).
import 'dart:io';

import 'package:food_orders_backend/client_address.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'client_peer_helper.dart';

void main() {
  group('TrustedProxies.parse', () {
    for (final (label, raw) in [
      ('unset', null),
      ('empty', ''),
      ('blank', '   '),
    ]) {
      test('$label -> the default 127.0.0.1 and ::1, not invalid', () {
        final t = TrustedProxies.parse(raw);
        expect(t.invalid, isFalse);
        expect(t.count, 2);
        expect(t.contains(InternetAddress('127.0.0.1')), isTrue);
        expect(t.contains(InternetAddress('::1')), isTrue);
        expect(t.contains(InternetAddress('10.0.0.1')), isFalse);
        expect(t.describe(), ['trusted proxies: 2']);
      });
    }

    test('a valid list, with spaces around entries', () {
      final t = TrustedProxies.parse(' 172.20.0.10 , fd00::5 ');
      expect(t.invalid, isFalse);
      expect(t.count, 2);
      expect(t.contains(InternetAddress('172.20.0.10')), isTrue);
      expect(t.contains(InternetAddress('fd00::5')), isTrue);
      // The default is replaced, not added to.
      expect(t.contains(InternetAddress('127.0.0.1')), isFalse);
      // An IPv4-mapped peer counts as its IPv4 address.
      expect(t.contains(InternetAddress('::ffff:172.20.0.10')), isTrue);
      expect(t.describe(), ['trusted proxies: 2']);
    });

    for (final raw in [
      '10.0.0.1,caddy',
      'not-an-address',
      '10.0.0.1,',
      '10.0.0.0/8',
      '1.2.3.4:80',
    ]) {
      test('an invalid entry ($raw) -> the default, and the startup line '
          'names the variable only', () {
        final t = TrustedProxies.parse(raw);
        expect(t.invalid, isTrue);
        expect(t.count, 2);
        expect(t.contains(InternetAddress('127.0.0.1')), isTrue);
        expect(t.describe(), [
          'TRUSTED_PROXIES is invalid, using the default',
          'trusted proxies: 2',
        ]);
        expect(t.describe().join('\n'), isNot(contains(raw)));
      });
    }
  });

  group('ClientAddressResolver', () {
    late List<String> logged;
    late ClientAddressResolver resolver;

    setUp(() {
      logged = [];
      resolver = ClientAddressResolver(
        TrustedProxies.parse(null),
        log: logged.add,
      );
    });

    Request request(String? peer, {List<String>? forwardedFor}) => Request(
      'POST',
      Uri.parse('http://localhost/orders'),
      headers: {'x-forwarded-for': ?forwardedFor},
      context: peerContext(peer),
    );

    String? addressOf(Request r) => resolver.addressOf(r)?.address;

    test('no proxy: the peer', () {
      expect(addressOf(request('203.0.113.7')), '203.0.113.7');
      expect(logged, isEmpty);
    });

    test('a trusted peer without X-Forwarded-For: the peer', () {
      expect(addressOf(request('127.0.0.1')), '127.0.0.1');
    });

    test('a trusted peer with X-Forwarded-For: 1.2.3.4 -> 1.2.3.4', () {
      expect(
        addressOf(request('127.0.0.1', forwardedFor: ['1.2.3.4'])),
        '1.2.3.4',
      );
      expect(addressOf(request('::1', forwardedFor: ['1.2.3.4'])), '1.2.3.4');
    });

    test('9.9.9.9, 1.2.3.4 -> the rightmost, 1.2.3.4 (nginx appends)', () {
      expect(
        addressOf(request('127.0.0.1', forwardedFor: ['9.9.9.9, 1.2.3.4'])),
        '1.2.3.4',
      );
      // Several header lines are joined first.
      expect(
        addressOf(request('127.0.0.1', forwardedFor: ['9.9.9.9', '1.2.3.4'])),
        '1.2.3.4',
      );
    });

    for (final garbage in ['nonsense', '1.2.3.4, ', '', '1.2.3.4:5678']) {
      test('a trusted peer with an unreadable rightmost entry '
          '(${garbage.isEmpty ? 'empty' : garbage}) -> the peer', () {
        expect(
          addressOf(request('127.0.0.1', forwardedFor: [garbage])),
          '127.0.0.1',
        );
      });
    }

    test('an untrusted peer with a forged header -> the peer; the line is '
        'printed once, without an address or the header', () {
      for (var i = 0; i < 3; i++) {
        expect(
          addressOf(request('198.51.100.9', forwardedFor: ['1.2.3.4'])),
          '198.51.100.9',
        );
      }
      expect(logged, [
        'X-Forwarded-For from an untrusted peer ignored; check '
            'TRUSTED_PROXIES',
      ]);
      expect(logged.single, isNot(contains('198.51.100.9')));
      expect(logged.single, isNot(contains('1.2.3.4')));
    });

    test('no peer (not from shelf_io): the shared "unknown" bucket, a '
        'forwarded header is ignored', () {
      expect(resolver.bucketKeyOf(request(null)), unknownClientKey);
      expect(
        resolver.bucketKeyOf(request(null, forwardedFor: ['1.2.3.4'])),
        unknownClientKey,
      );
      expect(logged, hasLength(1));
    });
  });

  group('clientBucketKey', () {
    String key(String a) => clientBucketKey(InternetAddress(a));

    test('IPv4: one bucket per address; the IPv4-mapped form is the same '
        'bucket', () {
      expect(key('1.2.3.4'), key('1.2.3.4'));
      expect(key('1.2.3.4'), isNot(key('1.2.3.5')));
      expect(key('::ffff:1.2.3.4'), key('1.2.3.4'));
    });

    test('two IPv6 addresses in one /56 (in different /64s) share a bucket, '
        'one in another /56 does not', () {
      // 2001:db8:0:ab00::/56 holds the /64s 2001:db8:0:ab00 .. ab ff.
      final a = key('2001:db8:0:ab00::1');
      final b = key('2001:db8:0:abff:1234::9');
      final c = key('2001:db8:0:ac00::1');
      expect(a, b);
      expect(a, isNot(c));
    });
  });
}
