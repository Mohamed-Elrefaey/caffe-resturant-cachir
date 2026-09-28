import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';

part 'employees_dao.g.dart';

@DriftAccessor(tables: [Employees, Shifts])
class EmployeesDao extends DatabaseAccessor<AppDatabase> with _$EmployeesDaoMixin {
  EmployeesDao(super.db);

  Stream<List<Employee>> watchAll() => select(employees).watch();

  Stream<List<Employee>> watchActive() =>
      (select(employees)..where((t) => t.isActive.equals(true))).watch();

  Future<Employee?> getByPin(String pin) =>
      (select(employees)..where((t) => t.pin.equals(pin) & t.isActive.equals(true)))
          .getSingleOrNull();

  Future<Employee?> getById(String id) =>
      (select(employees)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Employee?> firstAdminOrAny() async {
    final admin = await (select(employees)
          ..where((t) => t.isActive.equals(true) & t.role.equalsValue(EmployeeRole.admin))
          ..limit(1))
        .getSingleOrNull();
    if (admin != null) return admin;
    return (select(employees)..where((t) => t.isActive.equals(true))..limit(1))
        .getSingleOrNull();
  }

  Future<Employee?> firstCashierOrAny() async {
    final cashier = await (select(employees)
          ..where((t) => t.isActive.equals(true) & t.role.equalsValue(EmployeeRole.cashier))
          ..limit(1))
        .getSingleOrNull();
    if (cashier != null) return cashier;
    return firstAdminOrAny();
  }

  Future<int> insertEmployee(EmployeesCompanion entry) => into(employees).insert(entry);

  Future<bool> updateEmployee(EmployeesCompanion entry) async {
    final rows = await (update(employees)..where((t) => t.id.equals(entry.id.value))).write(entry);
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
  Future<Shift?> latestOpenShift() => (select(shifts)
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

  Future<int> startShift(ShiftsCompanion entry) => into(shifts).insert(entry);

  Future<bool> endShift(ShiftsCompanion entry) async {
    final rows = await (update(shifts)..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<void> incrementShiftSales(String shiftId, int amount) async {
    final shift = await (select(shifts)..where((t) => t.id.equals(shiftId))).getSingleOrNull();
    if (shift == null) return;
    await (update(shifts)..where((t) => t.id.equals(shiftId)))
        .write(ShiftsCompanion(totalSales: Value(shift.totalSales + amount)));
  }
}
