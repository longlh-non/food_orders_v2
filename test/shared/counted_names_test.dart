import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/shared/counted_names.dart';

void main() {
  test('groups repeats in order of first appearance', () {
    expect(countedNames(const []), isEmpty);
    expect(countedNames(['a']), ['a']);
    expect(countedNames(['a', 'a']), ['a x2']);
    expect(countedNames(['b', 'a', 'b', 'c', 'b']), ['b x3', 'a', 'c']);
  });

  test('"each" goes on repeated names only', () {
    expect(countedNames(['a', 'a', 'b'], each: 'mỗi phần'), [
      'a x2 (mỗi phần)',
      'b',
    ]);
  });
}
