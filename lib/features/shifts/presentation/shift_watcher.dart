import 'dart:async';
import '../../../core/widgets/toast.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_provider.dart';
import '../shift_providers.dart';
import 'open_shift_dialog.dart';
import 'shift_close_screen.dart';

/// App-wide shift timing:
/// * 15 minutes before the scheduled end → a notification.
/// * At the end → the count screen opens by itself (snooze: 5 minutes).
/// * After a handover, the next cashier who logs in is asked to open the
///   next shift with the handed-over cash prefilled.
class ShiftWatcher extends ConsumerStatefulWidget {
  const ShiftWatcher({
    super.key,
    required this.navigator,
    required this.child,
    this.interval = const Duration(seconds: 15),
  });

  final NavigatorState? Function() navigator;
  final Widget child;
  final Duration interval;

  @override
  ConsumerState<ShiftWatcher> createState() => _ShiftWatcherState();
}

class _ShiftWatcherState extends ConsumerState<ShiftWatcher> {
  Timer? _timer;
  String? _warnedShiftId;
  bool _closeOpen = false;
  bool _handoverPromptOpen = false;
  String? _handoverPromptedFor;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.interval, (_) => check());
    WidgetsBinding.instance.addPostFrameCallback((_) => check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void check() {
    if (!mounted) return;
    final nav = widget.navigator();
    final ctx = nav?.context;
    if (nav == null || ctx == null || !ctx.mounted) return;
    final auth = ref.read(authProvider);
    final now = ref.read(clockProvider)();

    // Handover: prompt the newly logged-in cashier to open the next shift.
    final handover = ref.read(handoverProvider);
    if (auth.employee != null &&
        auth.shift == null &&
        handover != null &&
        !_handoverPromptOpen &&
        _handoverPromptedFor != auth.employee!.id) {
      _handoverPromptOpen = true;
      _handoverPromptedFor = auth.employee!.id;
      openShiftDialog(ctx, ref).whenComplete(() => _handoverPromptOpen = false);
      return;
    }

    final shift = auth.shift;
    final end = shift?.plannedEnd?.toLocal();
    if (shift == null || end == null) return;
    final remaining = end.difference(now);

    if (remaining > Duration.zero &&
        remaining <= const Duration(minutes: 15) &&
        _warnedShiftId != shift.id) {
      _warnedShiftId = shift.id;
      final minutes = (remaining.inSeconds / 60).ceil();
      showToast(
        ctx,
        'تنبيه: ${shift.scheduleName.isEmpty ? 'الوردية' : shift.scheduleName} '
        'تنتهي بعد $minutes دقيقة',
        kind: ToastKind.warning,
        duration: const Duration(seconds: 10),
        overlayState: nav.overlay,
      );
    }

    if (!_closeOpen &&
        isShiftOverdue(shift, now, ref.read(shiftSnoozeProvider))) {
      _closeOpen = true;
      nav
          .push(
            MaterialPageRoute(
              builder: (_) => const ShiftCloseScreen(dueByTime: true),
            ),
          )
          .whenComplete(() => _closeOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
