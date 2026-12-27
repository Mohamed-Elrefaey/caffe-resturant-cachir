import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../tables/application/tables_providers.dart';

const _uuid = Uuid();

String _sectionTypeLabel(SectionType t) {
  switch (t) {
    case SectionType.indoor:
      return 'داخلي';
    case SectionType.outdoor:
      return 'خارجي';
    case SectionType.bar:
      return 'بار';
    case SectionType.terrace:
      return 'تراس';
  }
}

class SectionsTab extends ConsumerWidget {
  const SectionsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectionsAsync = ref.watch(sectionsProvider);

    return Scaffold(
      body: sectionsAsync.when(
        data: (sections) {
          if (sections.isEmpty) {
            return const Center(child: Text('لا توجد أقسام'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: sections.length,
            itemBuilder: (context, i) {
              final s = sections[i];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: ListTile(
                  title: Text(s.name),
                  subtitle: Text(_sectionTypeLabel(s.type)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editDialog(context, ref, section: s),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        onPressed: () => _confirmDelete(context, ref, s.id),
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
        label: const Text('قسم جديد'),
      ),
    );
  }

  Future<void> _editDialog(
    BuildContext context,
    WidgetRef ref, {
    Section? section,
  }) async {
    final nameController = TextEditingController(text: section?.name ?? '');
    SectionType type = section?.type ?? SectionType.indoor;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(section == null ? 'قسم جديد' : 'تعديل القسم'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'اسم القسم'),
                    autofocus: true,
                  ),
                  DropdownButtonFormField<SectionType>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'النوع'),
                    items: [
                      for (final t in SectionType.values)
                        DropdownMenuItem(
                          value: t,
                          child: Text(_sectionTypeLabel(t)),
                        ),
                    ],
                    onChanged: (v) => setState(() => type = v ?? type),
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
    if (section == null) {
      await dao.insertSection(
        SectionsCompanion.insert(
          id: _uuid.v4(),
          name: nameController.text.trim(),
          type: Value(type),
        ),
      );
    } else {
      await dao.updateSection(
        SectionsCompanion(
          id: Value(section.id),
          name: Value(nameController.text.trim()),
          type: Value(type),
        ),
      );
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
        title: const Text('حذف القسم؟'),
        content: const Text('لن يمكن التراجع عن هذا الإجراء.'),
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
      await ref.read(sectionsTablesDaoProvider).deleteSection(id);
    }
  }
}
