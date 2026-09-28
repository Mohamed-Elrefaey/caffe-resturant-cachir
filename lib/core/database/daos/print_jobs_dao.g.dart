// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'print_jobs_dao.dart';

// ignore_for_file: type=lint
mixin _$PrintJobsDaoMixin on DatabaseAccessor<AppDatabase> {
  $PrintJobsTable get printJobs => attachedDatabase.printJobs;
  PrintJobsDaoManager get managers => PrintJobsDaoManager(this);
}

class PrintJobsDaoManager {
  final _$PrintJobsDaoMixin _db;
  PrintJobsDaoManager(this._db);
  $$PrintJobsTableTableManager get printJobs =>
      $$PrintJobsTableTableManager(_db.attachedDatabase, _db.printJobs);
}
