// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'orders_dao.dart';

// ignore_for_file: type=lint
mixin _$OrdersDaoMixin on DatabaseAccessor<AppDatabase> {
  $SectionsTable get sections => attachedDatabase.sections;
  $TablesTbTable get tablesTb => attachedDatabase.tablesTb;
  $EmployeesTable get employees => attachedDatabase.employees;
  $OrdersTable get orders => attachedDatabase.orders;
  $CategoriesTable get categories => attachedDatabase.categories;
  $ProductsTable get products => attachedDatabase.products;
  $OrderItemsTable get orderItems => attachedDatabase.orderItems;
  $OrderItemModifiersTable get orderItemModifiers =>
      attachedDatabase.orderItemModifiers;
  $OrderBatchesTable get orderBatches => attachedDatabase.orderBatches;
  $OrderBatchItemsTable get orderBatchItems => attachedDatabase.orderBatchItems;
  $AuditLogsTable get auditLogs => attachedDatabase.auditLogs;
  OrdersDaoManager get managers => OrdersDaoManager(this);
}

class OrdersDaoManager {
  final _$OrdersDaoMixin _db;
  OrdersDaoManager(this._db);
  $$SectionsTableTableManager get sections =>
      $$SectionsTableTableManager(_db.attachedDatabase, _db.sections);
  $$TablesTbTableTableManager get tablesTb =>
      $$TablesTbTableTableManager(_db.attachedDatabase, _db.tablesTb);
  $$EmployeesTableTableManager get employees =>
      $$EmployeesTableTableManager(_db.attachedDatabase, _db.employees);
  $$OrdersTableTableManager get orders =>
      $$OrdersTableTableManager(_db.attachedDatabase, _db.orders);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db.attachedDatabase, _db.categories);
  $$ProductsTableTableManager get products =>
      $$ProductsTableTableManager(_db.attachedDatabase, _db.products);
  $$OrderItemsTableTableManager get orderItems =>
      $$OrderItemsTableTableManager(_db.attachedDatabase, _db.orderItems);
  $$OrderItemModifiersTableTableManager get orderItemModifiers =>
      $$OrderItemModifiersTableTableManager(
        _db.attachedDatabase,
        _db.orderItemModifiers,
      );
  $$OrderBatchesTableTableManager get orderBatches =>
      $$OrderBatchesTableTableManager(_db.attachedDatabase, _db.orderBatches);
  $$OrderBatchItemsTableTableManager get orderBatchItems =>
      $$OrderBatchItemsTableTableManager(
        _db.attachedDatabase,
        _db.orderBatchItems,
      );
  $$AuditLogsTableTableManager get auditLogs =>
      $$AuditLogsTableTableManager(_db.attachedDatabase, _db.auditLogs);
}
