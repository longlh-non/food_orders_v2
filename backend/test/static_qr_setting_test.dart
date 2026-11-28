import 'dart:io';

import 'package:food_orders_backend/images_api.dart';
import 'package:food_orders_backend/shop_settings.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('static_qr_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  ShopSettings settings(String? value) =>
      ShopSettings({'STATIC_QR_IMAGE': value});

  void put(String name, [int bytes = 10]) =>
      File('${dir.path}/$name').writeAsBytesSync(List.filled(bytes, 1));

  group('valid names with the file present', () {
    for (final name in ['qr-thanh-toan.png', 'a.webp', 'qr2.jpeg', 'q.jpg']) {
      test(name, () {
        put(name);
        final s = settings(name);
        expect(s.staticQrImage, name);
        expect(s.staticQrEnabled(dir), isTrue);
      });
    }
  });

  group('invalid names are disabled without throwing', () {
    final invalid = {
      'capitals': 'QR.png',
      'slash': 'a/b.png',
      'dotdot': '../qr.png',
      'space inside': 'qr code.png',
      'percent': 'qr%20.png',
      'no extension': 'qr',
      'gif': 'qr.gif',
      'svg': 'qr.svg',
      'too long': '${'a' * 65}.png',
      'control char': 'qr\n.png',
      'tab inside': 'q\tr.png',
    };
    invalid.forEach((label, value) {
      test(label, () {
        final s = settings(value);
        expect(s.staticQrImage, isNull);
        expect(s.staticQrEnabled(dir), isFalse);
      });
    });

    test('64 characters plus extension is still valid', () {
      final name = '${'a' * 64}.png';
      put(name);
      expect(settings(name).staticQrEnabled(dir), isTrue);
    });
  });

  group('unset, empty, trimmed', () {
    test('not set', () {
      expect(ShopSettings({}).staticQrEnabled(dir), isFalse);
      expect(ShopSettings({}).staticQrImage, isNull);
    });
    test('empty and whitespace only', () {
      expect(settings('').staticQrImage, isNull);
      expect(settings('   ').staticQrImage, isNull);
      expect(settings(' \n ').staticQrEnabled(dir), isFalse);
    });
    test('spaces around the value are ignored', () {
      put('qr.png');
      final s = settings('  qr.png \n');
      expect(s.staticQrImage, 'qr.png');
      expect(s.staticQrEnabled(dir), isTrue);
    });
  });

  group('the file on disk', () {
    test('missing, then created: enabled on the next ask', () {
      final s = settings('qr.png');
      expect(s.staticQrEnabled(dir), isFalse);
      put('qr.png');
      expect(s.staticQrEnabled(dir), isTrue);
      File('${dir.path}/qr.png').deleteSync();
      expect(s.staticQrEnabled(dir), isFalse);
    });

    test('missing images folder is disabled, not an error', () {
      final gone = Directory('${dir.path}/nope');
      expect(settings('qr.png').staticQrEnabled(gone), isFalse);
    });

    test('a folder with that name is disabled', () {
      Directory('${dir.path}/qr.png').createSync();
      expect(settings('qr.png').staticQrEnabled(dir), isFalse);
    });

    test('a symbolic link with that name is disabled', () {
      put('real.png');
      Link('${dir.path}/qr.png').createSync('${dir.path}/real.png');
      expect(settings('qr.png').staticQrEnabled(dir), isFalse);
    });

    test('a file over 1 MiB is disabled, exactly 1 MiB is enabled', () {
      put('qr.png', maxImageBytes + 1);
      expect(settings('qr.png').staticQrEnabled(dir), isFalse);
      put('qr.png', maxImageBytes);
      expect(settings('qr.png').staticQrEnabled(dir), isTrue);
    });
  });

  test('works with every BANK_* and SHOP_* value unset', () {
    put('qr.png');
    final s = settings('qr.png');
    expect(s.transferEnabled, isFalse);
    expect(s.reportEnabled, isFalse);
    expect(s.staticQrEnabled(dir), isTrue);
  });

  test('describe() is unchanged by the new setting', () {
    final s = settings('qr.png');
    expect(s.describe(), isNot(contains('STATIC_QR_IMAGE')));
    expect(s.describe().split('\n'), hasLength(2));
  });

  group('startup line', () {
    test('enabled', () {
      put('qr-secret-name.png');
      final line = settings('qr-secret-name.png').describeStaticQr(dir);
      expect(line, 'static QR transfer: enabled');
      expect(line, isNot(contains('qr-secret-name')));
      expect(line, isNot(contains(dir.path)));
    });

    test('disabled (invalid, missing file, unset)', () {
      const expected =
          'static QR transfer: disabled (missing or invalid: STATIC_QR_IMAGE)';
      for (final v in ['Bad Name.PNG', 'qr-secret-name.png', null]) {
        final line = settings(v).describeStaticQr(dir);
        expect(line, expected);
        if (v != null) expect(line, isNot(contains(v)));
        expect(line, isNot(contains(dir.path)));
      }
    });
  });
}
