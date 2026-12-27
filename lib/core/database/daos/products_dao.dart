import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';

part 'products_dao.g.dart';

@DriftAccessor(tables: [Products, ModifierGroups, Modifiers])
class ProductsDao extends DatabaseAccessor<AppDatabase>
    with _$ProductsDaoMixin {
  ProductsDao(super.db);

  Stream<List<Product>> watchAll() => select(products).watch();

  Stream<List<Product>> watchByCategory(String categoryId) {
    return (select(products)..where(
          (t) => t.categoryId.equals(categoryId) & t.isActive.equals(true),
        ))
        .watch();
  }

  Stream<List<Product>> watchActive() =>
      (select(products)..where((t) => t.isActive.equals(true))).watch();

  Future<Product?> getById(String id) =>
      (select(products)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> insertProduct(ProductsCompanion entry) =>
      into(products).insert(entry);

  Future<bool> updateProduct(ProductsCompanion entry) async {
    final rows = await (update(
      products,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteProduct(String id) =>
      (delete(products)..where((t) => t.id.equals(id))).go();

  Future<void> bulkUpdatePriceByCategory(
    String categoryId,
    int deltaPiastres,
  ) async {
    final items = await (select(
      products,
    )..where((t) => t.categoryId.equals(categoryId))).get();
    await batch((b) {
      for (final p in items) {
        b.update(
          products,
          ProductsCompanion(price: Value(p.price + deltaPiastres)),
          where: (t) => t.id.equals(p.id),
        );
      }
    });
  }

  Stream<List<ModifierGroup>> watchGroupsForProduct(String productId) {
    return (select(
      modifierGroups,
    )..where((t) => t.productId.equals(productId))).watch();
  }

  Future<List<ModifierGroup>> groupsForProduct(String productId) {
    return (select(
      modifierGroups,
    )..where((t) => t.productId.equals(productId))).get();
  }

  Future<List<Modifier>> modifiersForGroup(String groupId) {
    return (select(modifiers)..where((t) => t.groupId.equals(groupId))).get();
  }

  Stream<List<Modifier>> watchModifiersForGroup(String groupId) {
    return (select(modifiers)..where((t) => t.groupId.equals(groupId))).watch();
  }

  Future<int> insertModifierGroup(ModifierGroupsCompanion entry) =>
      into(modifierGroups).insert(entry);

  Future<int> insertModifier(ModifiersCompanion entry) =>
      into(modifiers).insert(entry);

  Future<int> deleteModifierGroup(String id) =>
      (delete(modifierGroups)..where((t) => t.id.equals(id))).go();

  Future<int> deleteModifier(String id) =>
      (delete(modifiers)..where((t) => t.id.equals(id))).go();
}
