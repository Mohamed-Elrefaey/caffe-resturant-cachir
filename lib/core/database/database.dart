import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'connection/connection.dart';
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
import 'tables.dart';

part 'database.g.dart';

const _uuid = Uuid();

const _indexes = [
  'CREATE UNIQUE INDEX IF NOT EXISTS ux_order_batches_order_number ON order_batches (order_id, batch_number)',
  'CREATE UNIQUE INDEX IF NOT EXISTS ux_order_batch_items_batch_item ON order_batch_items (batch_id, order_item_id)',
  'CREATE INDEX IF NOT EXISTS ix_order_items_order ON order_items (order_id)',
  'CREATE INDEX IF NOT EXISTS ix_print_jobs_order ON print_jobs (order_id)',
  'CREATE INDEX IF NOT EXISTS ix_print_jobs_batch ON print_jobs (batch_id)',
  'CREATE INDEX IF NOT EXISTS ix_print_jobs_status ON print_jobs (status)',
  'CREATE INDEX IF NOT EXISTS ix_audit_logs_created ON audit_logs (created_at)',
  'CREATE INDEX IF NOT EXISTS ix_audit_logs_order ON audit_logs (order_id)',
  'CREATE INDEX IF NOT EXISTS ix_orders_customer ON orders (customer_id)',
  'CREATE INDEX IF NOT EXISTS ix_customer_addresses_customer ON customer_addresses (customer_id)',
];

@DriftDatabase(
  tables: [
    Categories,
    Products,
    ModifierGroups,
    Modifiers,
    Sections,
    TablesTb,
    Employees,
    Shifts,
    Orders,
    OrderItems,
    OrderItemModifiers,
    Reservations,
    Expenses,
    Printers,
    PrinterCategories,
    OrderBatches,
    OrderBatchItems,
    PrintJobs,
    AuditLogs,
    Customers,
    CustomerPhones,
    CustomerAddresses,
    ShiftSchedules,
  ],
  daos: [
    CategoriesDao,
    ProductsDao,
    SectionsTablesDao,
    EmployeesDao,
    OrdersDao,
    ReservationsDao,
    ExpensesDao,
    PrintersDao,
    PrintJobsDao,
    CustomersDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seed(this);
      await _seedShiftSchedules(this);
    },
    beforeOpen: (details) async {
      for (final sql in _indexes) {
        await customStatement(sql);
      }
      if (!details.wasCreated) await printJobsDao.recoverStuckJobs();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(orders, orders.customerAddress);
      }
      if (from < 3) {
        await m.addColumn(categories, categories.department);
        await m.createTable(printers);
        await m.createTable(printerCategories);
      }
      if (from < 4) {
        await m.addColumn(orderItems, orderItems.sentQuantity);
        await customStatement(
          'UPDATE order_items SET sent_quantity = quantity WHERE sent_to_kitchen = 1',
        );
        await m.createTable(orderBatches);
        await m.createTable(orderBatchItems);
        await m.createTable(printJobs);
        await m.createTable(auditLogs);
      }
      if (from < 5) {
        // From < 3 the printers table was just created with this column.
        if (from >= 3) await m.addColumn(printers, printers.paperWidth);
        await m.addColumn(orderItemModifiers, orderItemModifiers.kind);
      }
      if (from < 6) {
        await m.addColumn(orders, orders.deliveryFee);
        await m.addColumn(orders, orders.customerId);
        await m.createTable(customers);
        await m.createTable(customerPhones);
        await m.createTable(customerAddresses);
        await _backfillCustomers(this);
      }
      if (from < 7) {
        await m.createTable(shiftSchedules);
        await m.addColumn(shifts, shifts.scheduleId);
        await m.addColumn(shifts, shifts.scheduleName);
        await m.addColumn(shifts, shifts.plannedEnd);
        await _seedShiftSchedules(this);
      }
      if (from < 8) {
        // ALTER TABLE orders ADD COLUMN service_charge INTEGER NOT NULL DEFAULT 0
        await m.addColumn(orders, orders.serviceCharge);
      }
      if (from < 9) {
        // Older steps may have created the shifts table already at the
        // current shape, so only add the column when it is missing.
        final cols = await customSelect('PRAGMA table_info(shifts)').get();
        if (!cols.any((c) => c.read<String>('name') == 'cashier_name')) {
          await m.addColumn(shifts, shifts.cashierName);
        }
      }
    },
  );
}

