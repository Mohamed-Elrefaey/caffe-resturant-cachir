import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';

final activeCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(categoriesDaoProvider).watchActive();
});

final productsByCategoryProvider = StreamProvider.family<List<Product>, String>(
  (ref, categoryId) {
    return ref.watch(productsDaoProvider).watchByCategory(categoryId);
  },
);

final allActiveProductsProvider = StreamProvider<List<Product>>((ref) {
  return ref.watch(productsDaoProvider).watchActive();
});

final allProductsProvider = StreamProvider<List<Product>>((ref) {
  return ref.watch(productsDaoProvider).watchAll();
});

final modifierGroupsStreamForProductProvider =
    StreamProvider.family<List<ModifierGroup>, String>((ref, productId) {
      return ref.watch(productsDaoProvider).watchGroupsForProduct(productId);
    });

final modifiersStreamForGroupProvider =
    StreamProvider.family<List<Modifier>, String>((ref, groupId) {
      return ref.watch(productsDaoProvider).watchModifiersForGroup(groupId);
    });

final modifierGroupsForProductProvider =
    FutureProvider.family<List<ModifierGroup>, String>((ref, productId) {
      return ref.watch(productsDaoProvider).groupsForProduct(productId);
    });

final modifiersForGroupProvider = FutureProvider.family<List<Modifier>, String>(
  (ref, groupId) {
    return ref.watch(productsDaoProvider).modifiersForGroup(groupId);
  },
);
