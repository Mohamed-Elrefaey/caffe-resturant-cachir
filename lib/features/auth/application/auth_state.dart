import '../../../core/database/database.dart';

class AuthState {
  final Employee? employee;
  final Shift? shift;
  final String? error;

  const AuthState({this.employee, this.shift, this.error});

  bool get isLoggedIn => employee != null;
  bool get hasOpenShift => shift != null;

  /// Name printed on receipts: the one typed when the shift was opened,
  /// otherwise the logged-in employee's name.
  String get cashierName {
    final typed = shift?.cashierName.trim() ?? '';
    return typed.isNotEmpty ? typed : employee?.name ?? '';
  }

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
