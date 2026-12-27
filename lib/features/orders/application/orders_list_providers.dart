import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';

final employeeNameProvider = FutureProvider.family<String, String>((
  ref,
  employeeId,
) async {
  final employee = await ref.watch(employeesDaoProvider).getById(employeeId);
  return employee?.name ?? '';
});

final tableNameProvider = FutureProvider.family<String?, String>((
  ref,
  tableId,
) async {
  final table = await ref.watch(sectionsTablesDaoProvider).getTable(tableId);
  return table?.name;
});

final allShiftsProvider = StreamProvider<List<Shift>>(
  (ref) => ref.watch(employeesDaoProvider).watchAllShifts(),
);

final allOrdersProvider = StreamProvider<List<Order>>(
  (ref) => ref.watch(ordersDaoProvider).watchAllOrders(),
);

class ShiftOrders {
  /// Null for orders that fall outside every recorded shift.
  final Shift? shift;
  final List<Order> orders;
  const ShiftOrders(this.shift, this.orders);

  int get paidTotal => orders
      .where((o) => o.status == OrderStatus.paid)
      .fold(0, (s, o) => s + o.totalAmount);
}

/// Groups orders under the shift they belong to:
/// * paid → the shift in which it was paid,
/// * cancelled → the shift in which it was created,
/// * still open → the running shift (carried over), else where it was created.
/// Shifts are returned newest first.
List<ShiftOrders> groupOrdersByShift(List<Shift> shifts, List<Order> orders) {
  final sorted = [...shifts]
    ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  final open = sorted.where((s) => s.endedAt == null).firstOrNull;

  Shift? containing(DateTime t) {
    for (final s in sorted) {
      final end = s.endedAt;
      if (!t.isBefore(s.startedAt) && (end == null || t.isBefore(end))) {
        return s;
      }
    }
    return null;
  }

  final byShift = <String?, List<Order>>{};
  for (final o in orders) {
    final Shift? s = switch (o.status) {
      OrderStatus.paid => containing(o.paidAt ?? o.createdAt),
      OrderStatus.cancelled => containing(o.createdAt),
      _ => open ?? containing(o.createdAt),
    };
    byShift.putIfAbsent(s?.id, () => []).add(o);
  }
  for (final list in byShift.values) {
    list.sort(
      (a, b) => (b.paidAt ?? b.createdAt).compareTo(a.paidAt ?? a.createdAt),
    );
  }
  return [
    for (final s in sorted) ShiftOrders(s, byShift[s.id] ?? const []),
    if (byShift.containsKey(null)) ShiftOrders(null, byShift[null]!),
  ];
}

/// Paid orders show their saved total; open ones their live item value.
final orderValueProvider = StreamProvider.family<int, String>(
  (ref, orderId) => ref.watch(ordersDaoProvider).watchOrderValue(orderId),
);
