// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'printers_dao.dart';

// ignore_for_file: type=lint
mixin _$PrintersDaoMixin on DatabaseAccessor<AppDatabase> {
  $PrintersTable get printers => attachedDatabase.printers;
  $CategoriesTable get categories => attachedDatabase.categories;
  $PrinterCategoriesTable get printerCategories =>
      attachedDatabase.printerCategories;
  PrintersDaoManager get managers => PrintersDaoManager(this);
}

class PrintersDaoManager {
  final _$PrintersDaoMixin _db;
  PrintersDaoManager(this._db);
  $$PrintersTableTableManager get printers =>
      $$PrintersTableTableManager(_db.attachedDatabase, _db.printers);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db.attachedDatabase, _db.categories);
  $$PrinterCategoriesTableTableManager get printerCategories =>
      $$PrinterCategoriesTableTableManager(
        _db.attachedDatabase,
        _db.printerCategories,
      );
}
