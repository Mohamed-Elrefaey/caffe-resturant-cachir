import 'dart:io';

import 'package:cafe_pos/core/database/database.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:cafe_pos/features/orders/application/orders_list_providers.dart';
import 'package:cafe_pos/features/printing/thermal_receipt_renderer.dart';
import 'package:cafe_pos/features/shifts/shift_logic.dart';
import 'package:cafe_pos/features/shifts/shift_providers.dart';
import 'package:cafe_pos/features/shifts/shift_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

ShiftSchedule slot(String id, int startH, int endH) => ShiftSchedule(
  id: id,
  name: id,
  startMinute: startH * 60,
  endMinute: endH * 60,
  displayOrder: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final morning = slot('morning', 8, 16);
  final evening = slot('evening', 16, 0);
  final night = slot('night', 0, 8);
  final all = [morning, evening, night];

  group('schedule rules', () {
    test('current slot, including the one crossing midnight', () {
      expect(currentSchedule(all, DateTime(2026, 9, 28, 9))!.id, 'morning');
      expect(currentSchedule(all, DateTime(2026, 9, 28, 16))!.id, 'evening');
      expect(
        currentSchedule(all, DateTime(2026, 9, 28, 23, 59))!.id,
        'evening',
      );
      expect(currentSchedule(all, DateTime(2026, 9, 29, 0, 0))!.id, 'night');
      expect(currentSchedule(all, DateTime(2026, 9, 29, 7, 59))!.id, 'night');
    });

    test('next slot hands over at the end time', () {
      expect(nextSchedule(all, morning)!.id, 'evening');
      expect(nextSchedule(all, evening)!.id, 'night');
      expect(nextSchedule(all, night)!.id, 'morning');
    });

    test(
      'planned end: same day, next day across midnight, early/late opening',
      () {
        expect(
          plannedEndFor(morning, DateTime(2026, 9, 28, 8)),
          DateTime(2026, 9, 28, 16),
        );
        expect(
          plannedEndFor(morning, DateTime(2026, 9, 28, 7, 50)),
          DateTime(2026, 9, 28, 16),
        );
        expect(
          plannedEndFor(evening, DateTime(2026, 9, 28, 16, 5)),
          DateTime(2026, 9, 29, 0),
        );
        expect(
          plannedEndFor(night, DateTime(2026, 9, 28, 23, 55)),
          DateTime(2026, 9, 29, 8),
        );
        expect(
          plannedEndFor(night, DateTime(2026, 9, 29, 0, 10)),
          DateTime(2026, 9, 29, 8),
        );
      },
    );

    test('overdue only after the end, and not while snoozed', () {
      final shift = Shift(
        id: 's',
        employeeId: 'e',
        startedAt: DateTime(2026, 9, 28, 8).toUtc(),
        openingCash: 0,
        totalSales: 0,
        scheduleName: 'morning',
        cashierName: '',
        plannedEnd: DateTime(2026, 9, 28, 16).toUtc(),
      );
      expect(
        isShiftOverdue(shift, DateTime(2026, 9, 28, 15, 59), null),
        isFalse,
      );
      expect(isShiftOverdue(shift, DateTime(2026, 9, 28, 16), null), isTrue);
      expect(
        isShiftOverdue(
          shift,
          DateTime(2026, 9, 28, 16, 2),
          DateTime(2026, 9, 28, 16, 5),
        ),
        isFalse,
      );
      expect(
        isShiftOverdue(
          shift,
          DateTime(2026, 9, 28, 16, 6),
          DateTime(2026, 9, 28, 16, 5),
        ),
        isTrue,
      );
    });
  });

  test('fresh database has the three default slots', () async {
    final env = await TestEnv.create(PrintMode.mainPrinter);
    addTearDown(env.db.close);
    final s = await env.db.employeesDao.getSchedules();
    expect(s.map((x) => (x.startMinute ~/ 60, x.endMinute ~/ 60)), [
      (8, 16),
      (16, 0),
      (0, 8),
    ]);
  });

  test(
    'shift count: cash/card/split, discounts, delivery, expenses, carried over, cancelled',
    () async {
      final env = await TestEnv.create(PrintMode.mainPrinter);
      addTearDown(env.db.close);
      await env.printerOf(PrinterType.customer, 'CUST');
      final food = await env.category('Food', CategoryDepartment.kitchen);
      final burger = await env.product('Burger', food, price: 10000);
      final start = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
      await env.db.employeesDao.startShift(
        ShiftsCompanion.insert(
          id: 'sh',
          employeeId: env.employeeId,
          startedAt: start,
          openingCash: const Value(50000),
        ),
      );

      Future<void> pay(
        PaymentInput p, {
        OrderType type = OrderType.takeaway,
      }) async {
        final o = await env.order(type: type);
        await env.add(o, burger, 1);
        await env.service.payOrder(
          orderId: o,
          employeeId: env.employeeId,
          cashierName: 'C',
          sendNewItems: true,
          payment: p,
        );
      }

      await pay(
        const PaymentInput(
          method: PaymentMethod.cash,
          total: 10000,
          cashReceived: 20000,
        ),
      );
      await pay(
        const PaymentInput(
          method: PaymentMethod.card,
          total: 9000,
          discount: 1000,
        ),
      );
      await pay(
        const PaymentInput(
          method: PaymentMethod.split,
          total: 10000,
          cashReceived: 4000,
          cardReceived: 6000,
        ),
      );
      await pay(
        const PaymentInput(
          method: PaymentMethod.cash,
          total: 12500,
          cashReceived: 12500,
          deliveryFee: 2500,
        ),
        type: OrderType.delivery,
      );
      final open = await env.order(tableId: (await env.table('طاولة 2')).id);
      await env.add(open, burger, 2);
      final cancelled = await env.order();
      await env.db.ordersDao.updateOrder(
        OrdersCompanion(
          id: Value(cancelled),
          status: const Value(OrderStatus.cancelled),
        ),
      );
      await env.db.expensesDao.insertExpense(
        ExpensesCompanion.insert(
          id: 'x',
          employeeId: env.employeeId,
          category: 'خامات',
          amount: 3000,
          createdAt: DateTime.now().toUtc(),
        ),
      );

      final shift = (await env.db.employeesDao.getShift('sh'))!;
      final r = await buildShiftReport(env.db, shift, DateTime.now().toUtc());
      final t = r.totals;
      expect(t.paidOrders, 4);
      expect(t.totalSales, 10000 + 9000 + 10000 + 12500);
      expect(
        t.cashSales,
        10000 + 4000 + 12500,
        reason: 'cash portion only (not the tendered cash)',
      );
      expect(t.cardSales, 9000 + 6000);
      expect(t.discounts, 1000);
      expect(t.deliveryFees, 2500);
      expect(t.expenses, 3000);
      expect(t.expectedCash, 50000 + 26500 - 3000);
      expect(r.carriedOver.map((o) => (o.label, o.amount)), [
        ('طاولة 2', 20000),
      ]);
      expect(t.openOrders, 1);
      expect(r.cancelled.length, 1);
      expect(r.itemsSold, {'Burger': 4});

      // The report prints on the cashier printer through the print queue.
      expect(
        await env.service.printShiftReport(
          'sh',
          until: DateTime.now().toUtc(),
          countedCash: 73500,
        ),
        isTrue,
      );
      final job = (await env.db.select(env.db.printJobs).get()).last;
      expect(job.ticketType, 'shift_report');
      expect(job.printerSystemName, 'CUST');

      // The printed report renders with the production template.
      final doc = await env.service.renderJob(
        job,
        fonts: await ThermalFonts.load(),
      );
      Directory('build/receipt_previews').createSync(recursive: true);
      File(
        'build/receipt_previews/shift_report_80mm.pdf',
      ).writeAsBytesSync(await doc.save());
    },
  );

  test(
    'orders grouped by shift: paid where paid, cancelled where created, open in running shift',
    () {
      DateTime t(int h) => DateTime.utc(2026, 9, 28, h);
      Shift shift(String id, int from, int? to) => Shift(
        id: id,
        employeeId: 'e',
        startedAt: t(from),
        endedAt: to == null ? null : t(to),
        openingCash: 0,
        totalSales: 0,
        scheduleName: id,
        cashierName: '',
      );
      Order order(String id, OrderStatus status, int created, {int? paid}) =>
          Order(
            id: id,
            employeeId: 'e',
            type: OrderType.dineIn,
            status: status,
            createdAt: t(created),
            paidAt: paid == null ? null : t(paid),
            totalAmount: 100,
            discount: 0,
            discountType: DiscountType.fixed,
            tax: 0,
            customerName: '',
            customerPhone: '',
            customerAddress: '',
            notes: '',
            orderNumber: 0,
            deliveryFee: 0,
            serviceCharge: 0,
          );
      final shifts = [shift('morning', 8, 16), shift('evening', 16, null)];
      final groups = groupOrdersByShift(shifts, [
        order('paid-morning', OrderStatus.paid, 9, paid: 10),
        order('carried-paid-evening', OrderStatus.paid, 15, paid: 17),
        order('cancelled-morning', OrderStatus.cancelled, 11),
        order('open-from-morning', OrderStatus.inKitchen, 12),
        order('before-shifts', OrderStatus.paid, 6, paid: 7),
      ]);
      Map<String?, List<String>> ids = {
        for (final g in groups) g.shift?.id: [for (final o in g.orders) o.id],
      };
      expect(groups.first.shift!.id, 'evening', reason: 'newest first');
      expect(
        ids['evening'],
        unorderedEquals(['carried-paid-evening', 'open-from-morning']),
      );
      expect(
        ids['morning'],
        unorderedEquals(['paid-morning', 'cancelled-morning']),
      );
      expect(ids[null], ['before-shifts']);
      expect(groups.first.paidTotal, 100);
    },
  );
}
