import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';

part 'employees_dao.g.dart';

/// Quick count (جرد) of one shift.
class ShiftReport {
  final int paidOrders;
  final int totalSales;
  final int cashSales;
  final int cardSales;
  final int discounts;
  final int deliveryFees;
  final int serviceCharges;
  final int expenses;
  final int cancelledOrders;
  final int openOrders;
  final int openingCash;
  const ShiftReport({
    required this.paidOrders,
    required this.totalSales,
    required this.cashSales,
    required this.cardSales,
    required this.discounts,
    required this.deliveryFees,
    this.serviceCharges = 0,
    required this.expenses,
    required this.cancelledOrders,
    required this.openOrders,
    required this.openingCash,
  });

  /// Cash that should be in the drawer: opening + cash taken − cash expenses.
  int get expectedCash => openingCash + cashSales - expenses;
}

@DriftAccessor(tables: [Employees, Shifts, ShiftSchedules, Orders, Expenses])
class EmployeesDao extends DatabaseAccessor<AppDatabase>
    with _$EmployeesDaoMixin {
  EmployeesDao(super.db);

  Stream<List<Employee>> watchAll() => select(employees).watch();

  Stream<List<Employee>> watchActive() =>
      (select(employees)..where((t) => t.isActive.equals(true))).watch();

  Future<Employee?> getByPin(String pin) =>
      (select(employees)
            ..where((t) => t.pin.equals(pin) & t.isActive.equals(true)))
          .getSingleOrNull();

  Future<Employee?> getById(String id) =>
      (select(employees)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Employee?> firstAdminOrAny() async {
    final admin =
        await (select(employees)
              ..where(
                (t) =>
                    t.isActive.equals(true) &
                    t.role.equalsValue(EmployeeRole.admin),
              )
              ..limit(1))
            .getSingleOrNull();
    if (admin != null) return admin;
    return (select(employees)
          ..where((t) => t.isActive.equals(true))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Employee?> firstCashierOrAny() async {
    final cashier =
        await (select(employees)
              ..where(
                (t) =>
                    t.isActive.equals(true) &
                    t.role.equalsValue(EmployeeRole.cashier),
              )
              ..limit(1))
            .getSingleOrNull();
    if (cashier != null) return cashier;
    return firstAdminOrAny();
  }

  Future<int> insertEmployee(EmployeesCompanion entry) =>
      into(employees).insert(entry);

  Future<bool> updateEmployee(EmployeesCompanion entry) async {
    final rows = await (update(
      employees,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteEmployee(String id) =>
      (delete(employees)..where((t) => t.id.equals(id))).go();

  Future<Shift?> getActiveShift(String employeeId) {
    return (select(shifts)
          ..where((t) => t.employeeId.equals(employeeId) & t.endedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// The most recent shift that was never closed (e.g. the app was closed
  /// mid-shift), whoever opened it.
  Future<Shift?> latestOpenShift() =>
      (select(shifts)
            ..where((t) => t.endedAt.isNull())
            ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
            ..limit(1))
          .getSingleOrNull();

  Stream<List<Shift>> watchShiftsForEmployee(String employeeId) {
    return (select(shifts)
          ..where((t) => t.employeeId.equals(employeeId))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch();
  }

  Stream<List<Shift>> watchAllShifts() => (select(
    shifts,
  )..orderBy([(t) => OrderingTerm.desc(t.startedAt)])).watch();

  Future<int> startShift(ShiftsCompanion entry) => into(shifts).insert(entry);

  Future<bool> endShift(ShiftsCompanion entry) async {
    final rows = await (update(
      shifts,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<void> incrementShiftSales(String shiftId, int amount) async {
    final shift = await (select(
      shifts,
    )..where((t) => t.id.equals(shiftId))).getSingleOrNull();
    if (shift == null) return;
    await (update(shifts)..where((t) => t.id.equals(shiftId))).write(
      ShiftsCompanion(totalSales: Value(shift.totalSales + amount)),
    );
  }

  // ── Shift schedules ────────────────────────────────────────────────────

  Stream<List<ShiftSchedule>> watchSchedules() =>
      (select(shiftSchedules)..orderBy([
            (t) => OrderingTerm.asc(t.displayOrder),
            (t) => OrderingTerm.asc(t.startMinute),
          ]))
          .watch();

  Future<List<ShiftSchedule>> getSchedules() =>
      (select(shiftSchedules)..orderBy([
            (t) => OrderingTerm.asc(t.displayOrder),
            (t) => OrderingTerm.asc(t.startMinute),
          ]))
          .get();

  Future<void> saveSchedule(ShiftSchedulesCompanion entry) =>
      into(shiftSchedules).insertOnConflictUpdate(entry);

  Future<void> deleteSchedule(String id) =>
      (delete(shiftSchedules)..where((t) => t.id.equals(id))).go();

  Future<Shift?> getShift(String id) =>
      (select(shifts)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Counts everything that happened during [shift] up to [until].
  Future<ShiftReport> shiftReport(Shift shift, DateTime until) async {
    final from = shift.startedAt;
    final paid =
        await (select(orders)..where(
              (t) =>
                  t.status.equalsValue(OrderStatus.paid) &
                  t.paidAt.isBiggerOrEqualValue(from) &
                  t.paidAt.isSmallerOrEqualValue(until),
            ))
            .get();
    var cash = 0, card = 0;
    for (final o in paid) {
      switch (o.paymentMethod) {
        case PaymentMethod.card:
          card += o.totalAmount;
        case PaymentMethod.split:
          cash += o.cashReceived ?? 0;
          card += o.cardReceived ?? 0;
        case PaymentMethod.cash:
        case null:
          cash += o.totalAmount;
      }
    }
    final cancelled =
        await (select(orders)..where(
              (t) =>
                  t.status.equalsValue(OrderStatus.cancelled) &
                  t.createdAt.isBiggerOrEqualValue(from) &
                  t.createdAt.isSmallerOrEqualValue(until),
            ))
            .get();
    final open =
        await (select(orders)..where(
              (t) =>
                  t.status.equalsValue(OrderStatus.paid).not() &
                  t.status.equalsValue(OrderStatus.cancelled).not(),
            ))
            .get();
    final spent =
        await (select(expenses)..where(
              (t) =>
                  t.createdAt.isBiggerOrEqualValue(from) &
                  t.createdAt.isSmallerOrEqualValue(until),
            ))
            .get();
    return ShiftReport(
      paidOrders: paid.length,
      totalSales: paid.fold(0, (s, o) => s + o.totalAmount),
      cashSales: cash,
      cardSales: card,
      discounts: paid.fold(0, (s, o) => s + o.discount),
      deliveryFees: paid.fold(0, (s, o) => s + o.deliveryFee),
      serviceCharges: paid.fold(0, (s, o) => s + o.serviceCharge),
      expenses: spent.fold(0, (s, e) => s + e.amount),
      cancelledOrders: cancelled.length,
      openOrders: open.length,
      openingCash: shift.openingCash,
    );
  }
}
