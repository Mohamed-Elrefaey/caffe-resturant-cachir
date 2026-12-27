import '../../core/database/database.dart';

/// Pure scheduling rules for daily shift slots (all times local).

bool crossesMidnight(ShiftSchedule s) => s.endMinute <= s.startMinute;

int _minuteOfDay(DateTime t) => t.hour * 60 + t.minute;

/// Whether [now] falls inside the slot's daily window.
bool isWithin(ShiftSchedule s, DateTime now) {
  final m = _minuteOfDay(now);
  return crossesMidnight(s)
      ? m >= s.startMinute || m < s.endMinute
      : m >= s.startMinute && m < s.endMinute;
}

/// The slot running now; if none (a gap), the next one to start.
ShiftSchedule? currentSchedule(List<ShiftSchedule> all, DateTime now) {
  if (all.isEmpty) return null;
  for (final s in all) {
    if (isWithin(s, now)) return s;
  }
  final m = _minuteOfDay(now);
  int wait(ShiftSchedule s) => (s.startMinute - m + 1440) % 1440;
  return ([...all]..sort((a, b) => wait(a).compareTo(wait(b)))).first;
}

/// The slot that takes over when [current] ends.
ShiftSchedule? nextSchedule(List<ShiftSchedule> all, ShiftSchedule current) {
  final others = all.where((s) => s.id != current.id).toList();
  if (others.isEmpty) return all.isEmpty ? null : current;
  int wait(ShiftSchedule s) =>
      (s.startMinute - current.endMinute + 1440) % 1440;
  return (others..sort((a, b) => wait(a).compareTo(wait(b)))).first;
}

/// When a shift of [s] opened at [openedAt] is due to end: the next time the
/// slot's end time comes round (so opening early/late still ends on time, and
/// a midnight-crossing shift ends the next morning).
DateTime plannedEndFor(ShiftSchedule s, DateTime openedAt) {
  final local = openedAt.toLocal();
  var end = DateTime(
    local.year,
    local.month,
    local.day,
    s.endMinute ~/ 60,
    s.endMinute % 60,
  );
  if (!end.isAfter(local)) end = end.add(const Duration(days: 1));
  return end;
}

String formatMinute(int minute) {
  final h = minute ~/ 60;
  final m = minute % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final period = h < 12 ? 'ص' : 'م';
  return '$h12:${m.toString().padLeft(2, '0')} $period';
}

String scheduleLabel(ShiftSchedule s) =>
    '${s.name} (من ${formatMinute(s.startMinute)} إلى ${formatMinute(s.endMinute)})';
