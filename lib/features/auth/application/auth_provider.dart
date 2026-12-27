import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/daos/employees_dao.dart';
import '../../../core/database/database.dart';
import '../../shifts/shift_logic.dart';
import '../../shifts/shift_providers.dart';
import 'auth_state.dart';

const _uuid = Uuid();

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _autoLogin();
    return const AuthState();
  }

  EmployeesDao get _dao => ref.read(employeesDaoProvider);

  /// On startup: if a shift was left open (app closed mid-shift) continue it
  /// with the employee who opened it. Otherwise sign in without a shift —
  /// shifts are only opened explicitly.
  Future<void> _autoLogin() async {
    final open = await _dao.latestOpenShift();
    final employee = open != null
        ? await _dao.getById(open.employeeId) ?? await _dao.firstCashierOrAny()
        : await _dao.firstCashierOrAny();
    if (employee == null) return;
    if (state.employee != null) return; // someone logged in meanwhile
    state = AuthState(
      employee: employee,
      shift: open?.employeeId == employee.id ? open : null,
    );
  }

  Future<bool> loginWithPin(String pin) async {
    final employee = await _dao.getByPin(pin);
    if (employee == null) {
      state = state.copyWith(
        error: 'الرقم السري خاطئ',
        clearEmployee: true,
        clearShift: true,
      );
      return false;
    }
    // One branch, one drawer: join the open shift even if a colleague opened it.
    final activeShift =
        await _dao.getActiveShift(employee.id) ?? await _dao.latestOpenShift();
    state = AuthState(employee: employee, shift: activeShift);
    return true;
  }

  Future<void> startShift(
    int openingCashPiastres, {
    ShiftSchedule? schedule,
    String cashierName = '',
  }) async {
    final employee = state.employee;
    if (employee == null) return;
    final id = _uuid.v4();
    final now = ref.read(clockProvider)();
    await _dao.startShift(
      ShiftsCompanion.insert(
        id: id,
        employeeId: employee.id,
        startedAt: now.toUtc(),
        openingCash: Value(openingCashPiastres),
        scheduleId: Value(schedule?.id),
        scheduleName: Value(schedule?.name ?? ''),
        plannedEnd: Value(
          schedule == null ? null : plannedEndFor(schedule, now).toUtc(),
        ),
        cashierName: Value(cashierName.trim()),
      ),
    );
    final shift = await _dao.getActiveShift(employee.id);
    state = state.copyWith(shift: shift);
  }

  /// The open shift as stored now (sales are added in the DB during the day,
  /// so the copy held in [state] can be stale).
  Future<Shift?> currentShift() async {
    final employee = state.employee;
    if (employee == null) return null;
    final shift = await _dao.getActiveShift(employee.id);
    state = shift == null
        ? state.copyWith(clearShift: true)
        : state.copyWith(shift: shift);
    return shift;
  }

  /// Closes the shift but keeps the employee logged in, so a new shift can
  /// be opened right away.
  Future<void> endShift(int closingCashPiastres) async {
    final shift = await currentShift();
    if (shift == null) return;
    await _dao.endShift(
      ShiftsCompanion(
        id: Value(shift.id),
        employeeId: Value(shift.employeeId),
        startedAt: Value(shift.startedAt),
        endedAt: Value(DateTime.now().toUtc()),
        openingCash: Value(shift.openingCash),
        closingCash: Value(closingCashPiastres),
        totalSales: Value(shift.totalSales),
      ),
    );
    state = state.copyWith(clearShift: true);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// Signs the current employee out without auto-login, so the next cashier
  /// must enter their own PIN (shift handover).
  void signOut() {
    state = const AuthState();
  }

  void logout() {
    state = const AuthState();
    _autoLogin();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(() {
  return AuthNotifier();
});
