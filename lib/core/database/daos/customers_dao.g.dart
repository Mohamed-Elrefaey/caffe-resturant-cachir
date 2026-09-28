// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'customers_dao.dart';

// ignore_for_file: type=lint
mixin _$CustomersDaoMixin on DatabaseAccessor<AppDatabase> {
  $CustomersTable get customers => attachedDatabase.customers;
  $CustomerPhonesTable get customerPhones => attachedDatabase.customerPhones;
  $CustomerAddressesTable get customerAddresses =>
      attachedDatabase.customerAddresses;
  $SectionsTable get sections => attachedDatabase.sections;
  $TablesTbTable get tablesTb => attachedDatabase.tablesTb;
  $EmployeesTable get employees => attachedDatabase.employees;
  $OrdersTable get orders => attachedDatabase.orders;
  CustomersDaoManager get managers => CustomersDaoManager(this);
}

class CustomersDaoManager {
  final _$CustomersDaoMixin _db;
  CustomersDaoManager(this._db);
  $$CustomersTableTableManager get customers =>
      $$CustomersTableTableManager(_db.attachedDatabase, _db.customers);
  $$CustomerPhonesTableTableManager get customerPhones =>
      $$CustomerPhonesTableTableManager(
        _db.attachedDatabase,
        _db.customerPhones,
      );
  $$CustomerAddressesTableTableManager get customerAddresses =>
      $$CustomerAddressesTableTableManager(
        _db.attachedDatabase,
        _db.customerAddresses,
      );
  $$SectionsTableTableManager get sections =>
      $$SectionsTableTableManager(_db.attachedDatabase, _db.sections);
  $$TablesTbTableTableManager get tablesTb =>
      $$TablesTbTableTableManager(_db.attachedDatabase, _db.tablesTb);
  $$EmployeesTableTableManager get employees =>
      $$EmployeesTableTableManager(_db.attachedDatabase, _db.employees);
  $$OrdersTableTableManager get orders =>
      $$OrdersTableTableManager(_db.attachedDatabase, _db.orders);
}
