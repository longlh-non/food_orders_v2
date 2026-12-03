import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/download/image_download_logic.dart';

const _url = '/api/images/qr-shop.png';
const _name = 'qr-shop.png';
final _bytes = [1, 2, 3, 4];

void main() {
  test(
    'success: returns true and hands the exact bytes and name to save',
    () async {
      List<int>? savedBytes;
      String? savedName;
      String? savedMime;
      final ok = await downloadImage(
        _url,
        _name,
        fetch: (url) async {
          expect(url, _url);
          return (bytes: _bytes, contentType: 'image/png');
        },
        save: (bytes, name, mime) {
          savedBytes = bytes;
          savedName = name;
          savedMime = mime;
        },
      );
      expect(ok, isTrue);
      expect(savedBytes, _bytes);
      expect(savedName, _name);
      expect(savedMime, 'image/png');
    },
  );

  test('a content-type with a charset parameter is normalised', () async {
    String? savedMime;
    await downloadImage(
      _url,
      _name,
      fetch: (_) async =>
          (bytes: _bytes, contentType: 'IMAGE/PNG; charset=binary'),
      save: (_, _, mime) => savedMime = mime,
    );
    expect(savedMime, 'image/png');
  });

  test(
    'a missing/non-image content-type falls back to the file extension',
    () async {
      String? savedMime;
      await downloadImage(
        _url,
        _name,
        fetch: (_) async => (bytes: _bytes, contentType: null),
        save: (_, _, mime) => savedMime = mime,
      );
      expect(savedMime, 'image/png');

      savedMime = null;
      await downloadImage(
        _url,
        _name,
        fetch: (_) async =>
            (bytes: _bytes, contentType: 'application/octet-stream'),
        save: (_, _, mime) => savedMime = mime,
      );
      expect(savedMime, 'image/png');
    },
  );

  test(
    'a fileName with an unrecognised extension is refused before any fetch',
    () async {
      var fetched = false;
      var saved = false;
      final ok = await downloadImage(
        _url,
        'mystery.bin',
        fetch: (_) async {
          fetched = true;
          return (bytes: _bytes, contentType: 'image/png');
        },
        save: (_, _, _) => saved = true,
      );
      expect(ok, isFalse);
      expect(fetched, isFalse);
      expect(saved, isFalse);
    },
  );

  test('a declared content-type outside the three the server ever sends is '
      'not trusted, even if it looks like an image type (e.g. SVG can '
      'embed a script): falls back to the extension instead', () async {
    String? savedMime;
    await downloadImage(
      _url,
      _name,
      fetch: (_) async => (bytes: _bytes, contentType: 'image/svg+xml'),
      save: (_, _, mime) => savedMime = mime,
    );
    expect(savedMime, 'image/png'); // from the .png extension, not svg
  });

  test('a non-same-origin URL is refused before any fetch', () async {
    var fetched = false;
    var saved = false;
    final ok = await downloadImage(
      'https://other.example/x.png',
      _name,
      fetch: (_) async {
        fetched = true;
        return (bytes: _bytes, contentType: 'image/png');
      },
      save: (_, _, _) => saved = true,
    );
    expect(ok, isFalse);
    expect(fetched, isFalse);
    expect(saved, isFalse);
  });

  // The real default fetcher (a plain same-origin GET) turns both a
  // non-200 status and an empty body into `null`, same as a network
  // failure; [downloadImage] itself just reacts to that `null`, so both
  // scenarios are exercised the same way through a fake fetch here.
  for (final label in ['non-200', 'an empty body']) {
    test('$label -> false, nothing saved', () async {
      var saved = false;
      final ok = await downloadImage(
        _url,
        _name,
        fetch: (_) async => null,
        save: (_, _, _) => saved = true,
      );
      expect(ok, isFalse);
      expect(saved, isFalse);
    });
  }

  test('a thrown fetch error -> false, never throws, nothing saved', () async {
    var saved = false;
    final ok = await downloadImage(
      _url,
      _name,
      fetch: (_) => throw Exception('network down'),
      save: (_, _, _) => saved = true,
    );
    expect(ok, isFalse);
    expect(saved, isFalse);
  });

  test('a throwing save -> false, never throws', () async {
    final ok = await downloadImage(
      _url,
      _name,
      fetch: (_) async => (bytes: _bytes, contentType: 'image/png'),
      save: (_, _, _) => throw Exception('DOM blew up'),
    );
    expect(ok, isFalse);
  });
}
