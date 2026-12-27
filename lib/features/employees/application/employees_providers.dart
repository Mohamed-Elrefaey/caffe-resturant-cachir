import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';

final allEmployeesProvider = StreamProvider<List<Employee>>((ref) {
  return ref.watch(employeesDaoProvider).watchAll();
});

final shiftsForEmployeeProvider = StreamProvider.family<List<Shift>, String>((
  ref,
  employeeId,
) {
  return ref.watch(employeesDaoProvider).watchShiftsForEmployee(employeeId);
});
