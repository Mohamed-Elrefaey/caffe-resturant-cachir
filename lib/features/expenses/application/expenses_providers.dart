import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';

final allExpensesProvider = StreamProvider<List<Expense>>((ref) {
  return ref.watch(expensesDaoProvider).watchAll();
});

const expenseCategories = <String, String>{
  'supplies': 'مستلزمات',
  'utilities': 'مرافق',
  'salary': 'رواتب',
  'other': 'أخرى',
};

String expenseCategoryLabel(String key) => expenseCategories[key] ?? key;
