import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_env.dart';

void main() {
  test(
    'paid dine-in order stores the typed service charge; the receipt reads the saved value',
    () async {
      final env = await TestEnv.create(PrintMode.categoryBased);
      addTearDown(env.db.close);
      final cat = await env.category('مشروبات', CategoryDepartment.bar);
      final tea = await env.product('شاي', cat, price: 1500);
      final table = await env.table(
        (await env.db.sectionsTablesDao.allTables()).first.name,
      );
      final order = await env.order(tableId: table.id);
      await env.add(order, tea, 2);

      await env.service.payOrder(
        orderId: order,
        employeeId: env.employeeId,
        cashierName: 'C',
        sendNewItems: true,
        payment: const PaymentInput(
          method: PaymentMethod.cash,
          total: 5000,
          cashReceived: 5000,
          serviceCharge: 2000,
        ),
      );

      final saved = (await env.db.ordersDao.getOrderById(order))!;
      expect(saved.serviceCharge, 2000);
      expect(saved.deliveryFee, 0);
      expect(saved.totalAmount, 5000);

      final receipt = await env.service.receiptData(order, 'C', false);
      expect(receipt.serviceCharge, 2000);
      expect(receipt.total, 5000);
    },
  );

  test('takeaway defaults to no service charge and no delivery fee', () async {
    final env = await TestEnv.create(PrintMode.categoryBased);
    addTearDown(env.db.close);
    final cat = await env.category('مشروبات', CategoryDepartment.bar);
    final tea = await env.product('شاي', cat, price: 1500);
    final order = await env.order(type: OrderType.takeaway);
    await env.add(order, tea, 1);
    await env.pay(order, sendNewItems: true, total: 1500);

    final saved = (await env.db.ordersDao.getOrderById(order))!;
    expect(saved.serviceCharge, 0);
    expect(saved.deliveryFee, 0);
    expect((await env.service.receiptData(order, 'C', false)).serviceCharge, 0);
  });
}
