import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../auth/application/auth_provider.dart';

/// Current time; overridden in tests.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// What the closing cashier hands over to the next shift.
class Handover {
  final String? scheduleId;
  final int cash;
  const Handover(this.scheduleId, this.cash);
}

class HandoverNotifier extends Notifier<Handover?> {
  @override
  Handover? build() => null;
  void set(Handover? h) => state = h;
}

final handoverProvider = NotifierProvider<HandoverNotifier, Handover?>(
  HandoverNotifier.new,
);

/// "Remind me in 5 minutes" at the end of a shift.
class SnoozeNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;
  void snoozeFor(Duration d, DateTime now) => state = now.add(d);
  void clear() => state = null;
}

final shiftSnoozeProvider = NotifierProvider<SnoozeNotifier, DateTime?>(
  SnoozeNotifier.new,
);

/// The shift's scheduled end has passed and it hasn't been snoozed:
/// new orders are blocked until the count is done.
bool isShiftOverdue(Shift? shift, DateTime now, DateTime? snoozedUntil) {
  final end = shift?.plannedEnd;
  if (end == null) return false;
  if (now.isBefore(end.toLocal())) return false;
  return snoozedUntil == null || !now.isBefore(snoozedUntil);
}

final shiftOverdueProvider = Provider<bool>(
  (ref) => isShiftOverdue(
    ref.watch(authProvider).shift,
    ref.watch(clockProvider)(),
    ref.watch(shiftSnoozeProvider),
  ),
);
