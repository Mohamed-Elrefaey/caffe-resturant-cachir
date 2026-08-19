import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/daos/employees_dao.dart';
import '../../../core/database/database.dart';
import 'auth_state.dart';

const _uuid = Uuid();

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._ref) : super(const AuthState());

  final Ref _ref;

  EmployeesDao get _dao => _ref.read(employeesDaoProvider);

  Future<bool> loginWithPin(String pin) async {
    final employee = await _dao.getByPin(pin);
    if (employee == null) {
      state = state.copyWith(error: 'الرقم السري خاطئ', clearEmployee: true, clearShift: true);
      return false;
    }
    final activeShift = await _dao.getActiveShift(employee.id);
    state = AuthState(employee: employee, shift: activeShift);
    return true;
  }

  Future<void> startShift(int openingCashPiastres) async {
    final employee = state.employee;
    if (employee == null) return;
    final id = _uuid.v4();
    await _dao.startShift(ShiftsCompanion.insert(
      id: id,
      employeeId: employee.id,
      startedAt: DateTime.now().toUtc(),
      openingCash: Value(openingCashPiastres),
    ));
    final shift = await _dao.getActiveShift(employee.id);
    state = state.copyWith(shift: shift);
  }

  Future<void> endShift(int closingCashPiastres) async {
    final shift = state.shift;
    if (shift == null) return;
    await _dao.endShift(ShiftsCompanion(
      id: Value(shift.id),
      employeeId: Value(shift.employeeId),
      startedAt: Value(shift.startedAt),
      endedAt: Value(DateTime.now().toUtc()),
      openingCash: Value(shift.openingCash),
      closingCash: Value(closingCashPiastres),
      totalSales: Value(shift.totalSales),
    ));
    state = state.copyWith(clearShift: true, clearEmployee: true);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  void logout() {
    state = const AuthState();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
