import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';

class ReportDateRange {
  final DateTime start;
  final DateTime end;
  const ReportDateRange(this.start, this.end);

  @override
  bool operator ==(Object other) =>
      other is ReportDateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

class TopProductAgg {
  final String name;
  int quantity = 0;
  int total = 0;
  TopProductAgg(this.name);
}

class ReportData {
  final int totalSales;
  final int totalOrders;
  final int avgOrderValue;
  final String topProductName;
  final Map<int, int> salesByHour;
  final Map<String, int> salesByCategoryName;
  final Map<PaymentMethod, int> salesByPaymentMethod;
  final List<TopProductAgg> topProducts;
  final int totalExpenses;
  final int totalCogs;
  final int netProfit;

  const ReportData({
    required this.totalSales,
    required this.totalOrders,
    required this.avgOrderValue,
    required this.topProductName,
    required this.salesByHour,
    required this.salesByCategoryName,
    required this.salesByPaymentMethod,
    required this.topProducts,
    required this.totalExpenses,
    required this.totalCogs,
    required this.netProfit,
  });

  static const empty = ReportData(
    totalSales: 0,
    totalOrders: 0,
    avgOrderValue: 0,
    topProductName: '-',
    salesByHour: {},
    salesByCategoryName: {},
    salesByPaymentMethod: {},
    topProducts: [],
    totalExpenses: 0,
    totalCogs: 0,
    netProfit: 0,
  );
}

final reportDataProvider = FutureProvider.family<ReportData, ReportDateRange>((
  ref,
  range,
) async {
  final ordersDao = ref.watch(ordersDaoProvider);
  final productsDao = ref.watch(productsDaoProvider);
  final categoriesDao = ref.watch(categoriesDaoProvider);
  final expensesDao = ref.watch(expensesDaoProvider);

  final orders = await ordersDao.paidOrdersBetween(
    range.start.toUtc(),
    range.end.toUtc(),
  );
  final expenses = await expensesDao.expensesBetween(
    range.start.toUtc(),
    range.end.toUtc(),
  );

  if (orders.isEmpty && expenses.isEmpty) return ReportData.empty;

  int totalSales = 0;
  final salesByHour = <int, int>{};
  final salesByPayment = <PaymentMethod, int>{};
  final productAgg = <String, TopProductAgg>{};
  final categoryAgg = <String, int>{};
  int totalCogs = 0;

  final productCache = <String, Product?>{};
  final categoryNameCache = <String, String>{};

  for (final order in orders) {
    totalSales += order.totalAmount;
    final hour = order.paidAt!.toLocal().hour;
    salesByHour[hour] = (salesByHour[hour] ?? 0) + order.totalAmount;
    if (order.paymentMethod != null) {
      salesByPayment[order.paymentMethod!] =
          (salesByPayment[order.paymentMethod!] ?? 0) + order.totalAmount;
    }

    final items = await ordersDao.itemsForOrder(order.id);
    for (final item in items) {
      final mods = await ordersDao.modifiersForItem(item.id);
      final modsExtra = mods.fold<int>(0, (s, m) => s + m.extraPrice);
      final lineTotal = (item.price + modsExtra) * item.quantity;

      final agg = productAgg.putIfAbsent(
        item.productId,
        () => TopProductAgg(item.name),
      );
      agg.quantity += item.quantity;
      agg.total += lineTotal;

      final product = productCache[item.productId] ??= await productsDao
          .getById(item.productId);
      if (product != null) {
        totalCogs += product.cost * item.quantity;
        final categoryName = categoryNameCache[product.categoryId] ??=
            (await categoriesDao.getById(product.categoryId))?.name ??
            'غير مصنف';
        categoryAgg[categoryName] =
            (categoryAgg[categoryName] ?? 0) + lineTotal;
      }
    }
  }

  final totalExpenses = expenses.fold<int>(0, (s, e) => s + e.amount);
  final topProducts = productAgg.values.toList()
    ..sort((a, b) => b.total.compareTo(a.total));

  return ReportData(
    totalSales: totalSales,
    totalOrders: orders.length,
    avgOrderValue: orders.isEmpty ? 0 : (totalSales / orders.length).round(),
    topProductName: topProducts.isEmpty ? '-' : topProducts.first.name,
    salesByHour: salesByHour,
    salesByCategoryName: categoryAgg,
    salesByPaymentMethod: salesByPayment,
    topProducts: topProducts.take(10).toList(),
    totalExpenses: totalExpenses,
    totalCogs: totalCogs,
    netProfit: totalSales - totalCogs - totalExpenses,
  );
});
