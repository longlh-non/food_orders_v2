import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/clipboard/copy_text_logic.dart';

void main() {
  group('copyWithFallback', () {
    late List<String> apiCalls;
    late List<String> legacyCalls;

    setUp(() {
      apiCalls = [];
      legacyCalls = [];
    });

    Future<bool> run({
      required Future<bool> Function() api,
      required bool Function() legacy,
    }) => copyWithFallback(
      'note',
      clipboardApi: (text) {
        apiCalls.add(text);
        return api();
      },
      legacyCopy: (text) {
        legacyCalls.add(text);
        return legacy();
      },
    );

    test('the Clipboard API works: the legacy way is not tried', () async {
      final ok = await run(api: () async => true, legacy: () => true);
      expect(ok, isTrue);
      expect(apiCalls, ['note']);
      expect(legacyCalls, isEmpty);
    });

    test('the API says no: the legacy result counts', () async {
      expect(await run(api: () async => false, legacy: () => true), isTrue);
      expect(legacyCalls, ['note']);
      expect(await run(api: () async => false, legacy: () => false), isFalse);
    });

    test('the API throws: the legacy way is tried', () async {
      final ok = await run(
        api: () async => throw StateError('no clipboard'),
        legacy: () => true,
      );
      expect(ok, isTrue);
      expect(legacyCalls, ['note']);
    });

    test('the API says no and legacy throws: false', () async {
      final ok = await run(
        api: () async => false,
        legacy: () => throw StateError('no document'),
      );
      expect(ok, isFalse);
      expect(legacyCalls, ['note']);
    });

    test('both fail: false, nothing escapes', () async {
      final ok = await run(
        api: () async => throw StateError('no clipboard'),
        legacy: () => throw StateError('no document'),
      );
      expect(ok, isFalse);
    });
  });
}
