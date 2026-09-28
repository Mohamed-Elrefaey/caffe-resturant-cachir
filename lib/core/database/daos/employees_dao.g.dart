// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'employees_dao.dart';

// ignore_for_file: type=lint
mixin _$EmployeesDaoMixin on DatabaseAccessor<AppDatabase> {
  $EmployeesTable get employees => attachedDatabase.employees;
  $ShiftsTable get shifts => attachedDatabase.shifts;
  $ShiftSchedulesTable get shiftSchedules => attachedDatabase.shiftSchedules;
  $SectionsTable get sections => attachedDatabase.sections;
  $TablesTbTable get tablesTb => attachedDatabase.tablesTb;
  $OrdersTable get orders => attachedDatabase.orders;
  $ExpensesTable get expenses => attachedDatabase.expenses;
  EmployeesDaoManager get managers => EmployeesDaoManager(this);
}

class EmployeesDaoManager {
  final _$EmployeesDaoMixin _db;
  EmployeesDaoManager(this._db);
  $$EmployeesTableTableManager get employees =>
      $$EmployeesTableTableManager(_db.attachedDatabase, _db.employees);
  $$ShiftsTableTableManager get shifts =>
      $$ShiftsTableTableManager(_db.attachedDatabase, _db.shifts);
  $$ShiftSchedulesTableTableManager get shiftSchedules =>
      $$ShiftSchedulesTableTableManager(
        _db.attachedDatabase,
        _db.shiftSchedules,
      );
  $$SectionsTableTableManager get sections =>
      $$SectionsTableTableManager(_db.attachedDatabase, _db.sections);
  $$TablesTbTableTableManager get tablesTb =>
      $$TablesTbTableTableManager(_db.attachedDatabase, _db.tablesTb);
  $$OrdersTableTableManager get orders =>
      $$OrdersTableTableManager(_db.attachedDatabase, _db.orders);
  $$ExpensesTableTableManager get expenses =>
      $$ExpensesTableTableManager(_db.attachedDatabase, _db.expenses);
}
