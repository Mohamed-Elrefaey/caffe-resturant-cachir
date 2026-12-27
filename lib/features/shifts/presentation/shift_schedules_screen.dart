import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../shift_logic.dart';

final _schedulesProvider = StreamProvider<List<ShiftSchedule>>(
  (ref) => ref.watch(employeesDaoProvider).watchSchedules(),
);

/// Daily shift slots (e.g. 8 ص → 4 م, 4 م → 12 ص, 12 ص → 8 ص).
class ShiftSchedulesScreen extends ConsumerWidget {
  const ShiftSchedulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(_schedulesProvider).value ?? const <ShiftSchedule>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('مواعيد الورديات'),
        automaticallyImplyLeading: false,
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_alarm),
        label: const Text('إضافة وردية'),
        onPressed: () => _edit(context, ref, null, list.length),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'حدد مواعيد الورديات اليومية. قبل نهاية كل وردية بـ 15 دقيقة يظهر تنبيه، '
            'وعند موعد النهاية تظهر شاشة جرد الوردية ثم التسليم للوردية التالية. '
            'الطلبات غير المدفوعة تُرحَّل للوردية التالية.',
          ),
          const Gap(12),
          if (list.isEmpty) const Text('لا توجد مواعيد — أضف وردية.'),
          for (final s in list)
            Card(
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(s.name),
                subtitle: Text(
                  'من ${formatMinute(s.startMinute)} إلى ${formatMinute(s.endMinute)}'
                  '${crossesMidnight(s) ? ' (تنتهي في اليوم التالي)' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'تعديل',
                      icon: const Icon(Icons.edit),
                      onPressed: () => _edit(context, ref, s, s.displayOrder),
                    ),
                    IconButton(
                      tooltip: 'حذف',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () =>
                          ref.read(employeesDaoProvider).deleteSchedule(s.id),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    ShiftSchedule? s,
    int order,
  ) async {
    final name = TextEditingController(text: s?.name ?? '');
    var start = s?.startMinute ?? 8 * 60;
    var end = s?.endMinute ?? 16 * 60;

    Future<int?> pick(BuildContext ctx, int minute) async {
      final t = await showTimePicker(
        context: ctx,
        initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      );
      return t == null ? null : t.hour * 60 + t.minute;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(s == null ? 'إضافة وردية' : 'تعديل الوردية'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'اسم الوردية (مثال: الوردية الصباحية)',
                  ),
                ),
                const Gap(12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.login),
                        label: Text('البداية: ${formatMinute(start)}'),
                        onPressed: () async {
                          final v = await pick(ctx, start);
                          if (v != null) setState(() => start = v);
                        },
                      ),
                    ),
                    const Gap(8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.logout),
                        label: Text('النهاية: ${formatMinute(end)}'),
                        onPressed: () async {
                          final v = await pick(ctx, end);
                          if (v != null) setState(() => end = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (end <= start)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('هذه الوردية تنتهي في اليوم التالي.'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await ref
        .read(employeesDaoProvider)
        .saveSchedule(
          ShiftSchedulesCompanion.insert(
            id: s?.id ?? const Uuid().v4(),
            name: name.text.trim(),
            startMinute: start,
            endMinute: end,
            displayOrder: Value(order),
          ),
        );
  }
}
