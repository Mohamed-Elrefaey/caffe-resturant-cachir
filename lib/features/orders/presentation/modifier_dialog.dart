import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/database.dart';
import '../../../core/utils/money.dart';
import '../../menu/application/menu_providers.dart';
import '../../printing/print_models.dart';

class SelectedModifier {
  final String name;
  final int extraPrice;

  /// ModifierKindName.choice (single-select group, e.g. size) or .extra.
  final String kind;
  SelectedModifier(this.name, this.extraPrice, this.kind);
}

class ModifierSelectionResult {
  final List<SelectedModifier> modifiers;
  final String notes;
  ModifierSelectionResult(this.modifiers, this.notes);
}

/// Shows the modifier-selection dialog for a product. Returns null if the
/// user cancels, or a result with the chosen modifiers + item notes.
Future<ModifierSelectionResult?> showModifierDialog(
  BuildContext context, {
  required Product product,
  required List<ModifierGroup> groups,
}) {
  return showDialog<ModifierSelectionResult>(
    context: context,
    builder: (context) => _ModifierDialog(product: product, groups: groups),
  );
}

class _ModifierDialog extends ConsumerStatefulWidget {
  const _ModifierDialog({required this.product, required this.groups});

  final Product product;
  final List<ModifierGroup> groups;

  @override
  ConsumerState<_ModifierDialog> createState() => _ModifierDialogState();
}

class _ModifierDialogState extends ConsumerState<_ModifierDialog> {
  // groupId -> set of selected modifier ids
  final Map<String, Set<String>> _selected = {};
  final TextEditingController _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  bool _isSatisfied(ModifierGroup group) {
    if (!group.isRequired) return true;
    return (_selected[group.id]?.isNotEmpty ?? false);
  }

  void _toggle(ModifierGroup group, Modifier modifier) {
    setState(() {
      final set = _selected.putIfAbsent(group.id, () => {});
      if (group.maxSelections <= 1) {
        set
          ..clear()
          ..add(modifier.id);
      } else {
        if (set.contains(modifier.id)) {
          set.remove(modifier.id);
        } else if (set.length < group.maxSelections) {
          set.add(modifier.id);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final allSatisfied = widget.groups.every(_isSatisfied);

    return AlertDialog(
      title: Text(widget.product.name),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final group in widget.groups) ...[
                Row(
                  children: [
                    Text(
                      group.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (group.isRequired) const Gap(4),
                    if (group.isRequired)
                      const Text('*', style: TextStyle(color: Colors.red)),
                    const Spacer(),
                    Text(
                      group.maxSelections <= 1
                          ? 'اختر واحد'
                          : 'اختر حتى ${group.maxSelections}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final modifiersAsync = ref.watch(
                      modifiersForGroupProvider(group.id),
                    );
                    return modifiersAsync.when(
                      data: (modifiers) => Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final m in modifiers)
                            FilterChip(
                              label: Text(
                                m.extraPrice > 0
                                    ? '${m.name} (+${formatMoney(m.extraPrice)})'
                                    : m.name,
                              ),
                              selected:
                                  _selected[group.id]?.contains(m.id) ?? false,
                              onSelected: (_) => _toggle(group, m),
                            ),
                        ],
                      ),
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(),
                      ),
                      error: (_, _) => const Text('تعذر تحميل الخيارات'),
                    );
                  },
                ),
                const Gap(12),
              ],
              TextField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات (اختياري)',
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: allSatisfied
              ? () async {
                  final chosen = <SelectedModifier>[];
                  for (final group in widget.groups) {
                    final ids = _selected[group.id] ?? {};
                    if (ids.isEmpty) continue;
                    final modifiers = await ref.read(
                      modifiersForGroupProvider(group.id).future,
                    );
                    for (final m in modifiers) {
                      if (ids.contains(m.id)) {
                        chosen.add(
                          SelectedModifier(
                            m.name,
                            m.extraPrice,
                            group.maxSelections == 1
                                ? ModifierKindName.choice
                                : ModifierKindName.extra,
                          ),
                        );
                      }
                    }
                  }
                  if (!context.mounted) return;
                  Navigator.of(context).pop(
                    ModifierSelectionResult(
                      chosen,
                      _notesController.text.trim(),
                    ),
                  );
                }
              : null,
          child: const Text('إضافة للطلب'),
        ),
      ],
    );
  }
}
