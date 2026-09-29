import 'package:drift/drift.dart' show Value;
import '../../../core/widgets/toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:printing/printing.dart' as os_print;
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../menu/application/menu_providers.dart';
import 'print_jobs_screen.dart';

// ── Providers ─────────────────────────────────────────────────────────────────

final _allPrintersProvider = StreamProvider<List<Printer>>((ref) {
  return ref.watch(printersDaoProvider).watchAll();
});

// ── Main Screen ───────────────────────────────────────────────────────────────

class PrintersScreen extends ConsumerWidget {
  const PrintersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printersAsync = ref.watch(_allPrintersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الطابعات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.receipt_long),
            label: const Text('سجل الطباعة'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrintJobsScreen()),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.history),
            label: const Text('سجل العمليات'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AuditLogScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _PrintModeHeader(),
          const Divider(height: 1),
          Expanded(
            child: printersAsync.when(
              data: (printers) => printers.isEmpty
                  ? _EmptyPrinters(
                      onAdd: () => _showPrinterForm(context, ref, null))
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: printers.length,
                      separatorBuilder: (_, _) => const Gap(8),
                      itemBuilder: (ctx, i) => _PrinterCard(
                        printer: printers[i],
                        onEdit: () =>
                            _showPrinterForm(ctx, ref, printers[i]),
                        onDelete: () =>
                            _confirmDelete(ctx, ref, printers[i]),
                      ),
                    ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showPrinterForm(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('إضافة طابعة'),
      ),
    );
  }

  Future<void> _showPrinterForm(
      BuildContext context, WidgetRef ref, Printer? existing) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PrinterFormDialog(existing: existing),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Printer printer) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الطابعة'),
        content: Text('هل تريد حذف "${printer.name}"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(printersDaoProvider).deletePrinter(printer.id);
    }
  }
}

// ── Print Mode Header ─────────────────────────────────────────────────────────

class _PrintModeHeader extends ConsumerWidget {
  const _PrintModeHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final mode = settings.effectivePrintMode;

    final labels = {
      PrintMode.mainPrinter: 'وضع 1 — طابعة رئيسية واحدة',
      PrintMode.threePrinters: 'وضع 2 — ثلاث طابعات (عميل + مطبخ + بار)',
      PrintMode.categoryBased: 'وضع 3 — طابعات لكل كاتيجوري',
    };
    final descriptions = {
      PrintMode.mainPrinter:
          'طابعة واحدة تطبع ريسيت المطبخ وريسيت البار وفاتورة العميل.',
      PrintMode.threePrinters: 'طابعة للعميل، طابعة للمطبخ، وطابعة للبار.',
      PrintMode.categoryBased:
          'عميل + مطبخ رئيسي + بار رئيسي + طابعات إضافية لكل كاتيجوري.',
    };

    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.print_outlined),
          const Gap(10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(labels[mode] ?? '',
                    style: Theme.of(context).textTheme.titleSmall),
                Text(descriptions[mode] ?? '',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _showModeSelector(context, ref, mode),
            child: const Text('تغيير الوضع'),
          ),
        ],
      ),
    );
  }

  Future<void> _showModeSelector(
      BuildContext context, WidgetRef ref, PrintMode current) async {
    final selected = await showDialog<PrintMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختر وضع الطباعة'),
        children: [
          _ModeOption(
            mode: PrintMode.mainPrinter,
            selected: current,
            title: 'وضع 1 — طابعة رئيسية واحدة',
            subtitle: 'طابعة واحدة لكل شيء',
          ),
          _ModeOption(
            mode: PrintMode.threePrinters,
            selected: current,
            title: 'وضع 2 — ثلاث طابعات',
            subtitle: 'عميل + مطبخ + بار',
          ),
          _ModeOption(
            mode: PrintMode.categoryBased,
            selected: current,
            title: 'وضع 3 — طابعات للكاتيجوري',
            subtitle:
                'عميل + مطبخ رئيسي + بار رئيسي + طابعات إضافية لكل كاتيجوري',
          ),
        ],
      ),
    );
    if (selected != null && context.mounted) {
      final s = ref.read(settingsProvider);
      await ref
          .read(settingsProvider.notifier)
          .update(s.copyWith(printMode: selected.name));
    }
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.mode,
    required this.selected,
    required this.title,
    required this.subtitle,
  });

  final PrintMode mode;
  final PrintMode selected;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return SimpleDialogOption(
      onPressed: () => Navigator.of(context).pop(mode),
      child: Row(
        children: [
          Icon(
            mode == selected
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
            color: mode == selected ? AppColors.gold : null,
          ),
          const Gap(10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: Theme.of(context).textTheme.bodyMedium),
                Text(subtitle,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Printer Card ──────────────────────────────────────────────────────────────

class _PrinterCard extends ConsumerWidget {
  const _PrinterCard({
    required this.printer,
    required this.onEdit,
    required this.onDelete,
  });

  final Printer printer;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typeLabel = _typeLabel(printer.type);
    final typeColor = _typeColor(printer.type);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                typeLabel,
                style: TextStyle(
                    color: typeColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12),
              ),
            ),
            const Gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(printer.name,
                      style: Theme.of(context).textTheme.titleSmall),
                  if (printer.systemName.isNotEmpty)
                    Text(printer.systemName,
                        style: Theme.of(context).textTheme.bodySmall),
                  if (printer.type == PrinterType.category)
                    _CategoryChips(printerId: printer.id),
                ],
              ),
            ),
            if (!printer.isActive)
              const Chip(
                  label: Text('غير نشطة'),
                  backgroundColor: Colors.grey),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              color: AppColors.danger,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }

  String _typeLabel(PrinterType t) => switch (t) {
        PrinterType.customer => 'عميل',
        PrinterType.mainKitchen => 'مطبخ رئيسي',
        PrinterType.mainBar => 'بار رئيسي',
        PrinterType.category => 'كاتيجوري',
      };

  Color _typeColor(PrinterType t) => switch (t) {
        PrinterType.customer => Colors.blue,
        PrinterType.mainKitchen => Colors.orange,
        PrinterType.mainBar => Colors.purple,
        PrinterType.category => Colors.green,
      };
}