Future<void> _seed(AppDatabase db) async {
  // Sections
  final indoorId = _uuid.v4();
  final terraceId = _uuid.v4();
  await db.sectionsTablesDao.insertSection(
    SectionsCompanion.insert(
      id: indoorId,
      name: 'صالة داخلية',
      type: const Value(SectionType.indoor),
    ),
  );
  await db.sectionsTablesDao.insertSection(
    SectionsCompanion.insert(
      id: terraceId,
      name: 'تراس',
      type: const Value(SectionType.terrace),
    ),
  );

  // Tables: 5 indoor, 3 terrace
  for (var i = 1; i <= 5; i++) {
    await db.sectionsTablesDao.insertTable(
      TablesTbCompanion.insert(
        id: _uuid.v4(),
        sectionId: indoorId,
        name: 'طاولة $i',
        capacity: const Value(4),
      ),
    );
  }
  for (var i = 1; i <= 3; i++) {
    await db.sectionsTablesDao.insertTable(
      TablesTbCompanion.insert(
        id: _uuid.v4(),
        sectionId: terraceId,
        name: 'تراس $i',
        capacity: const Value(4),
      ),
    );
  }

  // Categories
  final drinksId = _uuid.v4();
  final foodId = _uuid.v4();
  final dessertsId = _uuid.v4();
  await db.categoriesDao.insertCategory(
    CategoriesCompanion.insert(
      id: drinksId,
      name: 'مشروبات',
      icon: const Value('☕'),
      color: const Value(0xFFC9A84C),
      displayOrder: const Value(0),
    ),
  );
  await db.categoriesDao.insertCategory(
    CategoriesCompanion.insert(
      id: foodId,
      name: 'أكل',
      icon: const Value('🍔'),
      color: const Value(0xFFE0B03F),
      displayOrder: const Value(1),
    ),
  );
  await db.categoriesDao.insertCategory(
    CategoriesCompanion.insert(
      id: dessertsId,
      name: 'حلويات',
      icon: const Value('🍰'),
      color: const Value(0xFFE0554E),
      displayOrder: const Value(2),
    ),
  );

  // Products (12) with prices in piastres (1 EGP = 100 piastres)
  final products = <(String, String, int, int, int)>[
    ('قهوة تركي', drinksId, 2500, 800, 5),
    ('كابتشينو', drinksId, 4000, 1200, 6),
    ('لاتيه', drinksId, 4500, 1300, 6),
    ('شاي', drinksId, 1500, 300, 3),
    ('عصير برتقال', drinksId, 3000, 1000, 4),
    ('برجر لحم', foodId, 12000, 5000, 15),
    ('بيتزا مارجريتا', foodId, 15000, 6000, 20),
    ('ساندويتش دجاج', foodId, 9000, 3500, 10),
    ('بطاطس مقلية', foodId, 5000, 1500, 8),
    ('تشيز كيك', dessertsId, 6000, 2000, 5),
    ('تيراميسو', dessertsId, 6500, 2200, 5),
    ('براونيز', dessertsId, 5500, 1800, 5),
  ];

  final coffeeIds = <String>[];
  for (final (name, catId, price, cost, prep) in products) {
    final id = _uuid.v4();
    if (name == 'قهوة تركي' || name == 'كابتشينو' || name == 'لاتيه') {
      coffeeIds.add(id);
    }
    await db.productsDao.insertProduct(
      ProductsCompanion.insert(
        id: id,
        categoryId: catId,
        name: name,
        price: price,
        cost: Value(cost),
        preparationTime: Value(prep),
      ),
    );
  }

  // Sample modifiers: "Size" group for the first coffee product
  if (coffeeIds.isNotEmpty) {
    final groupId = _uuid.v4();
    await db.productsDao.insertModifierGroup(
      ModifierGroupsCompanion.insert(
        id: groupId,
        productId: coffeeIds.first,
        name: 'الحجم',
        isRequired: const Value(true),
        maxSelections: const Value(1),
      ),
    );
    await db.productsDao.insertModifier(
      ModifiersCompanion.insert(
        id: _uuid.v4(),
        groupId: groupId,
        name: 'صغير',
        extraPrice: const Value(0),
      ),
    );
    await db.productsDao.insertModifier(
      ModifiersCompanion.insert(
        id: _uuid.v4(),
        groupId: groupId,
        name: 'وسط',
        extraPrice: const Value(500),
      ),
    );
    await db.productsDao.insertModifier(
      ModifiersCompanion.insert(
        id: _uuid.v4(),
        groupId: groupId,
        name: 'كبير',
        extraPrice: const Value(1000),
      ),
    );
  }

  // Employees
  await db.employeesDao.insertEmployee(
    EmployeesCompanion.insert(
      id: _uuid.v4(),
      name: 'المدير',
      pin: '0000',
      role: EmployeeRole.admin,
    ),
  );
  await db.employeesDao.insertEmployee(
    EmployeesCompanion.insert(
      id: _uuid.v4(),
      name: 'الكاشير',
      pin: '1234',
      role: EmployeeRole.cashier,
    ),
  );
  await db.employeesDao.insertEmployee(
    EmployeesCompanion.insert(
      id: _uuid.v4(),
      name: 'الجرسون',
      pin: '5678',
      role: EmployeeRole.waiter,
    ),
  );
}

