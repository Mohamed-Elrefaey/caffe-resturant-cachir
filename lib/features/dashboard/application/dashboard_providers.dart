import '../../auth/application/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/tables.dart';

final todaySalesProvider = StreamProvider<int>((ref) {
  final dao = ref.watch(ordersDaoProvider);
  return dao.watchAllOrders().map((orders) {
    final now = DateTime.now();
    final startLocal = DateTime(now.year, now.month, now.day);
    final endLocal = startLocal.add(const Duration(days: 1));
    final startUtc = startLocal.toUtc();
    final endUtc = endLocal.toUtc();
    return orders
        .where(
          (o) =>
              o.status == OrderStatus.paid &&
              o.paidAt != null &&
              o.paidAt!.isAfter(startUtc) &&
              o.paidAt!.isBefore(endUtc),
        )
        .fold<int>(0, (sum, o) => sum + o.totalAmount);
  });
});

final openOrdersCountProvider = StreamProvider<int>((ref) {
  final dao = ref.watch(ordersDaoProvider);
  return dao.watchAllOrders().map(
    (orders) => orders
        .where(
          (o) =>
              o.status == OrderStatus.open ||
              o.status == OrderStatus.inKitchen ||
              o.status == OrderStatus.ready,
        )
        .length,
  );
});

final occupiedTablesCountProvider = StreamProvider<int>((ref) {
  final dao = ref.watch(sectionsTablesDaoProvider);
  return dao.watchAllTables().map(
    (tables) => tables.where((t) => t.isOccupied).length,
  );
});

final totalTablesCountProvider = StreamProvider<int>((ref) {
  final dao = ref.watch(sectionsTablesDaoProvider);
  return dao.watchAllTables().map((tables) => tables.length);
});

/// Average paid order value in the running shift (0 when no shift is open).
final todayAverageOrderProvider = StreamProvider<int>((ref) {
  final dao = ref.watch(ordersDaoProvider);
  final shift = ref.watch(authProvider.select((a) => a.shift));
  if (shift == null) return Stream.value(0);
  return dao.watchAllOrders().map((orders) {
    final paid = orders.where(
      (o) =>
          o.status == OrderStatus.paid &&
          o.paidAt != null &&
          !o.paidAt!.isBefore(shift.startedAt) &&
          (shift.endedAt == null || o.paidAt!.isBefore(shift.endedAt!)),
    );
    final count = paid.length;
    return count == 0
        ? 0
        : paid.fold<int>(0, (s, o) => s + o.totalAmount) ~/ count;
  });
});
