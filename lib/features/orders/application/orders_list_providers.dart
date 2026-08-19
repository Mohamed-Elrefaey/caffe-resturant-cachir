import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';

final ordersByStatusProvider = StreamProvider.family<List<Order>, OrderStatus>((ref, status) {
  return ref.watch(ordersDaoProvider).watchByStatus(status);
});

final employeeNameProvider = FutureProvider.family<String, String>((ref, employeeId) async {
  final employee = await ref.watch(employeesDaoProvider).getById(employeeId);
  return employee?.name ?? '';
});

final tableNameProvider = FutureProvider.family<String?, String>((ref, tableId) async {
  final table = await ref.watch(sectionsTablesDaoProvider).getTable(tableId);
  return table?.name;
});
