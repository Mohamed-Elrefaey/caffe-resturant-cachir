import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../shifts/presentation/open_shift_dialog.dart' as open_shift;
import '../../shifts/presentation/shift_close_screen.dart';
import '../application/auth_provider.dart';

/// Top-bar button: "فتح وردية" when no shift is open, "إنهاء الوردية"
/// (opens the full shift count) when one is.
class ShiftButton extends ConsumerWidget {
  const ShiftButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shift = ref.watch(authProvider).shift;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: shift != null
          ? OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
              ),
              icon: const Icon(Icons.lock_clock_outlined, size: 18),
              label: Text(
                shift.scheduleName.isEmpty
                    ? 'إنهاء الوردية'
                    : 'إنهاء ${shift.scheduleName}',
              ),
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

Future<void> openShiftDialog(BuildContext context, WidgetRef ref) =>
    open_shift.openShiftDialog(context, ref);

/// Opens the detailed shift count (جرد); closing it prints the report and
/// starts the handover.
Future<void> endShiftDialog(BuildContext context, WidgetRef ref) =>
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ShiftCloseScreen()));