// ── Category Chips (for category-type printers) ───────────────────────────────

class _CategoryChips extends ConsumerWidget {
  const _CategoryChips({required this.printerId});
  final String printerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idsAsync = ref.watch(_catIdsProvider(printerId));
    final catsAsync = ref.watch(activeCategoriesProvider);

    return idsAsync.when(
      data: (ids) => catsAsync.when(
        data: (cats) {
          final matched =
              cats.where((c) => ids.contains(c.id)).toList();
          if (matched.isEmpty) {
            return Text('لا كاتيجوري مرتبطة',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.grey));
          }
          return Wrap(
            spacing: 4,
            runSpacing: 2,
            children: [
              for (final c in matched)
                Chip(
                  materialTapTargetSize:
                      MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  label: Text('${c.icon} ${c.name}',
                      style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          );
        },
        loading: () => const SizedBox(),
        error: (_, _) => const SizedBox(),
      ),
      loading: () => const SizedBox(),
      error: (_, _) => const SizedBox(),
    );
  }
}

// Provider for category IDs of a specific printer.
final _catIdsProvider =
    StreamProvider.family<List<String>, String>((ref, printerId) {
  return ref.watch(printersDaoProvider).watchCategoriesForPrinter(printerId);
});

// ── Printer Form Dialog ───────────────────────────────────────────────────────

class _PrinterFormDialog extends ConsumerStatefulWidget {
  const _PrinterFormDialog({this.existing});
  final Printer? existing;

