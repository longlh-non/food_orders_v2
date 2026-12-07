import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/customer/download/image_download_logic.dart';
import 'package:food_orders/customer/download/image_save_logic.dart';

const _url = '/api/images/qr-shop.png';
const _name = 'qr-shop.png';
final _bytes = [1, 2, 3, 4];
final CheckedImage _image = (
  bytes: _bytes,
  fileName: _name,
  mimeType: 'image/png',
);

void main() {
  group('fetchCheckedImage', () {
    Future<CheckedImage?> run(
      String url,
      String name,
      List<String> fetched, {
      FetchedImage? reply,
    }) => fetchCheckedImage(
      url,
      name,
      fetch: (u) async {
        fetched.add(u);
        return reply ?? (bytes: _bytes, contentType: 'image/png');
      },
    );

    test(
      'refuses bad addresses and mismatched names without fetching',
      () async {
        final fetched = <String>[];
        for (final bad in [
          'https://evil.example/api/images/qr-shop.png',
          '//evil.example/api/images/qr-shop.png',
          'data:image/png;base64,AAAA',
          'javascript:alert(1)',
          '/api/orders',
          '/api/images/../qr-shop.png',
        ]) {
          expect(await run(bad, _name, fetched), isNull, reason: bad);
        }
        expect(await run(_url, 'other.png', fetched), isNull);
        expect(await run(_url, 'qr-shop.jpg', fetched), isNull);
        expect(fetched, isEmpty);
      },
    );

    test('fetches only the url and returns the bytes unchanged', () async {
      final fetched = <String>[];
      final image = await run(_url, _name, fetched);
      expect(fetched, [_url]);
      expect(image!.bytes, _bytes);
      expect(image.fileName, _name);
      expect(image.mimeType, 'image/png');
    });

    test('trusts the server type only when it is png, jpeg or webp', () async {
      final f = <String>[];
      final ok = await run(
        _url,
        _name,
        f,
        reply: (bytes: _bytes, contentType: 'image/webp; charset=x'),
      );
      expect(ok!.mimeType, 'image/webp');
      final svg = await run(
        _url,
        _name,
        f,
        reply: (bytes: _bytes, contentType: 'image/svg+xml'),
      );
      expect(svg!.mimeType, 'image/png');
    });

    test('null, empty-failure and thrown fetches give null', () async {
      expect(
        await fetchCheckedImage(_url, _name, fetch: (_) async => null),
        isNull,
      );
      expect(
        await fetchCheckedImage(_url, _name, fetch: (_) => throw Exception()),
        isNull,
      );
    });
  });

  group('saveCheckedImage', () {
    late List<String> calls;
    late List<CheckedImage> seen;

    setUp(() {
      calls = [];
      seen = [];
    });

    Future<SaveOutcome> run({
      bool Function(CheckedImage)? canShare,
      Future<void> Function(CheckedImage)? share,
      bool Function(CheckedImage)? download,
    }) => saveCheckedImage(
      _image,
      canShareFiles: (i) {
        calls.add('can');
        return canShare == null ? true : canShare(i);
      },
      shareFiles: (i) {
        calls.add('share');
        seen.add(i);
        return share == null ? Future.value() : share(i);
      },
      download: (i) {
        calls.add('download');
        seen.add(i);
        return download == null ? true : download(i);
      },
    );

    test('shares the same image, no download', () async {
      expect(await run(), SaveOutcome.shared);
      expect(calls, ['can', 'share']);
      expect(seen.single, same(_image));
    });

    test('shareFiles runs before the returned future is awaited', () {
      final future = run();
      expect(calls, ['can', 'share']);
      return future;
    });

    test('cancelled: no download', () async {
      expect(
        await run(share: (_) async => throw const ShareCancelled()),
        SaveOutcome.cancelled,
      );
      expect(calls, isNot(contains('download')));
    });

    test('any other share error falls back to download', () async {
      expect(
        await run(share: (_) async => throw StateError('NotAllowed')),
        SaveOutcome.downloaded,
      );
      expect(calls, ['can', 'share', 'download']);
      expect(seen.last, same(_image));
    });

    test('a share that throws synchronously falls back too', () async {
      expect(
        await run(share: (_) => throw StateError('x')),
        SaveOutcome.downloaded,
      );
    });

    test('cannot share, or canShare throws: download', () async {
      expect(await run(canShare: (_) => false), SaveOutcome.downloaded);
      expect(calls, ['can', 'download']);
      calls.clear();
      expect(
        await run(canShare: (_) => throw StateError('x')),
        SaveOutcome.downloaded,
      );
      expect(calls, ['can', 'download']);
    });

    test('download false or throwing: failed, never throws', () async {
      expect(
        await run(canShare: (_) => false, download: (_) => false),
        SaveOutcome.failed,
      );
      expect(
        await run(
          canShare: (_) => false,
          download: (_) => throw StateError('x'),
        ),
        SaveOutcome.failed,
      );
    });
  });

  group('ImageSaver', () {
    late List<String> fetched;
    late int shares;
    late bool fetchFails;

    setUp(() {
      fetched = [];
      shares = 0;
      fetchFails = false;
    });

    ImageSaver make() => ImageSaver(
      canShareFiles: (_) => true,
      shareFiles: (_) async => shares++,
      download: (_) => true,
      fetch: (u) async {
        fetched.add(u);
        return fetchFails ? null : (bytes: _bytes, contentType: 'image/png');
      },
    );

    test(
      'prepared then saved: one fetch, share starts synchronously',
      () async {
        final s = make();
        await s.prepareImage(_url, _name);
        final future = s.saveImage(_url, _name);
        expect(shares, 1);
        expect(await future, SaveOutcome.shared);
        expect(fetched, [_url]);
      },
    );

    test('saved without prepare fetches', () async {
      final s = make();
      expect(await s.saveImage(_url, _name), SaveOutcome.shared);
      expect(fetched, [_url]);
    });

    test('a different url or name fetches again', () async {
      final s = make();
      await s.prepareImage(_url, _name);
      await s.saveImage('/api/images/other.png', 'other.png');
      expect(fetched, [_url, '/api/images/other.png']);
      // The old pair was replaced, so it fetches again.
      await s.saveImage(_url, _name);
      expect(fetched.length, 3);
    });

    test('a failed prepare is not cached', () async {
      final s = make();
      fetchFails = true;
      await s.prepareImage(_url, _name);
      expect(await s.saveImage(_url, _name), SaveOutcome.failed);
      fetchFails = false;
      expect(await s.saveImage(_url, _name), SaveOutcome.shared);
      expect(fetched.length, 3);
    });

    test(
      'latest request wins: a slow older prepare cannot replace it',
      () async {
        final slowA = Completer<FetchedImage?>();
        final urlA = '/api/images/a.png';
        final urlB = '/api/images/b.png';
        final calls = <String>[];
        final s = ImageSaver(
          canShareFiles: (_) => true,
          shareFiles: (i) async => calls.add(i.fileName),
          download: (_) => true,
          fetch: (u) {
            calls.add('fetch $u');
            if (u == urlA) return slowA.future;
            return Future.value((bytes: _bytes, contentType: 'image/png'));
          },
        );
        final a = s.prepareImage(urlA, 'a.png');
        await s.prepareImage(urlB, 'b.png');
        slowA.complete((bytes: _bytes, contentType: 'image/png'));
        await a;
        calls.clear();
        // B is still the cached picture: sharing it needs no fetch.
        final future = s.saveImage(urlB, 'b.png');
        expect(calls, ['b.png']);
        await future;
        // A was not stored, so it fetches again.
        await s.saveImage(urlA, 'a.png');
        expect(calls, contains('fetch $urlA'));
      },
    );

    test('a save while the same prepare runs reuses its fetch', () async {
      final gate = Completer<FetchedImage?>();
      var fetches = 0;
      final s = ImageSaver(
        canShareFiles: (_) => true,
        shareFiles: (_) async => shares++,
        download: (_) => true,
        fetch: (_) {
          fetches++;
          return gate.future;
        },
      );
      final prep = s.prepareImage(_url, _name);
      final save = s.saveImage(_url, _name);
      gate.complete((bytes: _bytes, contentType: 'image/png'));
      await prep;
      expect(await save, SaveOutcome.shared);
      expect(fetches, 1);
      expect(shares, 1);
    });
  });
}
