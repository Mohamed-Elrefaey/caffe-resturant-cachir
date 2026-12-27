import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../application/expenses_providers.dart';

const _uuid = Uuid();

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  DateTime? _filterDay;

  @override
  Widget build(BuildContext context) {
    final expensesAsync = ref.watch(allExpensesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('المصروفات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt_outlined),
            tooltip: 'فلترة بتاريخ',
            onPressed: _pickFilterDay,
          ),
          if (_filterDay != null)
            IconButton(
              icon: const Icon(Icons.filter_alt_off_outlined),
              tooltip: 'إلغاء الفلترة',
              onPressed: () => setState(() => _filterDay = null),
            ),
          const Gap(8),
        ],
      ),
      body: expensesAsync.when(
        data: (expenses) {
          final filtered = _filterDay == null
              ? expenses
              : expenses.where((e) {
                  final local = e.createdAt.toLocal();
                  return local.year == _filterDay!.year &&
                      local.month == _filterDay!.month &&
                      local.day == _filterDay!.day;
                }).toList();

          final total = filtered.fold<int>(0, (s, e) => s + e.amount);

          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                color: AppColors.danger.withValues(alpha: 0.08),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _filterDay == null
                          ? 'إجمالي كل المصروفات'
                          : 'إجمالي مصروفات اليوم المحدد',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      formatMoney(total),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.dangerText,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('لا توجد مصروفات'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        itemBuilder: (context, i) =>
                            _ExpenseCard(expense: filtered[i]),
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpenseDialog,
        icon: const Icon(Icons.add),
        label: const Text('مصروف جديد'),
      ),
    );
  }

  Future<void> _pickFilterDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterDay ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 730)),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _filterDay = picked);
  }

  Future<void> _addExpenseDialog() async {
    final amountController = TextEditingController();
    final descriptionController = TextEditingController();
    String category = expenseCategories.keys.first;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('مصروف جديد'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'التصنيف'),
                    items: [
                      for (final entry in expenseCategories.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: (v) => setState(() => category = v ?? category),
                  ),
                  TextField(
                    controller: amountController,
                    decoration: const InputDecoration(
                      labelText: 'المبلغ (بالجنيه)',
                    ),
                    keyboardType: TextInputType.number,
                    autofocus: true,
                  ),
                  TextField(
                    controller: descriptionController,
                    decoration: const InputDecoration(labelText: 'الوصف'),
                    maxLines: 2,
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
    final amount = ((double.tryParse(amountController.text.trim()) ?? 0) * 100)
        .round();
    if (amount <= 0) return;

    final employee = ref.read(authProvider).employee;
    await ref
        .read(expensesDaoProvider)
        .insertExpense(
          ExpensesCompanion.insert(
            id: _uuid.v4(),
            employeeId: employee!.id,
            category: category,
            amount: amount,
            description: Value(descriptionController.text.trim()),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }
}

class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final local = expense.createdAt.toLocal();
    final dateStr =
        '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} - ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.danger.withValues(alpha: 0.15),
          child: const Icon(
            Icons.receipt_outlined,
            color: AppColors.danger,
            size: 20,
          ),
        ),
        title: Text(expenseCategoryLabel(expense.category)),
        subtitle: Text(
          '$dateStr${expense.description.isNotEmpty ? ' · ${expense.description}' : ''}',
        ),
        trailing: Text(
          formatMoney(expense.amount),
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: AppColors.dangerText),
        ),
      ),
    );
  }
}
