import 'package:drift/drift.dart';

import '../../core/database/daos/employees_dao.dart';
import '../../core/database/database.dart';
import '../../core/database/tables.dart';

class ShiftOrderLine {
  final int orderNumber;
  final String label;
  final PaymentMethod? method;
  final int amount;
  const ShiftOrderLine(this.orderNumber, this.label, this.method, this.amount);
}

/// Everything shown/printed in the end-of-shift count (جرد).
class ShiftReportData {
  final Shift shift;
  final String employeeName;
  final DateTime until;
  final ShiftReport totals;
  final List<ShiftOrderLine> paid;

  /// Unpaid orders handed over to the next shift (amount = current value).
  final List<ShiftOrderLine> carriedOver;
  final List<ShiftOrderLine> cancelled;

  /// Product name → quantity sold in paid orders.
  final Map<String, int> itemsSold;

  const ShiftReportData({
    required this.shift,
    required this.employeeName,
    required this.until,
    required this.totals,
    required this.paid,
    required this.carriedOver,
    required this.cancelled,
    required this.itemsSold,
  });

  int get carriedOverValue => carriedOver.fold(0, (s, o) => s + o.amount);
}

Future<String> _label(AppDatabase db, Order o) async {
  switch (o.type) {
    case OrderType.dineIn:
      final t = o.tableId == null
          ? null
          : await db.sectionsTablesDao.getTable(o.tableId!);
      return t?.name ?? 'صالة';
    case OrderType.takeaway:
      return 'تيك أواي';
    case OrderType.delivery:
      return 'دليفري${o.customerName.isEmpty ? '' : ' - ${o.customerName}'}';
  }
}

/// Builds the detailed count for [shift] up to [until].
Future<ShiftReportData> buildShiftReport(
  AppDatabase db,
  Shift shift,
  DateTime until,
) async {
  final totals = await db.employeesDao.shiftReport(shift, until);
  final employee = await db.employeesDao.getById(shift.employeeId);

  final paidOrders =
      await (db.select(db.orders)
            ..where(
              (t) =>
                  t.status.equalsValue(OrderStatus.paid) &
                  t.paidAt.isBiggerOrEqualValue(shift.startedAt) &
                  t.paidAt.isSmallerOrEqualValue(until),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.paidAt)]))
          .get();
  final openOrders =
      await (db.select(db.orders)
            ..where(
              (t) =>
                  t.status.equalsValue(OrderStatus.paid).not() &
                  t.status.equalsValue(OrderStatus.cancelled).not(),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
  final cancelledOrders =
      await (db.select(db.orders)..where(
            (t) =>
                t.status.equalsValue(OrderStatus.cancelled) &
                t.createdAt.isBiggerOrEqualValue(shift.startedAt) &
                t.createdAt.isSmallerOrEqualValue(until),
          ))
          .get();

  Future<int> openValue(Order o) async {
    final full = await db.ordersDao.getFullOrder(o.id);
    return full.items.fold<int>(
      0,
      (s, i) =>
          s +
          (i.item.price +
                  i.modifiers.fold<int>(0, (m, x) => m + x.extraPrice)) *
              i.item.quantity,
    );
  }

  final itemsSold = <String, int>{};
  for (final o in paidOrders) {
    for (final i in await db.ordersDao.itemsForOrder(o.id)) {
      itemsSold[i.name] = (itemsSold[i.name] ?? 0) + i.quantity;
    }
  }

  return ShiftReportData(
    shift: shift,
    employeeName: employee?.name ?? '',
    until: until,
    totals: totals,
    paid: [
      for (final o in paidOrders)
        ShiftOrderLine(
          o.orderNumber,
          await _label(db, o),
          o.paymentMethod,
          o.totalAmount,
        ),
    ],
    carriedOver: [
      for (final o in openOrders)
        ShiftOrderLine(
          o.orderNumber,
          await _label(db, o),
          null,
          await openValue(o),
        ),
    ],
    cancelled: [
      for (final o in cancelledOrders)
        ShiftOrderLine(
          o.orderNumber,
          await _label(db, o),
          null,
          await openValue(o),
        ),
    ],
    itemsSold: Map.fromEntries(
      itemsSold.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    ),
  );
}
