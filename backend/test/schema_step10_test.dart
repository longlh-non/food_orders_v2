import 'package:food_orders_backend/database.dart';
import 'package:food_orders_backend/mock_orders_db.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const _oldTable = '''
  CREATE TABLE orders (
    id             TEXT PRIMARY KEY,
    customer_name  TEXT NOT NULL,
    status         TEXT NOT NULL,
    placed_at      TEXT NOT NULL,
    items_json     TEXT NOT NULL,
    payment_method TEXT
      CHECK (payment_method IS NULL OR payment_method IN ('cash', 'bank_transfer')),
    payment_due_at TEXT
  )
''';

/// What a server left behind after step 9: the `orders` table as step 7 made
/// it (old CHECK), at the given [version].
Database _before(int version) {
  final db = openDatabase(':memory:');
  db.execute('DROP TABLE orders');
  // Also undo step 11's table, so it can run again.
  db.execute('DROP TABLE staff_sessions');
  // Also undo step 12's table, so it can run again.
  db.execute('DROP TABLE order_status_log');
  db.execute('DROP TABLE menu_name_translations'); // and step 15's
  db.execute(_oldTable);
  db.userVersion = version;
  return db;
}

const _rows = [
  // id, status, method, due
  ('r1', 'preparing', 'cash', null),
  ('r2', 'awaiting_payment', 'bank_transfer', '2026-11-19T08:05:00.000Z'),
  ('r3', 'cancelled', 'bank_transfer', '2026-11-19T08:05:00.000Z'),
  ('r4', 'finished', 'cash', null),
  ('r5', 'cancelled', 'cash', null),
  ('r6', 'finished', null, null),
  ('r7', 'preparing', 'bank_transfer', null),
];

void _insertAll(Database db) {
  // Inserted in a scrambled id order so rowid order differs from id order.
  for (final (id, status, method, due) in _rows.reversed) {
    db.execute(
      'INSERT INTO orders (id, customer_name, status, placed_at, items_json, '
      'payment_method, payment_due_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        'N-$id',
        status,
        '2026-11-0${id.substring(1)}T10:00:00',
        '[{"a":1}]',
        method,
        due,
      ],
    );
  }
}

void main() {
  group('schema step 10: orders accepts bank_transfer_static', () {
    test('keeps every row, in rowid order, with every column', () {
      final db = _before(9);
      addTearDown(db.close);
      _insertAll(db);
      final before = db.select('SELECT rowid, * FROM orders ORDER BY rowid');

      migrate(db);

      expect(db.userVersion, 15);
      final after = db.select('SELECT rowid, * FROM orders ORDER BY rowid');
      expect(after.length, _rows.length);
      expect(after.map((r) => r['id']), _rows.reversed.map((r) => r.$1));
      for (var i = 0; i < before.length; i++) {
        for (final col in [
          'rowid',
          'id',
          'customer_name',
          'status',
          'placed_at',
          'items_json',
          'payment_method',
          'payment_due_at',
        ]) {
          expect(after[i][col], before[i][col], reason: 'row $i column $col');
        }
      }
      // Same column names and order as before, plus step 13's
      // `customer_key_hash` and step 14's `payment_finished_at` at the end
      // (NULL for every old row).
      expect(db.select('SELECT * FROM orders').columnNames, [
        'id',
        'customer_name',
        'status',
        'placed_at',
        'items_json',
        'payment_method',
        'payment_due_at',
        'customer_key_hash',
        'payment_finished_at',
      ]);
      expect(
        db
            .select('SELECT customer_key_hash FROM orders')
            .map((r) => r['customer_key_hash']),
        everyElement(isNull),
      );
    });

    test('the new method can be stored; a bad value is still refused', () {
      final db = _before(9);
      addTearDown(db.close);
      migrate(db);
      void insert(String id, Object? method) => db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, items_json, '
        "payment_method) VALUES (?, 'n', 'awaiting_payment', '2026-11-01', '[]', ?)",
        [id, method],
      );
      insert('s', 'bank_transfer_static');
      insert('c', 'cash');
      insert('b', 'bank_transfer');
      insert('n', null);
      expect(() => insert('x', 'card'), throwsA(isA<SqliteException>()));
      expect(() => insert('y', 'Cash'), throwsA(isA<SqliteException>()));
      // The primary key still refuses a duplicate id.
      expect(() => insert('s', 'cash'), throwsA(isA<SqliteException>()));
      expect(db.select('SELECT COUNT(*) AS n FROM orders').first['n'], 4);
    });

    test('a second open does nothing', () {
      final db = _before(9);
      addTearDown(db.close);
      _insertAll(db);
      migrate(db);
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, items_json, '
        "payment_method) VALUES ('z', 'n', 'awaiting_payment', '2026-11-01', "
        "'[]', 'bank_transfer_static')",
      );
      final before = db.select('SELECT rowid, * FROM orders ORDER BY rowid');
      migrate(db);
      expect(db.userVersion, 15);
      final after = db.select('SELECT rowid, * FROM orders ORDER BY rowid');
      expect(after.length, before.length);
      expect(after.last['payment_method'], 'bank_transfer_static');
    });

    test('a failure in the middle leaves version 9 and the old table', () {
      final db = _before(9);
      addTearDown(db.close);
      _insertAll(db);
      // A child row that points at an order makes `DROP TABLE orders` fail,
      // after the rows were already copied into the new table.
      db.execute('PRAGMA foreign_keys = ON');
      db.execute('CREATE TABLE child (oid TEXT REFERENCES orders(id))');
      db.execute("INSERT INTO child VALUES ('r1')");

      expect(() => migrate(db), throwsA(isA<SqliteException>()));

      expect(db.userVersion, 9);
      final tables = db
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((r) => r['name'])
          .toSet();
      expect(tables, isNot(contains('orders_new')));
      expect(tables, contains('orders'));
      expect(db.select('SELECT COUNT(*) AS n FROM orders').first['n'], 7);
      // Still the old table: the new method is refused.
      expect(
        () => db.execute(
          'INSERT INTO orders (id, customer_name, status, placed_at, '
          "items_json, payment_method) VALUES ('q', 'n', 'awaiting_payment', "
          "'2026-11-01', '[]', 'bank_transfer_static')",
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('a database at version 8 goes 8 -> 9 -> 10 in one open', () {
      final db = _before(8);
      addTearDown(db.close);
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, items_json, '
        "payment_method, payment_due_at) VALUES "
        "('a', 'n', 'delivered', '2026-11-01', '[]', 'cash', NULL), "
        "('b', 'n', 'ready', '2026-11-02', '[]', 'bank_transfer', "
        "'2026-11-02T08:00:00.000Z')",
      );

      migrate(db);

      expect(db.userVersion, 15);
      final rows = db.select('SELECT * FROM orders ORDER BY rowid');
      expect(rows.map((r) => r['status']), ['finished', 'preparing']);
      expect(rows.map((r) => r['payment_method']), ['cash', 'bank_transfer']);
      expect(rows[1]['payment_due_at'], '2026-11-02T08:00:00.000Z');
      db.execute(
        'INSERT INTO orders (id, customer_name, status, placed_at, items_json, '
        "payment_method) VALUES ('c', 'n', 'awaiting_payment', '2026-11-03', "
        "'[]', 'bank_transfer_static')",
      );
    });

    test('the mock-order seeding still works on a migrated database', () {
      final db = _before(9);
      addTearDown(db.close);
      _insertAll(db);
      migrate(db);
      final added = seedMockOrders(db, [
        {
          'id': 'mock-1',
          'customerName': 'Mock',
          'status': 'finished',
          'placedAt': '2026-10-01T10:00:00',
          'items': [
            {'name': 'x', 'quantity': 1, 'price': 1000},
          ],
          'paymentMethod': 'bank_transfer',
          'paymentDueAt': null,
        },
      ]);
      expect(added, 1);
      expect(db.select('SELECT COUNT(*) AS n FROM orders').first['n'], 8);
      seedMockOrders(db, [], clean: true);
      expect(db.select('SELECT COUNT(*) AS n FROM orders').first['n'], 7);
    });
  });
}
