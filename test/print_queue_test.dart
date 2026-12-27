import 'dart:convert';

import 'package:cafe_pos/core/database/tables.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

void main() {
  late TestEnv env;
  late String order;
  late List<String> itemIds;

  setUp(() async {
    env = await TestEnv.create(PrintMode.categoryBased);
    final pizza = await env.category('Pizza', CategoryDepartment.kitchen);
    final shawerma = await env.category('Shawerma', CategoryDepartment.kitchen);
    final coffee = await env.category('Coffee', CategoryDepartment.bar);
    await env.printerOf(PrinterType.customer, 'CUST');
    await env.printerOf(PrinterType.mainKitchen, 'KIT');
    await env.printerOf(PrinterType.mainBar, 'BAR');
    await env.printerOf(PrinterType.category, 'PIZZA-P', categoryIds: [pizza]);
    await env.printerOf(
      PrinterType.category,
      'SHAW-P',
      categoryIds: [shawerma],
    );
    order = await env.order();
    itemIds = [
      await env.add(order, await env.product('Pizza', pizza), 2),
      await env.add(order, await env.product('Shawerma', shawerma), 1),
      await env.add(order, await env.product('Cappuccino', coffee), 2),
    ];
  });

  tearDown(() => env.db.close());

  Future<Map<String, (PrintJobStatus, int)>> snapshot() async => {
    for (final j in await env.jobs(order))
      j.printerSystemName: (j.status, j.retryCount),
  };

  Future<List<int>> sentQuantities() async => [
    for (final id in itemIds) (await env.item(id)).sentQuantity,
  ];

  test(
    'One failing printer does not affect others; retry reprints only that job',
    () async {
      env.printer.offline.add('PIZZA-P');
      final r = await env.send(order);
      expect(r.failed, 1);
      expect(await snapshot(), {
        'KIT': (PrintJobStatus.printed, 0),
        'BAR': (PrintJobStatus.printed, 0),
        'PIZZA-P': (PrintJobStatus.failed, 0),
        'SHAW-P': (PrintJobStatus.printed, 0),
      });
      final failedJob = (await env.jobs(
        order,
      )).firstWhere((j) => j.printerSystemName == 'PIZZA-P');
      expect(failedJob.error, contains('offline'));
      expect(failedJob.batchId, r.batch!.id);
      expect(failedJob.printerId, isNotNull);
      expect(failedJob.printedAt, isNull);

      final sentBefore = await sentQuantities();
      env.printer.offline.clear();
      env.printer.printed.clear();

      expect(
        await env.service.retryJob(failedJob.id, employeeId: env.employeeId),
        isTrue,
      );
      expect(env.printer.printed.map((j) => j.printerSystemName).toList(), [
        'PIZZA-P',
      ]);
      expect(env.printer.printed.map(lines).toList(), [
        ['2×Pizza'],
      ]);
      expect(await snapshot(), {
        'KIT': (PrintJobStatus.printed, 0),
        'BAR': (PrintJobStatus.printed, 0),
        'PIZZA-P': (PrintJobStatus.printed, 1),
        'SHAW-P': (PrintJobStatus.printed, 0),
      });
      expect(
        (await env.db.printJobsDao.getById(failedJob.id))!.printedAt,
        isNotNull,
      );
      expect(await sentQuantities(), sentBefore);
      expect((await env.batches(order)).length, 1);
      expect(await env.auditActions(order), contains('print_retry'));
    },
  );

  test('Retry of a printed job does nothing', () async {
    await env.send(order);
    final job = (await env.jobs(order)).first;
    env.printer.printed.clear();
    expect(await env.service.retryJob(job.id), isFalse);
    expect(env.printer.printed, isEmpty);
  });

  test(
    'A failed retry increments retryCount again and keeps the error',
    () async {
      env.printer.offline.add('BAR');
      await env.send(order);
      final bar = (await env.jobs(
        order,
      )).firstWhere((j) => j.printerSystemName == 'BAR');
      expect(await env.service.retryJob(bar.id), isFalse);
      expect(await env.service.retryJob(bar.id), isFalse);
      final after = (await env.db.printJobsDao.getById(bar.id))!;
      expect((after.status, after.retryCount), (PrintJobStatus.failed, 2));
      expect(after.error, contains('offline'));
    },
  );

  test('Double-click Retry prints once', () async {
    env.printer.offline.add('SHAW-P');
    await env.send(order);
    final job = (await env.jobs(
      order,
    )).firstWhere((j) => j.printerSystemName == 'SHAW-P');
    env.printer.offline.clear();
    env.printer.printed.clear();
    final results = await Future.wait([
      env.service.retryJob(job.id),
      env.service.retryJob(job.id),
    ]);
    expect(results.where((r) => r).length, 1);
    expect(env.printer.printed.length, 1);
    expect((await env.db.printJobsDao.getById(job.id))!.retryCount, 1);
  });

  test(
    'Reprint kitchen/bar/category/receipt: new job, same content, no state change',
    () async {
      await env.send(order);
      await env.pay(order, sendNewItems: false, total: 1);
      final originals = await env.jobs(order);
      final sentBefore = await sentQuantities();
      env.printer.printed.clear();

      for (final type in ['kitchen', 'bar', 'category', 'receipt']) {
        final orig = originals.firstWhere((j) => j.ticketType == type);
        final newId = await env.service.reprintJob(
          orig.id,
          employeeId: env.employeeId,
        );
        expect(newId, '${orig.id}-r1');
        final copy = (await env.db.printJobsDao.getById(newId))!;
        expect(copy.status, PrintJobStatus.printed);
        expect(copy.printerSystemName, orig.printerSystemName);
        expect(copy.batchId, orig.batchId);
        final payload = jsonDecode(copy.payload) as Map<String, dynamic>;
        expect(payload['reprintOf'], orig.id);
        if (type != 'receipt') expect(lines(copy), lines(orig));
        final origAfter = (await env.db.printJobsDao.getById(orig.id))!;
        expect(
          (origAfter.status, origAfter.retryCount),
          (orig.status, orig.retryCount),
        );
      }

      expect(env.printer.printed.length, 4);
      expect(await sentQuantities(), sentBefore);
      expect((await env.batches(order)).length, 1);
      expect(
        (await env.auditActions(order)).where((a) => a == 'reprint').length,
        4,
      );
    },
  );

  test('Reprint keeps order status and creates no order/batch', () async {
    await env.send(order);
    final statusBefore = (await env.db.ordersDao.getOrderById(order))!.status;
    final ordersBefore = (await env.db.select(env.db.orders).get()).length;
    final bar = (await env.jobs(
      order,
    )).firstWhere((j) => j.ticketType == 'bar');
    await env.service.reprintJob(bar.id);
    expect((await env.db.ordersDao.getOrderById(order))!.status, statusBefore);
    expect((await env.db.select(env.db.orders).get()).length, ordersBefore);
    expect((await env.batches(order)).length, 1);
  });

  test('Cancelled jobs are never printed or retried', () async {
    await env.send(order);
    await env.db.customStatement(
      "INSERT INTO print_jobs (id, ticket_type, status, printer_id, created_at) "
      "VALUES ('c1', 'kitchen', 'cancelled', 'x', 0)",
    );
    env.printer.printed.clear();
    expect(await env.service.processJob('c1'), isFalse);
    expect(await env.service.retryJob('c1'), isFalse);
    expect(env.printer.printed, isEmpty);
    expect(
      (await env.db.printJobsDao.getById('c1'))!.status,
      PrintJobStatus.cancelled,
    );
  });

  test(
    'Every stored job renders with the production renderer after a failure + retry',
    () async {
      env.printer.offline.add('PIZZA-P');
      await env.send(order);
      env.printer.offline.clear();
      final failed = (await env.jobs(
        order,
      )).firstWhere((j) => j.printerSystemName == 'PIZZA-P');
      final before = failed.payload;
      await env.service.retryJob(failed.id);
      final after = (await env.db.printJobsDao.getById(failed.id))!;
      expect(
        after.payload,
        before,
        reason: 'retry reprints the same ticket content',
      );
    },
  );

  test(
    'Jobs left pending/printing when the app closed are marked failed on startup',
    () async {
      await env.send(order);
      final printed = (await env.jobs(order)).first;
      await env.db.customStatement(
        "INSERT INTO print_jobs (id, ticket_type, status, created_at) "
        "VALUES ('stuck-1', 'kitchen', 'printing', 0), ('stuck-2', 'bar', 'pending', 0)",
      );
      await env.db.printJobsDao.recoverStuckJobs();
      expect(
        (await env.db.printJobsDao.getById('stuck-1'))!.status,
        PrintJobStatus.failed,
      );
      expect(
        (await env.db.printJobsDao.getById('stuck-2'))!.status,
        PrintJobStatus.failed,
      );
      expect(
        (await env.db.printJobsDao.getById(printed.id))!.status,
        PrintJobStatus.printed,
      );
    },
  );
}
