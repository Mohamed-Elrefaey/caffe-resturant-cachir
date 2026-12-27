import 'dart:io';

import 'package:cafe_pos/core/database/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

const _v4Tables = {
  'order_batches',
  'order_batch_items',
  'print_jobs',
  'audit_logs',
};

/// Removes exactly what schema 8 added (dine-in service charge).
void _stripV8(sql.Database raw) {
  raw.execute('ALTER TABLE orders DROP COLUMN service_charge');
}

/// Removes exactly what schema 7 added (shift schedules).
void _stripV7(sql.Database raw) {
  _stripV8(raw);
  raw.execute('DROP TABLE shift_schedules');
  raw.execute('ALTER TABLE shifts DROP COLUMN schedule_id');
  raw.execute('ALTER TABLE shifts DROP COLUMN schedule_name');
  raw.execute('ALTER TABLE shifts DROP COLUMN planned_end');
}

/// Removes exactly what schema 6 added (customers + delivery fee).
void _stripV6(sql.Database raw) {
  _stripV7(raw);
  raw.execute('DROP INDEX IF EXISTS ix_orders_customer');
  raw.execute('DROP INDEX IF EXISTS ix_customer_addresses_customer');
  for (final t in ['customer_addresses', 'customer_phones', 'customers']) {
    raw.execute('DROP TABLE $t');
  }
  raw.execute('ALTER TABLE orders DROP COLUMN delivery_fee');
  raw.execute('ALTER TABLE orders DROP COLUMN customer_id');
}

Map<String, List<String>> _columns(sql.Database raw) {
  final tables = raw
      .select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
      )
      .map((r) => r['name'] as String);
  return {
    for (final t in tables)
      t: raw
          .select('PRAGMA table_info("$t")')
          .map((r) => r['name'] as String)
          .toList(),
  };
}

/// Every row of the given tables, restricted to the given (pre-migration)
/// columns, so columns added by migrations don't count as changes.
Map<String, List<String>> _dump(
  sql.Database raw,
  Map<String, List<String>> cols,
) => {
  for (final MapEntry(key: t, value: c) in cols.entries)
    t:
        raw
            .select('SELECT ${c.map((x) => '"$x"').join(', ')} FROM "$t"')
            .map((row) => Map<String, Object?>.from(row).toString())
            .toList()
          ..sort(),
};

Future<void> _openWithApp(File f) async {
  final db = AppDatabase.forTesting(NativeDatabase(f));
  await db.customSelect('SELECT 1').get();
  await db.close();
}

/// Builds a genuine schema-3 database: the app's v4 schema with everything
/// added in v4 removed, plus orders that were sent under the old bool flag.
Future<File> _makeV3(Directory dir) async {
  final f = File('${dir.path}/v3.sqlite');
  await _openWithApp(f);
  final raw = sql.sqlite3.open(f.path);
  for (final r in raw.select(
    "SELECT name FROM sqlite_master WHERE type='index' "
    "AND (name LIKE 'ux_%' OR name LIKE 'ix_%')",
  )) {
    raw.execute('DROP INDEX "${r['name']}"');
  }
  for (final t in _v4Tables) {
    raw.execute('DROP TABLE $t');
  }
  _stripV6(raw);
  raw.execute('ALTER TABLE order_items DROP COLUMN sent_quantity');
  raw.execute('ALTER TABLE printers DROP COLUMN paper_width');
  raw.execute('ALTER TABLE order_item_modifiers DROP COLUMN kind');
  raw.execute('PRAGMA user_version = 3');
  final emp = raw.select('SELECT id FROM employees LIMIT 1').first['id'];
  final prod = raw.select('SELECT id FROM products LIMIT 1').first['id'];
  raw.execute('''
    INSERT INTO orders (id, employee_id, type, status, created_at, order_number)
    VALUES ('o-sent', '$emp', 'dineIn', 'inKitchen', 0, 1),
           ('o-mixed', '$emp', 'dineIn', 'inKitchen', 0, 2),
           ('o-paid', '$emp', 'takeaway', 'paid', 0, 3);
    INSERT INTO order_items (id, order_id, product_id, name, price, quantity, status, sent_to_kitchen)
    VALUES ('i1', 'o-sent', '$prod', 'Tea', 1000, 2, 'inKitchen', 1),
           ('i2', 'o-mixed', '$prod', 'Tea', 1000, 3, 'inKitchen', 1),
           ('i3', 'o-mixed', '$prod', 'Tea', 1000, 1, 'pending', 0),
           ('i4', 'o-paid', '$prod', 'Tea', 1000, 1, 'served', 1);
    UPDATE orders SET customer_name = 'Ali', customer_phone = '010 111 222', customer_address = 'A1'
      WHERE id = 'o-paid';
    UPDATE orders SET customer_name = 'Ali Hassan', customer_phone = '010111222', customer_address = 'A2'
      WHERE id = 'o-sent';
  ''');
  raw.close();
  return f;
}

