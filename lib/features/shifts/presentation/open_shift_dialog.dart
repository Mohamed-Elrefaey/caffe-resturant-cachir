import 'package:flutter/material.dart';
import '../../../core/widgets/toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../shift_logic.dart';
import '../shift_providers.dart';

/// Opens a shift: pick the schedule slot (the running one, or the one handed
/// over, is preselected) and enter the opening drawer cash.
Future<bool> openShiftDialog(BuildContext context, WidgetRef ref) async {
  final schedules = await ref.read(employeesDaoProvider).getSchedules();
  if (!context.mounted) return false;
  final handover = ref.read(handoverProvider);
  final now = ref.read(clockProvider)();
  var selected =
      schedules.where((s) => s.id == handover?.scheduleId).firstOrNull ??
      currentSchedule(schedules, now);
  final cash = TextEditingController(
    text: handover == null ? '0' : (handover.cash / 100).toStringAsFixed(2),
  );

  final cashier = TextEditingController(
    text: ref.read(authProvider).employee?.name ?? '',
  );

  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('فتح وردية'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (schedules.isNotEmpty) ...[
                const Text('الوردية'),
                const Gap(6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final s in schedules)
                      ChoiceChip(
                        label: Text(scheduleLabel(s)),
                        selected: selected?.id == s.id,
                        onSelected: (_) => setState(() => selected = s),
                      ),
                  ],
                ),
                const Gap(14),
              ],
              if (handover != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'رصيد مُسلَّم من الوردية السابقة: ${formatMoney(handover.cash)}',
                    style: const TextStyle(color: Colors.green),
                  ),
                ),
              TextField(
                controller: cashier,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'اسم الكاشير (يظهر في الريسيت)',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const Gap(12),
              TextField(
                controller: cash,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'رصيد الدرج الافتتاحي (بالجنيه)',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('بدء الوردية'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  final cents = ((double.tryParse(cash.text.trim()) ?? 0) * 100).round();
  await ref
      .read(authProvider.notifier)
      .startShift(cents, schedule: selected, cashierName: cashier.text);
  ref.read(handoverProvider.notifier).set(null);
  ref.read(shiftSnoozeProvider.notifier).clear();
  if (context.mounted) {
    showToast(
      context,
      'تم فتح ${selected?.name ?? 'الوردية'}',
      kind: ToastKind.success,
    );
  }
  return true;
}

/// Label for the running shift, e.g. "الوردية الصباحية".
String shiftTitle(Shift s) =>
    s.scheduleName.isEmpty ? 'الوردية' : s.scheduleName;
