import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'printers_dao.g.dart';

@DriftAccessor(tables: [Printers, PrinterCategories, Categories])
class PrintersDao extends DatabaseAccessor<AppDatabase>
    with _$PrintersDaoMixin {
  PrintersDao(super.db);

  // ── Printers ──────────────────────────────────────────────────────────────

  Stream<List<Printer>> watchAll() =>
      (select(printers)..orderBy([(t) => OrderingTerm.asc(t.displayOrder)]))
          .watch();

  Stream<List<Printer>> watchActive() => (select(printers)
        ..where((t) => t.isActive.isValue(true))
        ..orderBy([(t) => OrderingTerm.asc(t.displayOrder)]))
      .watch();

  Future<List<Printer>> getAll() =>
      (select(printers)..orderBy([(t) => OrderingTerm.asc(t.displayOrder)]))
          .get();

  Future<Printer?> getById(String id) =>
      (select(printers)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Returns the first active printer of a given type, or null.
  Future<Printer?> getByType(PrinterType type) =>
      (select(printers)
            ..where((t) =>
                t.type.equalsValue(type) & t.isActive.isValue(true))
            ..limit(1))
          .getSingleOrNull();

  Future<void> insertPrinter(PrintersCompanion entry) =>
      into(printers).insert(entry);

  Future<void> updatePrinter(PrintersCompanion entry) =>
      (update(printers)..where((t) => t.id.equals(entry.id.value)))
          .write(entry);

  Future<void> deletePrinter(String id) async {
    await (delete(printerCategories)
          ..where((t) => t.printerId.equals(id)))
        .go();
    await (delete(printers)..where((t) => t.id.equals(id))).go();
  }

  // ── PrinterCategories ─────────────────────────────────────────────────────

  Future<List<String>> categoriesForPrinter(String printerId) async {
    final rows = await (select(printerCategories)
          ..where((t) => t.printerId.equals(printerId)))
        .get();
    return rows.map((r) => r.categoryId).toList();
  }

  Stream<List<String>> watchCategoriesForPrinter(String printerId) =>
      (select(printerCategories)
            ..where((t) => t.printerId.equals(printerId)))
          .watch()
          .map((rows) => rows.map((r) => r.categoryId).toList());

  /// Returns map: categoryId → printer system name (for category printers only).
  Future<Map<String, String>> categoryPrinterMap() async {
    final allPrinters = await (select(printers)
          ..where((t) =>
              t.type.equalsValue(PrinterType.category) &
              t.isActive.isValue(true)))
        .get();
    final result = <String, String>{};
    for (final p in allPrinters) {
      final catIds = await categoriesForPrinter(p.id);
      for (final catId in catIds) {
        result[catId] = p.systemName;
      }
    }
    return result;
  }

  Future<void> setPrinterCategories(
      String printerId, List<String> categoryIds) async {
    await (delete(printerCategories)
          ..where((t) => t.printerId.equals(printerId)))
        .go();
    for (final catId in categoryIds) {
      await into(printerCategories).insert(
        PrinterCategoriesCompanion.insert(
          printerId: printerId,
          categoryId: catId,
        ),
      );
    }
  }
}
