import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';

part 'sections_tables_dao.g.dart';

@DriftAccessor(tables: [Sections, TablesTb])
class SectionsTablesDao extends DatabaseAccessor<AppDatabase>
    with _$SectionsTablesDaoMixin {
  SectionsTablesDao(super.db);

  Stream<List<Section>> watchSections() =>
      (select(sections)..where((t) => t.isActive.equals(true))).watch();

  Stream<List<TablesTbData>> watchTablesBySection(String sectionId) {
    return (select(
      tablesTb,
    )..where((t) => t.sectionId.equals(sectionId))).watch();
  }

  Stream<List<TablesTbData>> watchAllTables() => select(tablesTb).watch();

  Future<TablesTbData?> getTable(String id) =>
      (select(tablesTb)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertSection(SectionsCompanion entry) =>
      into(sections).insert(entry);

  Future<bool> updateSection(SectionsCompanion entry) async {
    final rows = await (update(
      sections,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteSection(String id) =>
      (delete(sections)..where((t) => t.id.equals(id))).go();

  Future<int> insertTable(TablesTbCompanion entry) =>
      into(tablesTb).insert(entry);

  Future<bool> updateTable(TablesTbCompanion entry) async {
    final rows = await (update(
      tablesTb,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteTable(String id) =>
      (delete(tablesTb)..where((t) => t.id.equals(id))).go();

  Future<void> setOccupied(String tableId, bool occupied) {
    return (update(tablesTb)..where((t) => t.id.equals(tableId))).write(
      TablesTbCompanion(isOccupied: Value(occupied)),
    );
  }

  Future<List<TablesTbData>> allTables() => select(tablesTb).get();
}
