import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/download/image_download_rules.dart';

void main() {
  group('isSameOriginImagePath', () {
    test('a same-origin /api/images/<file> path is accepted', () {
      expect(isSameOriginImagePath('/api/images/xoi.png'), isTrue);
      expect(isSameOriginImagePath('/api/images/qr-shop.webp'), isTrue);
      expect(isSameOriginImagePath('/api/images/a.jpeg'), isTrue);
    });

    for (final bad in [
      'https://other.example/x.png',
      '//other.example/x.png',
      'javascript:alert(1)',
      'data:image/png;base64,abcd',
      '/api/images/../../etc/passwd',
      '/api/images/a.gif',
      '/api/images/A.png', // uppercase refused, like menuImageName
      '/images/x.png', // missing the /api prefix
      'api/images/x.png', // not rooted
      '/api/images/x.png\n', // a trailing newline is not the true end
      '',
    ]) {
      test('"$bad" is refused', () {
        expect(isSameOriginImagePath(bad), isFalse, reason: bad);
      });
    }
  });

  group('mimeForFileName', () {
    test('known picture extensions map to the right image type', () {
      expect(mimeForFileName('a.png'), 'image/png');
      expect(mimeForFileName('a.jpg'), 'image/jpeg');
      expect(mimeForFileName('a.jpeg'), 'image/jpeg');
      expect(mimeForFileName('a.webp'), 'image/webp');
      // Case-insensitive on the extension.
      expect(mimeForFileName('a.PNG'), 'image/png');
    });

    for (final bad in ['a.gif', 'a.svg', 'a.txt', 'a', 'noextension']) {
      test('"$bad" -> null (refused)', () {
        expect(mimeForFileName(bad), isNull, reason: bad);
      });
    }
  });
}
