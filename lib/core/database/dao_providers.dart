import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'daos/categories_dao.dart';
import 'daos/customers_dao.dart';
import 'daos/employees_dao.dart';
import 'daos/expenses_dao.dart';
import 'daos/orders_dao.dart';
import 'daos/print_jobs_dao.dart';
import 'daos/printers_dao.dart';
import 'daos/products_dao.dart';
import 'daos/reservations_dao.dart';
import 'daos/sections_tables_dao.dart';
import 'database_provider.dart';

final categoriesDaoProvider = Provider<CategoriesDao>((ref) {
  return ref.watch(appDatabaseProvider).categoriesDao;
});

final productsDaoProvider = Provider<ProductsDao>((ref) {
  return ref.watch(appDatabaseProvider).productsDao;
});

final sectionsTablesDaoProvider = Provider<SectionsTablesDao>((ref) {
  return ref.watch(appDatabaseProvider).sectionsTablesDao;
});

final employeesDaoProvider = Provider<EmployeesDao>((ref) {
  return ref.watch(appDatabaseProvider).employeesDao;
});

final ordersDaoProvider = Provider<OrdersDao>((ref) {
  return ref.watch(appDatabaseProvider).ordersDao;
});

final reservationsDaoProvider = Provider<ReservationsDao>((ref) {
  return ref.watch(appDatabaseProvider).reservationsDao;
});

final expensesDaoProvider = Provider<ExpensesDao>((ref) {
  return ref.watch(appDatabaseProvider).expensesDao;
});

final printersDaoProvider = Provider<PrintersDao>((ref) {
  return ref.watch(appDatabaseProvider).printersDao;
});

final printJobsDaoProvider = Provider<PrintJobsDao>((ref) {
  return ref.watch(appDatabaseProvider).printJobsDao;
});

final customersDaoProvider = Provider<CustomersDao>((ref) {
  return ref.watch(appDatabaseProvider).customersDao;
});
