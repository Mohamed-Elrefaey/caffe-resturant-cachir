import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../../menu/application/menu_providers.dart';
import 'modifier_groups_dialog.dart';

const _uuid = Uuid();

class ProductsTab extends ConsumerWidget {
  const ProductsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(allProductsProvider);
    final categories =
        ref.watch(_allCategoriesProvider).value ?? const <Category>[];

    return Scaffold(
      body: productsAsync.when(
        data: (products) {
          if (products.isEmpty) {
            return const Center(child: Text('لا توجد منتجات'));
          }
          final known = {for (final c in categories) c.id};
          final orphans = products
              .where((p) => !known.contains(p.categoryId))
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: [
              for (final c in categories)
                _CategoryGroup(
                  title: '${c.icon} ${c.name}'.trim(),
                  inactive: !c.isActive,
                  products: products
                      .where((p) => p.categoryId == c.id)
                      .toList(),
                  tile: (p) => _productTile(context, ref, p),
                ),
              if (orphans.isNotEmpty)
                _CategoryGroup(
                  title: 'بدون فئة',
                  inactive: false,
                  products: orphans,
                  tile: (p) => _productTile(context, ref, p),
                ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
      floatingActionButton: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'bulk',
            onPressed: () => _bulkPriceDialog(context, ref),
            icon: const Icon(Icons.price_change_outlined),
            label: const Text('تحديث جماعي للأسعار'),
          ),
          const SizedBox(width: 12),
          FloatingActionButton.extended(
            heroTag: 'add',
            onPressed: () => _editDialog(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('منتج جديد'),
          ),
        ],
      ),
    );
  }

  Widget _productTile(BuildContext context, WidgetRef ref, Product p) =>
      ListTile(
        title: Text(p.name),
        subtitle: Text(formatMoney(p.price)),
        leading: Switch(
          value: p.isActive,
          onChanged: (v) => ref
              .read(productsDaoProvider)
              .updateProduct(
                ProductsCompanion(id: Value(p.id), isActive: Value(v)),
              ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.tune),
              tooltip: 'المودفايرز',
              onPressed: () => showModifierGroupsDialog(context, product: p),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _editDialog(context, ref, product: p),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
              onPressed: () => _confirmDelete(context, ref, p.id),
            ),
          ],
        ),
      );

  Future<void> _editDialog(
    BuildContext context,
    WidgetRef ref, {
    Product? product,
  }) async {
    final categories = await ref.read(activeCategoriesProvider.future);
    if (categories.isEmpty) return;
    if (!context.mounted) return;

    final nameController = TextEditingController(text: product?.name ?? '');
    final descController = TextEditingController(
      text: product?.description ?? '',
    );
    final priceController = TextEditingController(
      text: product != null ? (product.price / 100).toStringAsFixed(2) : '',
    );
    final costController = TextEditingController(
      text: product != null ? (product.cost / 100).toStringAsFixed(2) : '0',
    );
    final prepController = TextEditingController(
      text: (product?.preparationTime ?? 0).toString(),
    );
    var selectedCategory = categories.firstWhere(
      (c) => c.id == product?.categoryId,
      orElse: () => categories.first,
    );
    bool isActive = product?.isActive ?? true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(product == null ? 'منتج جديد' : 'تعديل المنتج'),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(labelText: 'الاسم'),
                        autofocus: true,
                      ),
                      TextField(
                        controller: descController,
                        decoration: const InputDecoration(labelText: 'الوصف'),
                        maxLines: 2,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: priceController,
                              decoration: const InputDecoration(
                                labelText: 'السعر (جنيه)',
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: costController,
                              decoration: const InputDecoration(
                                labelText: 'التكلفة (جنيه)',
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      TextField(
                        controller: prepController,
                        decoration: const InputDecoration(
                          labelText: 'زمن التحضير (دقيقة)',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                      DropdownButtonFormField<dynamic>(
                        initialValue: selectedCategory,
                        decoration: const InputDecoration(labelText: 'الفئة'),
                        items: [
                          for (final c in categories)
                            DropdownMenuItem(value: c, child: Text(c.name)),
                        ],
                        onChanged: (v) => setState(
                          () => selectedCategory = v ?? selectedCategory,
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('مفعّل'),
                        value: isActive,
                        onChanged: (v) => setState(() => isActive = v),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || nameController.text.trim().isEmpty) return;
    final price = ((double.tryParse(priceController.text.trim()) ?? 0) * 100)
        .round();
    final cost = ((double.tryParse(costController.text.trim()) ?? 0) * 100)
        .round();
    final prep = int.tryParse(prepController.text.trim()) ?? 0;
    final dao = ref.read(productsDaoProvider);

    if (product == null) {
      await dao.insertProduct(
        ProductsCompanion.insert(
          id: _uuid.v4(),
          categoryId: selectedCategory.id,
          name: nameController.text.trim(),
          description: Value(descController.text.trim()),
          price: price,
          cost: Value(cost),
          preparationTime: Value(prep),
          isActive: Value(isActive),
        ),
      );
    } else {
      await dao.updateProduct(
        ProductsCompanion(
          id: Value(product.id),
          categoryId: Value(selectedCategory.id),
          name: Value(nameController.text.trim()),
          description: Value(descController.text.trim()),
          price: Value(price),
          cost: Value(cost),
          preparationTime: Value(prep),
          isActive: Value(isActive),
        ),
      );
      if (price != product.price) {
        await ref
            .read(ordersDaoProvider)
            .logAudit(
              employeeId: ref.read(authProvider).employee?.id,
              action: 'price_change',
              details:
                  '${product.name}: ${formatMoney(product.price)} → ${formatMoney(price)}',
            );
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المنتج؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(productsDaoProvider).deleteProduct(id);
    }
  }

  Future<void> _bulkPriceDialog(BuildContext context, WidgetRef ref) async {
    final categories = await ref.read(activeCategoriesProvider.future);
    if (categories.isEmpty) return;
    if (!context.mounted) return;

    var selectedCategory = categories.first;
    final deltaController = TextEditingController(text: '0');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('تحديث جماعي للأسعار'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(labelText: 'الفئة'),
                    items: [
                      for (final c in categories)
                        DropdownMenuItem(value: c, child: Text(c.name)),
                    ],
                    onChanged: (v) => setState(
                      () => selectedCategory = v ?? selectedCategory,
                    ),
                  ),
                  TextField(
                    controller: deltaController,
                    decoration: const InputDecoration(
                      labelText: 'التغيير (جنيه، موجب أو سالب)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('تطبيق'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;
    final delta = ((double.tryParse(deltaController.text.trim()) ?? 0) * 100)
        .round();
    if (delta == 0) return;
    await ref
        .read(productsDaoProvider)
        .bulkUpdatePriceByCategory(selectedCategory.id, delta);
    await ref
        .read(ordersDaoProvider)
        .logAudit(
          employeeId: ref.read(authProvider).employee?.id,
          action: 'price_change',
          details:
              '${selectedCategory.name}: ${delta > 0 ? '+' : ''}${formatMoney(delta)}',
        );
  }
}

final _allCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoriesDaoProvider).watchAll(),
);

/// One category with its products, collapsible.
class _CategoryGroup extends StatelessWidget {
  const _CategoryGroup({
    required this.title,
    required this.inactive,
    required this.products,
    required this.tile,
  });

  final String title;
  final bool inactive;
  final List<Product> products;
  final Widget Function(Product) tile;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 6),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      initiallyExpanded: true,
      shape: const Border(),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(
        '${products.length} منتج${inactive ? ' • فئة غير نشطة' : ''}',
      ),
      children: products.isEmpty
          ? const [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text('لا توجد منتجات في هذه الفئة'),
              ),
            ]
          : [
              for (final (i, p) in products.indexed) ...[
                if (i > 0) const Divider(height: 1),
                tile(p),
              ],
            ],
    ),
  );
}
