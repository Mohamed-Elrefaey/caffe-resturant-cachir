import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/theme/app_colors.dart';
import '../../tables/application/tables_providers.dart';

const _uuid = Uuid();

class TablesTab extends ConsumerWidget {
  const TablesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectionsAsync = ref.watch(sectionsProvider);

    return Scaffold(
      body: sectionsAsync.when(
        data: (sections) {
          if (sections.isEmpty) {
            return const Center(
              child: Text('أضف قسمًا أولًا من تبويب الأقسام'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (final section in sections)
                _SectionTablesGroup(section: section),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final sections = sectionsAsync.value ?? [];
          if (sections.isEmpty) return;
          await _editDialog(context, ref, sections: sections);
        },
        icon: const Icon(Icons.add),
        label: const Text('طاولة جديدة'),
      ),
    );
  }
}

Future<void> _editDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<Section> sections,
  TablesTbData? table,
}) async {
  final nameController = TextEditingController(text: table?.name ?? '');
  final capacityController = TextEditingController(
    text: (table?.capacity ?? 4).toString(),
  );
  Section selectedSection = sections.firstWhere(
    (s) => s.id == table?.sectionId,
    orElse: () => sections.first,
  );

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(table == null ? 'طاولة جديدة' : 'تعديل الطاولة'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'اسم الطاولة'),
                  autofocus: true,
                ),
                TextField(
                  controller: capacityController,
                  decoration: const InputDecoration(labelText: 'السعة'),
                  keyboardType: TextInputType.number,
                ),
                DropdownButtonFormField<Section>(
                  initialValue: selectedSection,
                  decoration: const InputDecoration(labelText: 'القسم'),
                  items: [
                    for (final s in sections)
                      DropdownMenuItem(value: s, child: Text(s.name)),
                  ],
                  onChanged: (v) =>
                      setState(() => selectedSection = v ?? selectedSection),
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
  final dao = ref.read(sectionsTablesDaoProvider);
  final capacity = int.tryParse(capacityController.text.trim()) ?? 4;

  if (table == null) {
    await dao.insertTable(
      TablesTbCompanion.insert(
        id: _uuid.v4(),
        sectionId: selectedSection.id,
        name: nameController.text.trim(),
        capacity: Value(capacity),
      ),
    );
  } else {
    await dao.updateTable(
      TablesTbCompanion(
        id: Value(table.id),
        sectionId: Value(selectedSection.id),
        name: Value(nameController.text.trim()),
        capacity: Value(capacity),
      ),
    );
  }
}

class _SectionTablesGroup extends ConsumerWidget {
  const _SectionTablesGroup({required this.section});

  final Section section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tablesAsync = ref.watch(tablesForSectionProvider(section.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            section.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        tablesAsync.when(
          data: (tables) {
            if (tables.isEmpty) return const Text('لا توجد طاولات');
            return Column(
              children: [
                for (final t in tables)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      title: Text(t.name),
                      subtitle: Text('السعة: ${t.capacity}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () async {
                              final sections = await ref.read(
                                sectionsProvider.future,
                              );
                              if (!context.mounted) return;
                              await _editDialog(
                                context,
                                ref,
                                sections: sections,
                                table: t,
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.danger,
                            ),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('حذف الطاولة؟'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(false),
                                      child: const Text('إلغاء'),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.danger,
                                      ),
                                      onPressed: () =>
                                          Navigator.of(context).pop(true),
                                      child: const Text('حذف'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                await ref
                                    .read(sectionsTablesDaoProvider)
                                    .deleteTable(t.id);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('خطأ: $e'),
        ),
      ],
    );
  }
}