/// Produces a genuine schema-4 copy of [source]: upgrade to 5 with the app,
/// then remove exactly what v5 added. Row data is untouched.
Future<File> _asV4(File source, Directory work) async {
  final f = File('${work.path}/v4-${source.uri.pathSegments.last}');
  await source.copy(f.path);
  await _openWithApp(f);
  final raw = sql.sqlite3.open(f.path);
  _stripV6(raw);
  raw.execute('ALTER TABLE printers DROP COLUMN paper_width');
  raw.execute('ALTER TABLE order_item_modifiers DROP COLUMN kind');
  raw.execute('PRAGMA user_version = 4');
  raw.close();
  return f;
}

/// Real data at schema 6: upgrade with the app, remove only what v7 added.
Future<File> _asV6(File source, Directory work) async {
  final f = File('${work.path}/v6-${source.uri.pathSegments.last}');
  await source.copy(f.path);
  await _openWithApp(f);
  final raw = sql.sqlite3.open(f.path);
  _stripV7(raw);
  raw.execute('PRAGMA user_version = 6');
  raw.close();
  return f;
}

/// Real data at schema 5: upgrade with the app, remove only what v6 added.
Future<File> _asV5(File source, Directory work) async {
  final f = File('${work.path}/v5-${source.uri.pathSegments.last}');
  await source.copy(f.path);
  await _openWithApp(f);
  final raw = sql.sqlite3.open(f.path);
  _stripV6(raw);
  raw.execute('PRAGMA user_version = 5');
  raw.close();
  return f;
}

Future<void> _verifyMigration(File source, Directory work) async {
  final f = File('${work.path}/migrate-${source.uri.pathSegments.last}');
  await source.copy(f.path);

  var raw = sql.sqlite3.open(f.path);
  final fromVersion =
      raw.select('PRAGMA user_version').first.values.first as int;
  expect(fromVersion, lessThan(7), reason: 'fixture must be an old schema');
  final cols = _columns(raw);
  final before = _dump(raw, cols);
  final openOrders = raw
      .select(
        "SELECT o.id, MIN(i.sent_to_kitchen) AS all_sent FROM orders o "
        "JOIN order_items i ON i.order_id = o.id "
        "WHERE o.status NOT IN ('paid','cancelled') GROUP BY o.id",
      )
      .map((r) => (r['id'] as String, r['all_sent'] == 1))
      .toList();
  raw.close();

  await _openWithApp(f);

  raw = sql.sqlite3.open(f.path);
  expect(raw.select('PRAGMA user_version').first.values.first, 9);
  expect(
    raw.select('SELECT COUNT(*) AS n FROM shift_schedules').first['n'],
    3,
    reason: 'default shift slots seeded',
  );
  final afterCols = _columns(raw);
  for (final MapEntry(key: t, value: c) in cols.entries) {
    expect(
      afterCols[t],
      containsAll(c),
      reason: 'no table/column dropped from $t',
    );
  }
  final after = _dump(raw, cols);
  for (final t in before.keys) {
    expect(
      after[t],
      before[t],
      reason: 'table $t unchanged (row count ${before[t]!.length})',
    );
  }
  final wrongBackfill = raw.select('''
    SELECT COUNT(*) AS n FROM order_items
    WHERE (sent_to_kitchen = 1 AND sent_quantity != quantity)
       OR (sent_to_kitchen = 0 AND sent_quantity != 0)''').first['n'];
  expect(wrongBackfill, 0);
  for (final t in _v4Tables) {
    expect(
      raw.select('SELECT COUNT(*) AS n FROM $t').first['n'],
      0,
      reason: '$t created empty',
    );
  }
  expect(
    raw
        .select('SELECT COUNT(*) AS n FROM printers WHERE paper_width != 80')
        .first['n'],
    0,
    reason: 'existing printers default to 80mm',
  );
  expect(
    raw
        .select(
          "SELECT COUNT(*) AS n FROM order_item_modifiers WHERE kind != ''",
        )
        .first['n'],
    0,
    reason: 'legacy modifiers keep an empty kind',
  );
  // Every old order that carried a phone is linked to the customer owning it.
  final unlinked = raw.select(
    '''
    SELECT COUNT(*) AS n FROM orders o
    WHERE TRIM(o.customer_phone) != '' AND (o.customer_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM customer_phones p WHERE p.customer_id = o.customer_id))''',
  ).first['n'];
  expect(unlinked, 0, reason: 'orders with a phone are linked to a customer');
  expect(
    raw
        .select('SELECT COUNT(*) AS n FROM orders WHERE delivery_fee != 0')
        .first['n'],
    0,
  );
  final fkProblems = raw.select('PRAGMA foreign_key_check');
  // ignore: avoid_print
  print(
    '${source.path}: v$fromVersion → v8, tables=${before.length}, '
    'rows=${before.values.fold<int>(0, (s, l) => s + l.length)}, '
    'foreign_key_check violations=${fkProblems.length}',
  );
  raw.close();

  // Orders sent before the migration must not be re-sent.
  final db = AppDatabase.forTesting(NativeDatabase(f));
  for (final (orderId, allSent) in openOrders) {
    final batch = await db.ordersDao.createKitchenBatch(
      orderId: orderId,
      employeeId: 'test',
    );
    expect(
      batch == null,
      allSent,
      reason: 'order $orderId: already-sent items must not be sent again',
    );
  }
  await db.close();
}

