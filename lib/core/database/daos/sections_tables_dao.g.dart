// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sections_tables_dao.dart';

// ignore_for_file: type=lint
mixin _$SectionsTablesDaoMixin on DatabaseAccessor<AppDatabase> {
  $SectionsTable get sections => attachedDatabase.sections;
  $TablesTbTable get tablesTb => attachedDatabase.tablesTb;
  SectionsTablesDaoManager get managers => SectionsTablesDaoManager(this);
}

class SectionsTablesDaoManager {
  final _$SectionsTablesDaoMixin _db;
  SectionsTablesDaoManager(this._db);
  $$SectionsTableTableManager get sections =>
      $$SectionsTableTableManager(_db.attachedDatabase, _db.sections);
  $$TablesTbTableTableManager get tablesTb =>
      $$TablesTbTableTableManager(_db.attachedDatabase, _db.tablesTb);
}
