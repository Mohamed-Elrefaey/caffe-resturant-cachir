import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../application/employees_providers.dart';

const _uuid = Uuid();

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

class EmployeesScreen extends ConsumerWidget {
  const EmployeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employeesAsync = ref.watch(allEmployeesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الموظفين'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: employeesAsync.when(
        data: (employees) {
          if (employees.isEmpty) {
            return const Center(child: Text('لا يوجد موظفون'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: employees.length,
            itemBuilder: (context, i) {
              final e = employees[i];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.gold.withValues(alpha: 0.2),
                    child: Text(e.name.characters.first),
                  ),
                  title: Text(e.name),
                  subtitle: Text(_roleLabel(e.role)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: e.isActive,
                        onChanged: (v) => ref
                            .read(employeesDaoProvider)
                            .updateEmployee(
                              EmployeesCompanion(
                                id: Value(e.id),
                                isActive: Value(v),
                              ),
                            ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.history),
                        tooltip: 'سجل الورديات',
                        onPressed: () => _showShiftHistory(context, e),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editDialog(context, ref, employee: e),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('موظف جديد'),
      ),
    );
  }

  Future<void> _editDialog(
    BuildContext context,
    WidgetRef ref, {
    Employee? employee,
  }) async {
    final nameController = TextEditingController(text: employee?.name ?? '');
    final pinController = TextEditingController(text: employee?.pin ?? '');
    EmployeeRole role = employee?.role ?? EmployeeRole.waiter;
    bool isActive = employee?.isActive ?? true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(employee == null ? 'موظف جديد' : 'تعديل الموظف'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'الاسم'),
                    autofocus: true,
                  ),
                  TextField(
                    controller: pinController,
                    decoration: const InputDecoration(
                      labelText: 'الرقم السري (4 أرقام)',
                    ),
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                  ),
                  DropdownButtonFormField<EmployeeRole>(
                    initialValue: role,
                    decoration: const InputDecoration(
                      labelText: 'الدور الوظيفي',
                    ),
                    items: [
                      for (final r in EmployeeRole.values)
                        DropdownMenuItem(value: r, child: Text(_roleLabel(r))),
                    ],
                    onChanged: (v) => setState(() => role = v ?? role),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('نشط'),
                    value: isActive,
                    onChanged: (v) => setState(() => isActive = v),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;
    final name = nameController.text.trim();
    final pin = pinController.text.trim();
    if (name.isEmpty || pin.length != 4 || int.tryParse(pin) == null) {
      return;
    }

    final dao = ref.read(employeesDaoProvider);
    if (employee == null) {
      await dao.insertEmployee(
        EmployeesCompanion.insert(
          id: _uuid.v4(),
          name: name,
          pin: pin,
          role: role,
          isActive: Value(isActive),
        ),
      );
    } else {
      await dao.updateEmployee(
        EmployeesCompanion(
          id: Value(employee.id),
          name: Value(name),
          pin: Value(pin),
          role: Value(role),
          isActive: Value(isActive),
        ),
      );
    }
  }

  void _showShiftHistory(BuildContext context, Employee employee) {
    showDialog(
      context: context,
      builder: (context) => _ShiftHistoryDialog(employee: employee),
    );
  }
}

class _ShiftHistoryDialog extends ConsumerWidget {
  const _ShiftHistoryDialog({required this.employee});

  final Employee employee;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shiftsAsync = ref.watch(shiftsForEmployeeProvider(employee.id));

    return AlertDialog(
      title: Text('سجل ورديات ${employee.name}'),
      content: SizedBox(
        width: 380,
        child: shiftsAsync.when(
          data: (shifts) {
            if (shifts.isEmpty) return const Text('لا توجد ورديات مسجّلة');
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final s in shifts) _ShiftTile(shift: s)],
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('خطأ: $e'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}

class _ShiftTile extends StatelessWidget {
  const _ShiftTile({required this.shift});

  final Shift shift;

  String _fmt(DateTime d) {
    final local = d.toLocal();
    return '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isOpen = shift.endedAt == null;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  _fmt(shift.startedAt),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const Gap(6),
                if (isOpen)
                  const Chip(
                    label: Text('نشطة', style: TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            if (!isOpen)
              Text(
                'حتى ${_fmt(shift.endedAt!)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const Gap(4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'افتتاحي: ${formatMoney(shift.openingCash)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'المبيعات: ${formatMoney(shift.totalSales)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
