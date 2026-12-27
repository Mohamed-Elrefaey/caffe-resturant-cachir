import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../menu/application/menu_providers.dart';

const _uuid = Uuid();

Future<void> showModifierGroupsDialog(
  BuildContext context, {
  required Product product,
}) {
  return showDialog(
    context: context,
    builder: (context) => _ModifierGroupsDialog(product: product),
  );
}

class _ModifierGroupsDialog extends ConsumerWidget {
  const _ModifierGroupsDialog({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupsAsync = ref.watch(
      modifierGroupsStreamForProductProvider(product.id),
    );

    return AlertDialog(
      title: Text('مودفايرز: ${product.name}'),
      content: SizedBox(
        width: 420,
        child: groupsAsync.when(
          data: (groups) {
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final g in groups) _GroupCard(group: g),
                  const Gap(8),
                  OutlinedButton.icon(
                    onPressed: () => _addGroupDialog(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('مجموعة جديدة'),
                  ),
                ],
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('خطأ: $e'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }

  Future<void> _addGroupDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    bool isRequired = false;
    int maxSelections = 1;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('مجموعة مودفايرز جديدة'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'اسم المجموعة (مثال: الحجم)',
                    ),
                    autofocus: true,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('إجباري'),
                    value: isRequired,
                    onChanged: (v) => setState(() => isRequired = v),
                  ),
                  Row(
                    children: [
                      const Text('الحد الأقصى للاختيارات'),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: maxSelections > 1
                            ? () => setState(() => maxSelections--)
                            : null,
                      ),
                      Text('$maxSelections'),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => setState(() => maxSelections++),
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
                  child: const Text('إضافة'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || nameController.text.trim().isEmpty) return;
    await ref
        .read(productsDaoProvider)
        .insertModifierGroup(
          ModifierGroupsCompanion.insert(
            id: _uuid.v4(),
            productId: product.id,
            name: nameController.text.trim(),
            isRequired: Value(isRequired),
            maxSelections: Value(maxSelections),
          ),
        );
  }
}

class _GroupCard extends ConsumerWidget {
  const _GroupCard({required this.group});

  final ModifierGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${group.name} ${group.isRequired ? '(إجباري)' : ''}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                    size: 18,
                  ),
                  onPressed: () => ref
                      .read(productsDaoProvider)
                      .deleteModifierGroup(group.id),
                ),
              ],
            ),
            Consumer(
              builder: (context, ref, _) {
                final modifiersAsync = ref.watch(
                  modifiersStreamForGroupProvider(group.id),
                );
                return modifiersAsync.when(
                  data: (modifiers) => Column(
                    children: [
                      for (final m in modifiers)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(m.name),
                          subtitle: m.extraPrice > 0
                              ? Text('+${formatMoney(m.extraPrice)}')
                              : null,
                          trailing: IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () => ref
                                .read(productsDaoProvider)
                                .deleteModifier(m.id),
                          ),
                        ),
                    ],
                  ),
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('خطأ: $e'),
                );
              },
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => _addModifierDialog(context, ref),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('إضافة خيار'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addModifierDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    final priceController = TextEditingController(text: '0');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('خيار جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'الاسم (مثال: كبير)',
              ),
              autofocus: true,
            ),
            TextField(
              controller: priceController,
              decoration: const InputDecoration(labelText: 'سعر إضافي (جنيه)'),
              keyboardType: TextInputType.number,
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
            child: const Text('إضافة'),
          ),
        ],
      ),
    );

    if (confirmed != true || nameController.text.trim().isEmpty) return;
    final extraPrice =
        ((double.tryParse(priceController.text.trim()) ?? 0) * 100).round();
    await ref
        .read(productsDaoProvider)
        .insertModifier(
          ModifiersCompanion.insert(
            id: _uuid.v4(),
            groupId: group.id,
            name: nameController.text.trim(),
            extraPrice: Value(extraPrice),
          ),
        );
  }
}
