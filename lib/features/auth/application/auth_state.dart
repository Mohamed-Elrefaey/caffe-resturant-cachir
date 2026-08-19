import '../../../core/database/database.dart';

class AuthState {
  final Employee? employee;
  final Shift? shift;
  final String? error;

  const AuthState({this.employee, this.shift, this.error});

  bool get isLoggedIn => employee != null;
  bool get hasOpenShift => shift != null;

  AuthState copyWith({
    Employee? employee,
    Shift? shift,
    String? error,
    bool clearEmployee = false,
    bool clearShift = false,
    bool clearError = false,
  }) {
    return AuthState(
      employee: clearEmployee ? null : (employee ?? this.employee),
      shift: clearShift ? null : (shift ?? this.shift),
      error: clearError ? null : (error ?? this.error),
    );
  }
}
