import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../menu/application/menu_providers.dart';

const _uuid = Uuid();

const _colorSwatches = <int>[
  0xFFC9A84C,
  0xFFE0B03F,
  0xFFE0554E,
  0xFF4C9DC9,
  0xFF3FB27F,
  0xFF9B59B6,
];

class CategoriesTab extends ConsumerWidget {
  const CategoriesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(activeCategoriesProvider);

    return Scaffold(
      body: categoriesAsync.when(
        data: (categories) {
          if (categories.isEmpty) {
            return const Center(child: Text('لا توجد فئات'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: categories.length,
            itemBuilder: (context, i) {
              final c = categories[i];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(c.color).withValues(alpha: 0.2),
                    child: Text(c.icon),
                  ),
                  title: Text(c.name),
                  subtitle: Text(
                    '${_deptName(c.department)}  ·  ترتيب: ${c.displayOrder}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editDialog(context, ref, category: c),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        onPressed: () => _confirmDelete(context, ref, c.id),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('فئة جديدة'),
      ),
    );
  }

  Future<void> _editDialog(
    BuildContext context,
    WidgetRef ref, {
    Category? category,
  }) async {
    final nameController = TextEditingController(text: category?.name ?? '');
    final iconController = TextEditingController(text: category?.icon ?? '🍽️');
    final orderController = TextEditingController(
      text: (category?.displayOrder ?? 0).toString(),
    );
    int color = category?.color ?? _colorSwatches.first;
    CategoryDepartment dept =
        category?.department ?? CategoryDepartment.general;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(category == null ? 'فئة جديدة' : 'تعديل الفئة'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'اسم الفئة'),
                    autofocus: true,
                  ),
                  TextField(
                    controller: iconController,
                    decoration: const InputDecoration(
                      labelText: 'رمز تعبيري (إيموجي)',
                    ),
                  ),
                  TextField(
                    controller: orderController,
                    decoration: const InputDecoration(labelText: 'ترتيب العرض'),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),
                  // Department selector
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'القسم (للتوجيه للطباعة)',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<CategoryDepartment>(
                    segments: const [
                      ButtonSegment(
                        value: CategoryDepartment.kitchen,
                        label: Text('مطبخ'),
                        icon: Icon(Icons.restaurant),
                      ),
                      ButtonSegment(
                        value: CategoryDepartment.bar,
                        label: Text('بار'),
                        icon: Icon(Icons.local_bar),
                      ),
                      ButtonSegment(
                        value: CategoryDepartment.general,
                        label: Text('عام'),
                        icon: Icon(Icons.category),
                      ),
                    ],
                    selected: {dept},
                    onSelectionChanged: (s) => setState(() => dept = s.first),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final c in _colorSwatches)
                        GestureDetector(
                          onTap: () => setState(() => color = c),
                          child: CircleAvatar(
                            backgroundColor: Color(c),
                            radius: 16,
                            child: color == c
                                ? const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 16,
                                  )
                                : null,
                          ),
                        ),
                    ],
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
                  child: const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || nameController.text.trim().isEmpty) return;
    final dao = ref.read(categoriesDaoProvider);
    final order = int.tryParse(orderController.text.trim()) ?? 0;
    final iconVal = iconController.text.trim().isEmpty
        ? '🍽️'
        : iconController.text.trim();

    if (category == null) {
      await dao.insertCategory(
        CategoriesCompanion.insert(
          id: _uuid.v4(),
          name: nameController.text.trim(),
          icon: Value(iconVal),
          color: Value(color),
          displayOrder: Value(order),
          department: Value(dept),
        ),
      );
    } else {
      await dao.updateCategory(
        CategoriesCompanion(
          id: Value(category.id),
          name: Value(nameController.text.trim()),
          icon: Value(iconVal),
          color: Value(color),
          displayOrder: Value(order),
          department: Value(dept),
        ),
      );
    }
  }

  String _deptName(CategoryDepartment d) => switch (d) {
    CategoryDepartment.kitchen => '🍳 مطبخ',
    CategoryDepartment.bar => '🍹 بار',
    CategoryDepartment.general => '📦 عام',
  };

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الفئة؟'),
        content: const Text('سيؤثر هذا على المنتجات المرتبطة بها.'),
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
      await ref.read(categoriesDaoProvider).deleteCategory(id);
    }
  }
}
