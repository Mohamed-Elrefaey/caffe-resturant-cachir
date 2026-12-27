import 'package:cafe_pos/core/database/daos/customers_dao.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

void main() {
  late TestEnv env;
  late String burger;

  setUp(() async {
    env = await TestEnv.create(PrintMode.mainPrinter);
    await env.printerOf(PrinterType.customer, 'CUST');
    burger = await env.product(
      'Burger',
      await env.category('Food', CategoryDepartment.kitchen),
    );
  });
  tearDown(() => env.db.close());

  Future<String> payDelivery(
    String name,
    String phone,
    String address, {
    int fee = 0,
  }) async {
    final order = await env.order(type: OrderType.delivery);
    await env.add(order, burger, 1);
    await env.service.payOrder(
      orderId: order,
      employeeId: env.employeeId,
      cashierName: 'C',
      sendNewItems: true,
      payment: PaymentInput(
        method: PaymentMethod.cash,
        total: 1000 + fee,
        cashReceived: 1000 + fee,
        deliveryFee: fee,
        customerName: name,
        customerPhone: phone,
        customerAddress: address,
      ),
    );
    return order;
  }

  test(
    'customer with several phones and addresses; phone lookup ignores formatting',
    () async {
      final dao = env.db.customersDao;
      final id = await dao.createCustomer('Mohamed Ahmed');
      expect(await dao.addPhone(id, '010 1234-5678'), isTrue);
      expect(await dao.addPhone(id, '01122223333'), isTrue);
      await dao.addAddress(id, 'شارع الجيش، شبين الكوم');
      await dao.addAddress(id, 'Work: El Bahr St. 14');
      await dao.addAddress(id, 'شارع الجيش، شبين الكوم'); // duplicate ignored

      expect((await dao.findByPhone('01012345678'))!.id, id);
      expect((await dao.findByPhone('011-2222-3333'))!.id, id);
      expect(
        await dao.phonesFor(id),
        unorderedEquals(['01012345678', '01122223333']),
      );
      expect((await dao.addressesFor(id)).length, 2);

      final other = await dao.createCustomer('Other');
      expect(
        await dao.addPhone(other, '01012345678'),
        isFalse,
        reason: 'phone belongs to one customer',
      );
    },
  );

  test(
    'paying a delivery order creates/links the customer and remembers new addresses',
    () async {
      final o1 = await payDelivery(
        'Mohamed',
        '01012345678',
        'Home address',
        fee: 2500,
      );
      final dao = env.db.customersDao;
      final c = (await dao.findByPhone('01012345678'))!;
      expect(c.name, 'Mohamed');
      expect((await env.db.ordersDao.getOrderById(o1))!.customerId, c.id);
      expect((await env.db.ordersDao.getOrderById(o1))!.deliveryFee, 2500);

      // Same phone, new address → same customer, address added, name kept.
      final o2 = await payDelivery(
        'Mohamed A.',
        '010 1234 5678',
        'Work address',
      );
      expect((await env.db.ordersDao.getOrderById(o2))!.customerId, c.id);
      expect(
        (await dao.addressesFor(c.id)).map((a) => a.address),
        unorderedEquals(['Home address', 'Work address']),
      );
      expect(
        (await dao.getById(c.id))!.name,
        'Mohamed',
        reason: 'saved name is not overwritten',
      );

      final summaries = await dao.watchSummaries().first;
      final s = summaries.singleWhere((x) => x.customer.id == c.id);
      expect(s.ordersCount, 2);
      expect(s.totalSpent, 3500 + 1000);
      expect(
        (await dao.watchOrders(c.id).first).map((o) => o.id),
        unorderedEquals([o1, o2]),
      );
    },
  );

  test('order without phone is not linked to any customer', () async {
    final order = await payDelivery('', '', '');
    expect((await env.db.ordersDao.getOrderById(order))!.customerId, isNull);
    expect(await env.db.customersDao.watchSummaries().first, isEmpty);
  });

  test('deleting a customer keeps their orders (unlinked)', () async {
    final order = await payDelivery('X', '01099999999', 'addr');
    final c = (await env.db.customersDao.findByPhone('01099999999'))!;
    await env.db.customersDao.deleteCustomer(c.id);
    final o = (await env.db.ordersDao.getOrderById(order))!;
    expect(o.customerId, isNull);
    expect(o.customerPhone, '01099999999');
    expect(await env.db.customersDao.findByPhone('01099999999'), isNull);
  });

  test('normalizePhone keeps digits and +', () {
    expect(normalizePhone(' +20 (10) 123-45 '), '+201012345');
  });
}
