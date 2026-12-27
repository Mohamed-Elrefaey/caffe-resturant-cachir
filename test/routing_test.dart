import 'dart:convert';

import 'package:cafe_pos/core/database/database.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

void main() {
  group('Mode 3 — category printers are additional copies', () {
    late TestEnv env;
    late String order;

    setUp(() async {
      env = await TestEnv.create(PrintMode.categoryBased);
      final pizzaCat = await env.category('Pizza', CategoryDepartment.kitchen);
      final shawermaCat = await env.category(
        'Shawerma',
        CategoryDepartment.kitchen,
      );
      final burgerCat = await env.category(
        'Burger',
        CategoryDepartment.kitchen,
      );
      final steakCat = await env.category('Steak', CategoryDepartment.kitchen);
      final coffeeCat = await env.category('Coffee', CategoryDepartment.bar);

      await env.printerOf(PrinterType.customer, 'CUST');
      await env.printerOf(PrinterType.mainKitchen, 'KIT');
      await env.printerOf(PrinterType.mainBar, 'BAR');
      await env.printerOf(
        PrinterType.category,
        'PIZZA-P',
        categoryIds: [pizzaCat],
      );
      await env.printerOf(
        PrinterType.category,
        'SHAW-P',
        categoryIds: [shawermaCat],
      );
      await env.printerOf(
        PrinterType.category,
        'GRILL-P',
        categoryIds: [steakCat],
      );

      order = await env.order();
      await env.add(order, await env.product('Pizza', pizzaCat), 2);
      await env.add(order, await env.product('Shawerma', shawermaCat), 1);
      await env.add(order, await env.product('Burger', burgerCat), 1);
      await env.add(order, await env.product('Cappuccino', coffeeCat), 2);
      await env.send(order);
    });

    tearDown(() => env.db.close());

    test('acceptance: Order #125 routing', () {
      expect(env.printer.to('KIT').map(lines).toList(), [
        ['2×Pizza', '1×Shawerma', '1×Burger'],
      ], reason: 'main kitchen keeps items that also have a category printer');
      expect(env.printer.to('PIZZA-P').map(lines).toList(), [
        ['2×Pizza'],
      ]);
      expect(env.printer.to('SHAW-P').map(lines).toList(), [
        ['1×Shawerma'],
      ]);
      expect(env.printer.to('BAR').map(lines).toList(), [
        ['2×Cappuccino'],
      ]);
      expect(env.printer.to('GRILL-P'), isEmpty, reason: 'no steak ordered');
      expect(
        env.printer.to('CUST'),
        isEmpty,
        reason: 'send never prints a receipt',
      );
    });

    test('bar items never reach the kitchen and vice versa', () {
      expect(
        env.printer.to('KIT').expand(lines),
        isNot(contains('2×Cappuccino')),
      );
      expect(
        env.printer.to('BAR').expand(lines),
        everyElement(contains('Cappuccino')),
      );
    });
  });

  test(
    'Dine-in Table 12: send routes per department, pay prints customer receipt only',
    () async {
      final env = await TestEnv.create(PrintMode.categoryBased);
      addTearDown(env.db.close);
      final burgers = await env.category('Burgers', CategoryDepartment.kitchen);
      final pizza = await env.category('Pizza', CategoryDepartment.kitchen);
      final drinks = await env.category('Drinks', CategoryDepartment.bar);
      await env.printerOf(PrinterType.customer, 'CUST');
      await env.printerOf(PrinterType.mainKitchen, 'KIT');
      await env.printerOf(PrinterType.mainBar, 'BAR');
      await env.printerOf(
        PrinterType.category,
        'PIZZA-P',
        categoryIds: [pizza],
      );
      final section =
          (await env.db.sectionsTablesDao.watchSections().first).first;
      await env.db.sectionsTablesDao.insertTable(
        TablesTbCompanion.insert(
          id: 't12',
          sectionId: section.id,
          name: 'Table 12',
        ),
      );

      final order = await env.order(tableId: 't12');
      await env.add(order, await env.product('Burger', burgers), 2);
      await env.add(order, await env.product('Pizza', pizza), 1);
      await env.add(order, await env.product('Cappuccino', drinks), 2);
      await env.send(order);

      expect(env.printer.to('KIT').map(lines).toList(), [
        ['2×Burger', '1×Pizza'],
      ]);
      expect(env.printer.to('PIZZA-P').map(lines).toList(), [
        ['1×Pizza'],
      ]);
      expect(env.printer.to('BAR').map(lines).toList(), [
        ['2×Cappuccino'],
      ]);
      final kitchenPayload = jsonDecode(env.printer.to('KIT').single.payload);
      expect(kitchenPayload['orderType'], 'dineIn');
      expect(kitchenPayload['tableName'], 'Table 12');

      env.printer.printed.clear();
      await env.pay(order, sendNewItems: false, total: 1);
      expect(
        env.printer.printed
            .map((j) => '${j.printerSystemName}:${j.ticketType}')
            .toList(),
        ['CUST:receipt'],
      );
      expect((await env.table('Table 12')).isOccupied, isFalse);
    },
  );

  test('Mode 3: one category printer can serve several categories', () async {
    final env = await TestEnv.create(PrintMode.categoryBased);
    final burger = await env.category('Burger', CategoryDepartment.kitchen);
    final steak = await env.category('Steak', CategoryDepartment.kitchen);
    final chicken = await env.category('Chicken', CategoryDepartment.kitchen);
    await env.printerOf(PrinterType.mainKitchen, 'KIT');
    await env.printerOf(
      PrinterType.category,
      'GRILL-P',
      categoryIds: [burger, steak, chicken],
    );
    final order = await env.order();
    await env.add(order, await env.product('Burger', burger), 1);
    await env.add(order, await env.product('Steak', steak), 1);
    await env.send(order);
    expect(env.printer.to('GRILL-P').map(lines).toList(), [
      ['1×Burger', '1×Steak'],
    ]);
    expect(env.printer.to('KIT').map(lines).toList(), [
      ['1×Burger', '1×Steak'],
    ]);
    await env.db.close();
  });

  test(
    'Mode 1: one printer gets kitchen ticket, bar ticket and the receipt',
    () async {
      final env = await TestEnv.create(PrintMode.mainPrinter);
      final food = await env.category('Food', CategoryDepartment.kitchen);
      final drinks = await env.category('Drinks', CategoryDepartment.bar);
      await env.printerOf(PrinterType.customer, 'MAIN');
      final order = await env.order(type: OrderType.takeaway);
      await env.add(order, await env.product('Burger', food), 1);
      await env.add(order, await env.product('Tea', drinks), 1);
      await env.pay(order, sendNewItems: true, total: 2000);
      expect(
        env.printer.printed
            .map((j) => '${j.printerSystemName}:${j.ticketType}')
            .toList(),
        ['MAIN:kitchen', 'MAIN:bar', 'MAIN:receipt'],
      );
      await env.db.close();
    },
  );

  test(
    'Mode 2: kitchen/bar/customer printers only; category printers ignored',
    () async {
      final env = await TestEnv.create(PrintMode.threePrinters);
      final food = await env.category('Food', CategoryDepartment.kitchen);
      final drinks = await env.category('Drinks', CategoryDepartment.bar);
      await env.printerOf(PrinterType.customer, 'CUST');
      await env.printerOf(PrinterType.mainKitchen, 'KIT');
      await env.printerOf(PrinterType.mainBar, 'BAR');
      await env.printerOf(PrinterType.category, 'EXTRA', categoryIds: [food]);
      final order = await env.order(type: OrderType.takeaway);
      await env.add(order, await env.product('Burger', food), 1);
      await env.add(order, await env.product('Tea', drinks), 1);
      await env.pay(order, sendNewItems: true, total: 2000);
      expect(
        env.printer.printed
            .map((j) => '${j.printerSystemName}:${j.ticketType}')
            .toList(),
        ['KIT:kitchen', 'BAR:bar', 'CUST:receipt'],
      );
      await env.db.close();
    },
  );

  test('Routing uses printer type, never printer name', () async {
    final env = await TestEnv.create(PrintMode.threePrinters);
    final food = await env.category('Food', CategoryDepartment.kitchen);
    await env.printerOf(PrinterType.customer, 'Kitchen', name: 'Kitchen');
    await env.printerOf(PrinterType.mainKitchen, 'XYZ-01', name: 'XYZ');
    final order = await env.order();
    await env.add(order, await env.product('Burger', food), 1);
    await env.send(order);
    expect(env.printer.printed.single.printerSystemName, 'XYZ-01');
    await env.db.close();
  });

  test(
    'Inactive printers are not used; missing printer type fails only its own job',
    () async {
      final env = await TestEnv.create(PrintMode.threePrinters);
      final food = await env.category('Food', CategoryDepartment.kitchen);
      final drinks = await env.category('Drinks', CategoryDepartment.bar);
      await env.printerOf(PrinterType.mainKitchen, 'KIT');
      await env.printerOf(PrinterType.mainBar, 'BAR-OFF', active: false);
      final order = await env.order();
      await env.add(order, await env.product('Burger', food), 1);
      await env.add(order, await env.product('Tea', drinks), 1);
      final r = await env.send(order);
      expect(r.failed, 1);
      final jobs = await env.jobs(order);
      final bar = jobs.firstWhere((j) => j.ticketType == 'bar');
      expect(bar.status, PrintJobStatus.failed);
      expect(bar.error, contains('لا توجد طابعة'));
      expect(
        jobs.firstWhere((j) => j.ticketType == 'kitchen').status,
        PrintJobStatus.printed,
      );
      expect(env.printer.to('BAR-OFF'), isEmpty);
      await env.db.close();
    },
  );
}
