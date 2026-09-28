// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reservations_dao.dart';

// ignore_for_file: type=lint
mixin _$ReservationsDaoMixin on DatabaseAccessor<AppDatabase> {
  $SectionsTable get sections => attachedDatabase.sections;
  $TablesTbTable get tablesTb => attachedDatabase.tablesTb;
  $ReservationsTable get reservations => attachedDatabase.reservations;
  ReservationsDaoManager get managers => ReservationsDaoManager(this);
}

class ReservationsDaoManager {
  final _$ReservationsDaoMixin _db;
  ReservationsDaoManager(this._db);
  $$SectionsTableTableManager get sections =>
      $$SectionsTableTableManager(_db.attachedDatabase, _db.sections);
  $$TablesTbTableTableManager get tablesTb =>
      $$TablesTbTableTableManager(_db.attachedDatabase, _db.tablesTb);
  $$ReservationsTableTableManager get reservations =>
      $$ReservationsTableTableManager(_db.attachedDatabase, _db.reservations);
}