void main() {
  late Directory work;
  setUp(
    () async => work = await Directory.systemTemp.createTemp('pos_migration'),
  );
  tearDown(() async => work.delete(recursive: true));

  test('synthetic schema-3 database migrates to 6 without data loss', () async {
    final v3 = await _makeV3(work);
    await _verifyMigration(v3, work);

    // After the verification step sent every open order once:
    final db = AppDatabase.forTesting(
      NativeDatabase(File('${work.path}/migrate-v3.sqlite')),
    );
    addTearDown(db.close);
    final items = {
      for (final i in await db.select(db.orderItems).get())
        i.id: (i.quantity, i.sentQuantity),
    };
    expect(items['i1'], (
      2,
      2,
    ), reason: 'sent before migration → marked fully sent');
    expect(items['i2'], (3, 3));
    expect(
      await db.ordersDao.batchesForOrder('o-sent'),
      isEmpty,
      reason: 'fully-sent order is never re-sent',
    );
    final mixed = await db.ordersDao.batchesForOrder('o-mixed');
    expect(mixed.length, 1);
    final batchItems = await (db.select(
      db.orderBatchItems,
    )..where((t) => t.batchId.equals(mixed.single.id))).get();
    expect(batchItems.map((b) => (b.orderItemId, b.quantity)), [
      ('i3', 1),
    ], reason: 'only the line that was unsent before migration is sent');

    // Backfill: both orders share one phone → one customer, two addresses.
    final cs = await db.customersDao.watchSummaries().first;
    expect(cs.length, 1);
    expect(
      cs.single.customer.name,
      'Ali',
      reason: 'latest order (by time, then insert order) wins',
    );
    expect(cs.single.phones, ['010111222']);
    expect(cs.single.ordersCount, 2);
    expect(
      (await db.customersDao.addressesFor(
        cs.single.customer.id,
      )).map((a) => a.address),
      unorderedEquals(['A1', 'A2']),
    );
  });

  final realDbs = (Platform.environment['MIGRATION_DBS'] ?? '')
      .split(';')
      .where((p) => p.isNotEmpty)
      .toList();
  for (final path in realDbs) {
    test('real database migrates without data loss: $path', () async {
      await _verifyMigration(File(path), work);
    });
    test(
      'real data at schema 4 migrates to 6 without data loss: $path',
      () async {
        await _verifyMigration(await _asV4(File(path), work), work);
      },
    );
    test(
      'real data at schema 5 migrates to 6 without data loss: $path',
      () async {
        await _verifyMigration(await _asV5(File(path), work), work);
      },
    );
    test(
      'real data at schema 6 migrates to 7 without data loss: $path',
      () async {
        await _verifyMigration(await _asV6(File(path), work), work);
      },
    );
  }

  test(
    'synthetic schema-4 database (with printers + modifiers) migrates to 6',
    () async {
      final v3 = await _makeV3(work);
      final raw = sql.sqlite3.open(v3.path);
      raw.execute(
        '''
      INSERT INTO order_item_modifiers (id, order_item_id, modifier_name, extra_price)
      VALUES ('m1', 'i1', 'Large', 500);
      INSERT INTO printers (id, name, type, system_name) VALUES ('p1', 'Kitchen', 'mainKitchen', 'KIT');''',
      );
      raw.close();
      await _verifyMigration(await _asV4(v3, work), work);
    },
  );
  if (realDbs.isEmpty) {
    test('real databases', () {}, skip: 'set MIGRATION_DBS=path1;path2 to run');
  }

  test(
    'schema-7 database gains service_charge (default 0) on upgrade to 8, data intact',
    () async {
      final f = File('${work.path}/v7.sqlite');
      await _openWithApp(f);
      final raw = sql.sqlite3.open(f.path);
      _stripV8(raw);
      raw.execute('PRAGMA user_version = 7');
      final emp = raw.select('SELECT id FROM employees LIMIT 1').first['id'];
      raw.execute('''
      INSERT INTO orders (id, employee_id, type, status, created_at, order_number, total_amount, delivery_fee)
      VALUES ('o7', '$emp', 'delivery', 'paid', 0, 5003, 27500, 2500)''');
      final before = _dump(raw, _columns(raw));
      raw.close();

      await _openWithApp(f);

      final after = sql.sqlite3.open(f.path);
      expect(after.select('PRAGMA user_version').first.values.first, 9);
      expect(_columns(after)['orders'], contains('service_charge'));
      final row = after
          .select(
            "SELECT service_charge, total_amount, delivery_fee FROM orders WHERE id = 'o7'",
          )
          .first;
      expect(row['service_charge'], 0);
      expect(row['total_amount'], 27500);
      expect(row['delivery_fee'], 2500);
      // Every pre-existing row/column is unchanged.
      final cols = {
        for (final e in _columns(after).entries)
          e.key: e.value.where((c) => c != 'service_charge').toList(),
      };
      expect(_dump(after, cols), before);
      after.close();
    },
  );
}
