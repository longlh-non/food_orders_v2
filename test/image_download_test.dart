import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/download/image_download.dart';

void main() {
  test('on the VM (flutter test), downloads are never possible', () {
    expect(canSaveImage, isFalse);
  });

  test('on the VM, saveImageFile always fails without throwing', () async {
    expect(
      await saveImageFile('/api/images/qr-shop.png', 'qr-shop.png'),
      isFalse,
    );
  });
}
