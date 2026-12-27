import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../application/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, required this.onLoggedIn});

  final VoidCallback onLoggedIn;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  String _pin = '';
  bool _submitting = false;

  void _addDigit(String digit) {
    if (_pin.length >= 4 || _submitting) return;
    setState(() => _pin += digit);
    if (_pin.length == 4) _submit();
  }

  void _backspace() {
    if (_pin.isEmpty || _submitting) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _clear() {
    if (_submitting) return;
    setState(() => _pin = '');
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final ok = await ref.read(authProvider.notifier).loginWithPin(_pin);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _pin = '';
    });

    if (!ok) {
      ref.read(authProvider.notifier).clearError();
      return;
    }

    // Opening a shift is prompted by the shift watcher / the POS after login.
    widget.onLoggedIn();
  }

  @override
  Widget build(BuildContext context) {
    final employee = ref.watch(authProvider).employee;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  size: 56,
                  color: AppColors.gold,
                ),
                const Gap(12),
                Text(
                  'تسجيل الدخول',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const Gap(4),
                Text(
                  'أدخل الرقم السري المكوّن من 4 أرقام',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const Gap(24),
                if (employee != null) _EmployeeBadge(employee: employee),
                if (employee != null) const Gap(16),
                _PinDots(length: _pin.length),
                const Gap(32),
                _Numpad(
                  onDigit: _addDigit,
                  onBackspace: _backspace,
                  onClear: _clear,
                  enabled: !_submitting,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmployeeBadge extends StatelessWidget {
  const _EmployeeBadge({required this.employee});

  final Employee employee;

  String _roleLabel(EmployeeRole role) {
    switch (role) {
      case EmployeeRole.admin:
        return 'مدير عام';
      case EmployeeRole.manager:
        return 'مدير فرع';
      case EmployeeRole.cashier:
        return 'كاشير';
      case EmployeeRole.waiter:
        return 'جرسون';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: AppColors.gold.withValues(alpha: 0.2),
          child: Text(
            employee.name.characters.first,
            style: const TextStyle(
              fontSize: 24,
              color: AppColors.gold,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Gap(8),
        Text(employee.name, style: Theme.of(context).textTheme.titleMedium),
        Chip(label: Text(_roleLabel(employee.role))),
      ],
    );
  }
}

class _PinDots extends StatelessWidget {
  const _PinDots({required this.length});

  final int length;

  @override
  Widget build(BuildContext context) {
    // Force left-to-right order for the PIN indicator regardless of app locale.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(4, (i) {
          final filled = i < length;
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 8),
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? AppColors.gold : Colors.transparent,
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),
          );
        }),
      ),
    );
  }
}

class _Numpad extends StatelessWidget {
  const _Numpad({
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
    required this.enabled,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    // Standard left-to-right numeric keypad order (1-2-3 / 4-5-6 / 7-8-9),
    // independent of the app's RTL text direction.
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: 300,
        child: Column(
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final d in row)
                      _NumKey(
                        label: d,
                        onTap: enabled ? () => onDigit(d) : null,
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _NumKey(
                    icon: Icons.clear_rounded,
                    onTap: enabled ? onClear : null,
                  ),
                  _NumKey(
                    label: '0',
                    onTap: enabled ? () => onDigit('0') : null,
                  ),
                  _NumKey(
                    icon: Icons.backspace_outlined,
                    onTap: enabled ? onBackspace : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumKey extends StatelessWidget {
  const _NumKey({this.label, this.icon, required this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).cardColor,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 76,
          height: 76,
          child: Center(
            child: label != null
                ? Text(
                    label!,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : Icon(icon, size: 22),
          ),
        ),
      ),
    );
  }
}
