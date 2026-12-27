import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';

/// Prompts for a 4-digit PIN and verifies it belongs to an active employee
/// whose role is in [allowedRoles]. Returns true if confirmed, false/null
/// otherwise.
Future<bool> showPinConfirmDialog(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  List<EmployeeRole> allowedRoles = const [
    EmployeeRole.admin,
    EmployeeRole.manager,
  ],
}) async {
  final controller = TextEditingController();
  String? error;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('أدخل الرقم السري لمدير أو مسؤول لتأكيد العملية'),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  obscureText: true,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(errorText: error),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final employee = await ref
                      .read(employeesDaoProvider)
                      .getByPin(controller.text.trim());
                  if (employee == null ||
                      !allowedRoles.contains(employee.role)) {
                    setState(
                      () => error = 'الرقم السري غير صحيح أو لا يملك الصلاحية',
                    );
                    return;
                  }
                  if (context.mounted) Navigator.of(context).pop(true);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                ),
                child: const Text('تأكيد'),
              ),
            ],
          );
        },
      );
    },
  );

  return confirmed ?? false;
}
