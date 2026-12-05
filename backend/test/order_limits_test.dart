// The in-memory address table and global ceiling behind the `POST /orders`
// limits (order-abuse-limits-backend, decisions PS-13 and PS-23), as units.
import 'package:food_orders_backend/order_limits.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 5, 8, 0);
  const window = Duration(minutes: 10);

  group('ClientTable (cap 3)', () {
    late Set<String> unpaid;
    late ClientTable table;

    setUp(() {
      unpaid = {};
      table = ClientTable(
        maxEntries: 3,
        window: window,
        stillUnpaid: unpaid.contains,
      );
    });

    void fill(DateTime at) {
      for (final k in ['a', 'b', 'c']) {
        table.bucketFor(k, at).countAttempt(at);
      }
    }

    test('an entry inside its window is never evicted: when full of live '
        'entries, new addresses share the overflow bucket', () {
      fill(t0);
      final later = t0.add(const Duration(minutes: 9, seconds: 59));
      final d = table.bucketFor('d', later);
      final e = table.bucketFor('e', later);
      expect(d, same(table.overflow));
      expect(e, same(table.overflow));
      expect(table.length, 3);
      for (final k in ['a', 'b', 'c']) {
        expect(table.tracks(k), isTrue);
      }
      // The overflow bucket shares one count, with the normal limit.
      d.countAttempt(later);
      e.countAttempt(later);
      expect(table.overflow.attemptsIn(window, later), 2);
      expect(table.overflow.waitFor(2, window, later), isNotNull);
    });

    test('an entry with no attempt in the window is dropped to make room; '
        'memory stays at the cap', () {
      fill(t0);
      // Keep b and c busy; a goes stale.
      final t5 = t0.add(const Duration(minutes: 5));
      table.bucketFor('b', t5).countAttempt(t5);
      table.bucketFor('c', t5).countAttempt(t5);
      final t10 = t0.add(window);
      final d = table.bucketFor('d', t10);
      expect(d, isNot(same(table.overflow)));
      expect(table.tracks('a'), isFalse);
      // d joins the table on its first counted attempt.
      expect(table.tracks('d'), isFalse);
      d.countAttempt(t10);
      expect(table.tracks('d'), isTrue);
      expect(table.length, 3);
      // Nothing else is stale yet.
      expect(table.bucketFor('e', t10), same(table.overflow));
      expect(table.length, 3);
    });

    test('an address with a counted unpaid static order is not dropped, '
        'until that order leaves awaiting_payment', () {
      fill(t0);
      // a is the oldest entry; b and c have newer activity.
      table.bucketFor('a', t0).addStaticOrder('s1');
      unpaid.add('s1');
      final t1 = t0.add(const Duration(minutes: 1));
      table.bucketFor('b', t1).countAttempt(t1);
      table.bucketFor('c', t1).countAttempt(t1);
      final t20 = t0.add(const Duration(minutes: 20));
      // a is pinned; b (the next oldest, stale) goes instead.
      table.bucketFor('d', t20).countAttempt(t20);
      expect(table.tracks('d'), isTrue);
      expect(table.tracks('a'), isTrue);
      expect(table.tracks('b'), isFalse);

      unpaid.remove('s1'); // e.g. staff confirmed it
      table.bucketFor('e', t20).countAttempt(t20);
      expect(table.tracks('e'), isTrue);
      expect(table.tracks('a'), isFalse);
      expect(table.tracks('c'), isTrue);
    });

    test('an address with an open customer stream is not dropped', () {
      final streams = ClientTable(
        maxEntries: 3,
        window: window,
        stillUnpaid: unpaid.contains,
        now: () => t0,
      );
      for (final k in ['a', 'b', 'c']) {
        final bucket = streams.bucketFor(k, t0)..streamOpened();
        // Taking a stream slot is real activity: the address joins.
        expect(streams.tracks(k), isTrue);
        expect(bucket.openStreams, 1);
      }
      final t20 = t0.add(const Duration(minutes: 20));
      expect(streams.bucketFor('d', t20), same(streams.overflow));
      expect(streams.length, 3);
      // Once a stream closes, its stale entry can go.
      streams.bucketFor('b', t20).streamClosed();
      streams.bucketFor('d', t20).countAttempt(t20);
      expect(streams.tracks('d'), isTrue);
      expect(streams.tracks('b'), isFalse);
    });

    test('requests refused with 429 take no entry and refresh none: a new '
        'legitimate address still gets its own entry', () {
      // A refused request only looks its bucket up; it counts nothing.
      for (final k in ['r1', 'r2', 'r3', 'r4', 'r5']) {
        table.bucketFor(k, t0);
      }
      expect(table.length, 0);
      final legit = table.bucketFor('legit', t0)..countAttempt(t0);
      expect(legit, isNot(same(table.overflow)));
      expect(table.tracks('legit'), isTrue);
      expect(table.length, 1);

      // Refusals of tracked addresses don't keep them alive either.
      fill(t0);
      final t15 = t0.add(const Duration(minutes: 15));
      for (final k in ['a', 'b', 'c']) {
        table.bucketFor(k, t15); // refused: looked up, not counted
      }
      final fresh = table.bucketFor('fresh', t15)..countAttempt(t15);
      expect(fresh, isNot(same(table.overflow)));
      expect(table.tracks('fresh'), isTrue);
      expect(table.length, 3);
    });

    test('the overflow bucket never joins the table', () {
      final injected = DateTime.utc(2001);
      final t = ClientTable(
        maxEntries: 0,
        window: window,
        stillUnpaid: unpaid.contains,
        now: () => injected,
      );
      expect(t.bucketFor('x', t0), same(t.overflow));
      // Not a table entry, so activity never adds it.
      t.overflow.countAttempt(t0);
      expect(t.length, 0);
    });
  });

  group('ClientBucket rate window', () {
    test('sliding: the wait is until the oldest attempt leaves the window', () {
      final table = ClientTable(
        maxEntries: 10,
        window: window,
        stillUnpaid: (_) => false,
      );
      final b = table.bucketFor('x', t0);
      b.countAttempt(t0);
      final t3 = t0.add(const Duration(minutes: 3));
      b.countAttempt(t3);
      expect(b.waitFor(3, window, t3), isNull);
      expect(b.waitFor(2, window, t3), const Duration(minutes: 7));
      expect(b.waitFor(2, window, t0.add(window)), isNull);
    });

    test(
      'uncountAttempt takes back exactly the attempt counted at that time',
      () {
        final table = ClientTable(
          maxEntries: 10,
          window: window,
          stillUnpaid: (_) => false,
        );
        final b = table.bucketFor('x', t0);
        final t1 = t0.add(const Duration(seconds: 1));
        b
          ..countAttempt(t0)
          ..countAttempt(t1);
        b.uncountAttempt(t0);
        expect(b.attemptsIn(window, t1), 1);
        expect(b.waitFor(1, window, t1), const Duration(minutes: 10));
        // Nothing left at that time: does nothing.
        b.uncountAttempt(t0);
        expect(b.attemptsIn(window, t1), 1);
        b.uncountAttempt(t1);
        expect(b.attemptsIn(window, t1), 0);
      },
    );
  });

  group('OrderCeiling (limit 2)', () {
    late List<String> logged;
    late OrderCeiling ceiling;

    setUp(() {
      logged = [];
      ceiling = OrderCeiling(
        limit: 2,
        window: window,
        inFlightWait: const Duration(seconds: 10),
        log: logged.add,
      );
    });

    test('reservations count with stored orders; release gives the slot '
        'back exactly once', () {
      expect(ceiling.refusal(t0), isNull);
      final a = ceiling.reserve();
      expect(ceiling.refusal(t0), isNull);
      final b = ceiling.reserve();
      expect(ceiling.refusal(t0), const Duration(seconds: 10));
      a.release();
      a.release();
      expect(ceiling.inFlight, 1);
      expect(ceiling.refusal(t0), isNull);
      b.commit(t0);
      b.release(); // after commit: nothing
      expect(ceiling.inFlight, 0);
      expect(ceiling.storedIn(t0), 1);
    });

    test('a stored order keeps its slot for the window', () {
      ceiling.reserve().commit(t0);
      ceiling.reserve().commit(t0.add(const Duration(minutes: 4)));
      final t5 = t0.add(const Duration(minutes: 5));
      expect(ceiling.refusal(t5), const Duration(minutes: 5));
      expect(ceiling.refusal(t0.add(window)), isNull);
    });

    test(
      'the second check refuses when the stored orders fill the ceiling',
      () {
        final slot = ceiling.reserve();
        expect(slot.recheck(t0), isNull);
        slot.commit(t0);
        ceiling.reserve().commit(t0);
        // A slot taken earlier (the first check passed then) is refused now.
        final late = OrderCeiling(
          limit: 1,
          window: window,
          inFlightWait: const Duration(seconds: 10),
          log: logged.add,
        );
        final first = late.reserve();
        final second = late.reserve(); // two reservations of one place
        first.commit(t0);
        expect(second.recheck(t0), isNotNull);
        second.release();
        expect(late.inFlight, 0);
      },
    );

    test('the log line is printed once per window, with no count', () {
      ceiling.reserve().commit(t0);
      ceiling.reserve().commit(t0);
      for (var i = 0; i < 5; i++) {
        expect(ceiling.refusal(t0.add(Duration(minutes: i))), isNotNull);
      }
      expect(logged, ['global order ceiling reached']);
      // A new window: the orders above left it; fill it again.
      final t11 = t0.add(const Duration(minutes: 11));
      ceiling.reserve().commit(t11);
      ceiling.reserve().commit(t11);
      expect(ceiling.refusal(t11), isNotNull);
      expect(logged, [
        'global order ceiling reached',
        'global order ceiling reached',
      ]);
    });
  });

  test('retryAfterSeconds: whole seconds, rounded up, at least 1', () {
    expect(retryAfterSeconds(Duration.zero), '1');
    expect(retryAfterSeconds(const Duration(milliseconds: 1)), '1');
    expect(retryAfterSeconds(const Duration(milliseconds: 1001)), '2');
    expect(retryAfterSeconds(const Duration(minutes: 10)), '600');
  });
}