/// Turns past orders that carry a phone number into customers: one customer
/// per phone (latest name wins), every distinct address remembered, and the
/// orders linked. Order rows themselves are not otherwise changed.
Future<void> _backfillCustomers(AppDatabase db) async {
  final rows = await db
      .customSelect(
        "SELECT id, customer_name, customer_phone, customer_address FROM orders "
        "WHERE TRIM(customer_phone) != '' ORDER BY created_at, rowid",
      )
      .get();
  final idByPhone = <String, String>{};
  for (final r in rows) {
    final phone = normalizePhone(r.read<String>('customer_phone'));
    if (phone.isEmpty) continue;
    final name = r.read<String>('customer_name').trim();
    var id = idByPhone[phone];
    if (id == null) {
      id = await db.customersDao.createCustomer(name.isEmpty ? phone : name);
      await db.customersDao.addPhone(id, phone);
      idByPhone[phone] = id;
    } else if (name.isNotEmpty) {
      await db.customersDao.updateCustomer(id, name: name);
    }
    await db.customersDao.addAddress(id, r.read<String>('customer_address'));
    await db.customStatement('UPDATE orders SET customer_id = ? WHERE id = ?', [
      id,
      r.read<String>('id'),
    ]);
  }
}

/// Default daily slots handing over to each other; editable in the admin panel.
Future<void> _seedShiftSchedules(AppDatabase db) async {
  if ((await db.employeesDao.getSchedules()).isNotEmpty) return;
  for (final (i, name, start, end) in [
    (0, 'الوردية الصباحية', 8 * 60, 16 * 60),
    (1, 'الوردية المسائية', 16 * 60, 0),
    (2, 'الوردية الليلية', 0, 8 * 60),
  ]) {
    await db.employeesDao.saveSchedule(
      ShiftSchedulesCompanion.insert(
        id: _uuid.v4(),
        name: name,
        startMinute: start,
        endMinute: end,
        displayOrder: Value(i),
      ),
    );
  }
}