  @override
  ConsumerState<_PrinterFormDialog> createState() =>
      _PrinterFormDialogState();
}

class _PrinterFormDialogState extends ConsumerState<_PrinterFormDialog> {
  final _nameCtrl = TextEditingController();
  final _sysNameCtrl = TextEditingController();
  PrinterType _type = PrinterType.mainKitchen;
  bool _isActive = true;
  int _paperWidth = 80;
  List<String> _selectedCatIds = [];
  List<os_print.Printer> _osPrinters = [];
  bool _loadingPrinters = true;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final p = widget.existing!;
      _nameCtrl.text = p.name;
      _sysNameCtrl.text = p.systemName;
      _type = p.type;
      _isActive = p.isActive;
      _paperWidth = p.paperWidth;
      _loadCats(p.id);
    }
    _loadOsPrinters();
  }

  Future<void> _loadOsPrinters() async {
    try {
      final list = await os_print.Printing.listPrinters();
      if (mounted) {
        setState(() {
          _osPrinters = list;
          _loadingPrinters = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPrinters = false);
    }
  }

  Future<void> _loadCats(String printerId) async {
    final ids =
        await ref.read(printersDaoProvider).categoriesForPrinter(printerId);
    if (mounted) setState(() => _selectedCatIds = ids);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _sysNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      showToast(context, 'أدخل اسم الطابعة', kind: ToastKind.warning);
      return;
    }
    final dao = ref.read(printersDaoProvider);
    final id = widget.existing?.id ?? const Uuid().v4();

    final entry = PrintersCompanion(
      id: Value(id),
      name: Value(name),
      type: Value(_type),
      systemName: Value(_sysNameCtrl.text.trim()),
      isActive: Value(_isActive),
      paperWidth: Value(_paperWidth),
    );

    if (widget.existing == null) {
      await dao.insertPrinter(entry);
    } else {
      await dao.updatePrinter(entry);
    }
    if (_type == PrinterType.category) {
      await dao.setPrinterCategories(id, _selectedCatIds);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final catsAsync = ref.watch(activeCategoriesProvider);

    return AlertDialog(
      title:
          Text(widget.existing != null ? 'تعديل الطابعة' : 'إضافة طابعة'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم الطابعة',
                  hintText: 'مثال: Pizza Printer',
                ),
                autofocus: true,
              ),
              const Gap(14),
              Text('نوع الطابعة',
                  style: Theme.of(context).textTheme.labelMedium),
              const Gap(6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final t in PrinterType.values)
                    ChoiceChip(
                      label: Text(_typeName(t)),
                      selected: _type == t,
                      onSelected: (_) => setState(() => _type = t),
                    ),
                ],
              ),
              const Gap(14),
              Text('الطابعة من النظام',
                  style: Theme.of(context).textTheme.labelMedium),
              const Gap(6),
              if (_loadingPrinters)
                const LinearProgressIndicator()
              else if (_osPrinters.isNotEmpty)
                DropdownButtonFormField<String>(
                  // Rebuild when the name is typed manually, since
                  // initialValue is only read once.
                  key: ValueKey(_sysNameCtrl.text),
                  initialValue: _osPrinters
                          .any((p) => p.name == _sysNameCtrl.text)
                      ? _sysNameCtrl.text
                      : null,
                  hint: const Text('اختر طابعة'),
                  items: [
                    for (final p in _osPrinters)
                      DropdownMenuItem(
                        value: p.name,
                        child: Row(children: [
                          if (p.isDefault)
                            const Icon(Icons.star,
                                size: 14, color: Colors.amber),
                          if (p.isDefault) const Gap(4),
                          Text(p.name),
                        ]),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _sysNameCtrl.text = v);
                    }
                  },
                ),
              const Gap(6),
              TextField(
                controller: _sysNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'أو اكتب اسم الطابعة يدوياً',
                  isDense: true,
                ),
              ),
              const Gap(14),
              Text('عرض ورق الطابعة',
                  style: Theme.of(context).textTheme.labelMedium),
              const Gap(6),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 80, label: Text('80 مم')),
                  ButtonSegment(value: 58, label: Text('58 مم')),
                ],
                selected: {_paperWidth},
                onSelectionChanged: (s) => setState(() => _paperWidth = s.first),
              ),
              const Gap(10),
              SwitchListTile(
                title: const Text('نشطة'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
                contentPadding: EdgeInsets.zero,
              ),
              if (_type == PrinterType.category) ...[
                const Divider(),
                Text('الكاتيجوري المرتبطة',
                    style: Theme.of(context).textTheme.labelMedium),
                const Gap(4),
                catsAsync.when(
                  data: (cats) => cats.isEmpty
                      ? const Text('لا توجد كاتيجوري')
                      : Column(
                          children: [
                            for (final c in cats)
                              CheckboxListTile(
                                dense: true,
                                title:
                                    Text('${c.icon}  ${c.name}'),
                                subtitle: Text(
                                    _deptName(c.department),
                                    style: const TextStyle(
                                        fontSize: 11)),
                                value: _selectedCatIds.contains(c.id),
                                onChanged: (checked) => setState(
                                    () {
                                  if (checked == true) {
                                    _selectedCatIds.add(c.id);
                                  } else {
                                    _selectedCatIds.remove(c.id);
                                  }
                                }),
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                              ),
                          ],
                        ),
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const SizedBox(),
                ),
              ],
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
          onPressed: _save,
          child: Text(
              widget.existing != null ? 'حفظ التعديلات' : 'إضافة'),
        ),
      ],
    );
  }

  String _typeName(PrinterType t) => switch (t) {
        PrinterType.customer => 'عميل',
        PrinterType.mainKitchen => 'مطبخ رئيسي',
        PrinterType.mainBar => 'بار رئيسي',
        PrinterType.category => 'كاتيجوري',
      };

  String _deptName(CategoryDepartment d) => switch (d) {
        CategoryDepartment.kitchen => 'مطبخ',
        CategoryDepartment.bar => 'بار',
        CategoryDepartment.general => 'عام',
      };
}

class _EmptyPrinters extends StatelessWidget {
  const _EmptyPrinters({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.print_disabled_outlined,
              size: 64, color: Colors.grey),
          const Gap(16),
          const Text('لا توجد طابعات مضافة بعد'),
          const Gap(12),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('إضافة طابعة'),
          ),
        ],
      ),
    );
  }
}
