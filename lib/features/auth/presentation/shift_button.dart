import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../application/auth_provider.dart';
import 'opening_cash_dialog.dart';

/// Top-bar button: "فتح وردية" when no shift is open, "إنهاء الوردية"
/// (with the cash-drawer count) when one is.
class ShiftButton extends ConsumerWidget {
  const ShiftButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(authProvider).shift != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: open
          ? OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: BorderSide(color: AppColors.danger),
              ),
              icon: const Icon(Icons.lock_clock_outlined, size: 18),
              label: const Text('إنهاء الوردية'),
              onPressed: () => endShiftDialog(context, ref),
            )
          : FilledButton.icon(
              icon: const Icon(Icons.play_circle_outline, size: 18),
              label: const Text('فتح وردية'),
              onPressed: () => openShiftDialog(context, ref),
            ),
    );
  }
}

Future<void> openShiftDialog(BuildContext context, WidgetRef ref) async {
  final openingCash = await showOpeningCashDialog(context);
  if (openingCash == null) return;
  await ref.read(authProvider.notifier).startShift(openingCash);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('تم فتح الوردية')));
  }
}

/// Cash-drawer reconciliation, then closes the shift. Uses the shift as
/// stored in the database so today's sales are included.
Future<void> endShiftDialog(BuildContext context, WidgetRef ref) async {
  final shift = await ref.read(authProvider.notifier).currentShift();
  if (shift == null || !context.mounted) return;
  final expected = shift.openingCash + shift.totalSales;
  final controller = TextEditingController(text: (expected / 100).toStringAsFixed(2));
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final counted = ((double.tryParse(controller.text.trim()) ?? 0) * 100).round();
        final diff = counted - expected;
        return AlertDialog(
          title: const Text('تسوية الدرج وإنهاء الوردية'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الرصيد الافتتاحي: ${formatMoney(shift.openingCash)}'),
              Text('المبيعات: ${formatMoney(shift.totalSales)}'),
              Text('المتوقع في الدرج: ${formatMoney(expected)}'),
              const Gap(12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(labelText: 'المبلغ الفعلي بالدرج'),
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                autofocus: true,
              ),
              const Gap(8),
              Text(
                diff == 0
                    ? 'مطابق'
                    : (diff > 0 ? 'زيادة ${formatMoney(diff)}' : 'عجز ${formatMoney(-diff)}'),
                style: TextStyle(
                  color: diff == 0 ? AppColors.success : AppColors.danger,
                  fontWeight: FontWeight.bold,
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
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('تأكيد وإنهاء'),
            ),
          ],
        );
      },
    ),
  );
  if (confirmed != true) return;
  final counted = ((double.tryParse(controller.text.trim()) ?? 0) * 100).round();
  await ref.read(authProvider.notifier).endShift(counted);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('تم إنهاء الوردية')));
  }
}
