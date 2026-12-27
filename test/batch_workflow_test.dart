import 'package:cafe_pos/core/database/tables.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

void main() {
  late TestEnv env;
  late String tea, shawerma, coffee;

  setUp(() async {
    env = await TestEnv.create(PrintMode.threePrinters);
    final drinks = await env.category('Drinks', CategoryDepartment.bar);
    final food = await env.category('Food', CategoryDepartment.kitchen);
    tea = await env.product('Tea', drinks, price: 1000);
    coffee = await env.product('Coffee', drinks, price: 2000);
    shawerma = await env.product('Shawerma', food, price: 5000);
    await env.printerOf(PrinterType.customer, 'CUST');
    await env.printerOf(PrinterType.mainKitchen, 'KIT');
    await env.printerOf(PrinterType.mainBar, 'BAR');
  });

  tearDown(() => env.db.close());

  test(
    'Table 5: incremental send, pay prints receipt only, table becomes available',
    () async {
      final table5 = await env.table('طاولة 5');
      final order = await env.order(tableId: table5.id);

      await env.add(order, tea, 2);
      await env.add(order, shawerma, 1);
      final first = await env.send(order);
      expect(first.batch!.batchNumber, 1);
      expect(env.printer.to('KIT').map(lines), [
        ['1×Shawerma'],
      ]);
      expect(env.printer.to('BAR').map(lines), [
        ['2×Tea'],
      ]);

      // One hour later: Tea +1, Coffee +1.
      await env.add(order, tea, 1);
      await env.add(order, coffee, 1);
      env.printer.printed.clear();
      final second = await env.send(order);
      expect(second.batch!.batchNumber, 2);
      expect(env.printer.printed.map(lines).toList(), [
        ['1×Tea', '1×Coffee'],
      ], reason: 'only the new quantities are printed, only to the bar');
      expect(env.printer.to('KIT'), isEmpty);

      final batches = await env.batches(order);
      expect(batches.length, 2);

      // Invoice shows the full order.
      final full = await env.db.ordersDao.getFullOrder(order);
      expect(
        {for (final i in full.items) i.item.name: i.item.quantity},
        {'Tea': 3, 'Shawerma': 1, 'Coffee': 1},
      );
      for (final i in full.items) {
        expect(i.item.sentQuantity, i.item.quantity);
      }

      env.printer.printed.clear();
      final paid = await env.pay(order, sendNewItems: false, total: 13000);
      expect(paid.receiptPrinted, isTrue);
      expect(env.printer.printed.map((j) => j.ticketType).toList(), [
        'receipt',
      ], reason: 'dine-in pay prints the customer receipt only');
      expect(env.printer.printed.single.printerSystemName, 'CUST');
      expect(
        (await env.batches(order)).length,
        2,
        reason: 'paying creates no batch',
      );

      final o = (await env.db.ordersDao.getOrderById(order))!;
      expect(o.status, OrderStatus.paid);
      expect((await env.table('طاولة 5')).isOccupied, isFalse);
    },
  );

  test('Send with no new items creates no batch and no jobs', () async {
    final order = await env.order();
    await env.add(order, tea, 1);
    await env.send(order);
    final jobsBefore = (await env.jobs(order)).length;

    final again = await env.send(order);
    expect(again.nothingToSend, isTrue);
    expect((await env.batches(order)).length, 1);
    expect((await env.jobs(order)).length, jobsBefore);

    final empty = await env.order();
    expect((await env.send(empty)).nothingToSend, isTrue);
    expect(await env.batches(empty), isEmpty);
  });

  test(
    'Double-click Send (concurrent) yields one batch and no duplicate jobs',
    () async {
      final order = await env.order();
      await env.add(order, tea, 2);
      await env.add(order, shawerma, 1);

      final results = await Future.wait([
        env.send(order),
        env.send(order),
        env.send(order),
      ]);
      expect(results.where((r) => !r.nothingToSend).length, 1);
      expect((await env.batches(order)).length, 1);
      expect((await env.jobs(order)).length, 2);
      expect(env.printer.printed.length, 2);
    },
  );

  test(
    'Double-click Pay (concurrent) closes once and prints one receipt',
    () async {
      final order = await env.order(type: OrderType.takeaway);
      await env.add(order, tea, 1);
      final results = await Future.wait([
        env.pay(order, sendNewItems: true, total: 1000),
        env.pay(order, sendNewItems: true, total: 1000),
      ]);
      expect(results.where((r) => !r.alreadyClosed).length, 1);
      final jobs = await env.jobs(order);
      expect(jobs.where((j) => j.ticketType == 'receipt').length, 1);
      expect(jobs.where((j) => j.ticketType == 'bar').length, 1);
      expect((await env.batches(order)).length, 1);
    },
  );

  test('Sent state is tracked per order line, not by product name', () async {
    final order = await env.order();
    final plain = await env.add(order, tea, 1);
    await env.send(order);
    // Same product and name, different line (with a note) added later.
    final noted = await env.add(order, tea, 1, notes: 'no sugar');
    expect(noted, isNot(plain));

    env.printer.printed.clear();
    final r = await env.send(order);
    expect(r.batch!.items.map((p) => p.item.id), [noted]);
    expect(env.printer.printed.map(lines).toList(), [
      ['1×Tea'],
    ]);
  });

  test(
    'Reducing a sent quantity needs permission, is audited, and re-adds are sent correctly',
    () async {
      final order = await env.order();
      final line = await env.add(order, tea, 2);
      await env.send(order);

      await expectLater(
        env.db.ordersDao.changeItemQuantity(
          itemId: line,
          newQuantity: 1,
          employeeId: env.employeeId,
        ),
        throwsStateError,
      );
      expect((await env.item(line)).quantity, 2);

      await env.db.ordersDao.changeItemQuantity(
        itemId: line,
        newQuantity: 1,
        employeeId: env.employeeId,
        allowBelowSent: true,
      );
      final reduced = await env.item(line);
      expect((reduced.quantity, reduced.sentQuantity), (1, 1));
      expect(await env.auditActions(order), contains('cancel_sent_item'));

      // Nothing unsent after the reduction → nothing is printed.
      expect((await env.send(order)).nothingToSend, isTrue);

      await env.add(order, tea, 1);
      env.printer.printed.clear();
      await env.send(order);
      expect(env.printer.printed.map(lines).toList(), [
        ['1×Tea'],
      ]);
    },
  );

  test(
    'Takeaway Pay & Send: batch + kitchen/bar jobs, then receipt, then closed',
    () async {
      final order = await env.order(type: OrderType.takeaway);
      await env.add(order, tea, 1);
      await env.add(order, shawerma, 2);

      final r = await env.pay(order, sendNewItems: true, total: 11000);
      expect(r.sent!.batch, isNotNull);
      expect(env.printer.printed.map((j) => j.ticketType).toList(), [
        'kitchen',
        'bar',
        'receipt',
      ]);
      expect(
        (await env.db.ordersDao.getOrderById(order))!.status,
        OrderStatus.paid,
      );
    },
  );

  test('Delivery Pay & Send prints a delivery receipt', () async {
    final order = await env.order(type: OrderType.delivery);
    await env.add(order, shawerma, 1);
    await env.pay(order, sendNewItems: true, total: 5000);
    expect(env.printer.printed.map((j) => j.ticketType).toList(), [
      'kitchen',
      'delivery_receipt',
    ]);
  });

  test('Audit log covers create/send/send-additional/pay', () async {
    final order = await env.order();
    await env.add(order, tea, 1);
    await env.send(order);
    await env.add(order, coffee, 1);
    await env.send(order);
    await env.pay(order, sendNewItems: false, total: 3000);
    expect(
      await env.auditActions(order),
      containsAll(['send_to_kitchen', 'send_additional', 'pay_order']),
    );
  });
}
