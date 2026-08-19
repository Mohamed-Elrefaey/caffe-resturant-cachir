import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'connection/connection.dart';
import 'daos/categories_dao.dart';
import 'daos/employees_dao.dart';
import 'daos/expenses_dao.dart';
import 'daos/orders_dao.dart';
import 'daos/products_dao.dart';
import 'daos/reservations_dao.dart';
import 'daos/sections_tables_dao.dart';
import 'tables.dart';

part 'database.g.dart';

const _uuid = Uuid();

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
  ],
  daos: [
    CategoriesDao,
    ProductsDao,
    SectionsTablesDao,
    EmployeesDao,
    OrdersDao,
    ReservationsDao,
    ExpensesDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seed(this);
        },
      );
}

Future<void> _seed(AppDatabase db) async {
  // Sections
  final indoorId = _uuid.v4();
  final terraceId = _uuid.v4();
  await db.sectionsTablesDao.insertSection(SectionsCompanion.insert(
    id: indoorId,
    name: 'صالة داخلية',
    type: const Value(SectionType.indoor),
  ));
  await db.sectionsTablesDao.insertSection(SectionsCompanion.insert(
    id: terraceId,
    name: 'تراس',
    type: const Value(SectionType.terrace),
  ));

  // Tables: 5 indoor, 3 terrace
  for (var i = 1; i <= 5; i++) {
    await db.sectionsTablesDao.insertTable(TablesTbCompanion.insert(
      id: _uuid.v4(),
      sectionId: indoorId,
      name: 'طاولة $i',
      capacity: const Value(4),
    ));
  }
  for (var i = 1; i <= 3; i++) {
    await db.sectionsTablesDao.insertTable(TablesTbCompanion.insert(
      id: _uuid.v4(),
      sectionId: terraceId,
      name: 'تراس $i',
      capacity: const Value(4),
    ));
  }

  // Categories
  final drinksId = _uuid.v4();
  final foodId = _uuid.v4();
  final dessertsId = _uuid.v4();
  await db.categoriesDao.insertCategory(CategoriesCompanion.insert(
    id: drinksId,
    name: 'مشروبات',
    icon: const Value('☕'),
    color: const Value(0xFFC9A84C),
    displayOrder: const Value(0),
  ));
  await db.categoriesDao.insertCategory(CategoriesCompanion.insert(
    id: foodId,
    name: 'أكل',
    icon: const Value('🍔'),
    color: const Value(0xFFE0B03F),
    displayOrder: const Value(1),
  ));
  await db.categoriesDao.insertCategory(CategoriesCompanion.insert(
    id: dessertsId,
    name: 'حلويات',
    icon: const Value('🍰'),
    color: const Value(0xFFE0554E),
    displayOrder: const Value(2),
  ));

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
    await db.productsDao.insertProduct(ProductsCompanion.insert(
      id: id,
      categoryId: catId,
      name: name,
      price: price,
      cost: Value(cost),
      preparationTime: Value(prep),
    ));
  }

  // Sample modifiers: "Size" group for the first coffee product
  if (coffeeIds.isNotEmpty) {
    final groupId = _uuid.v4();
    await db.productsDao.insertModifierGroup(ModifierGroupsCompanion.insert(
      id: groupId,
      productId: coffeeIds.first,
      name: 'الحجم',
      isRequired: const Value(true),
      maxSelections: const Value(1),
    ));
    await db.productsDao.insertModifier(ModifiersCompanion.insert(
      id: _uuid.v4(),
      groupId: groupId,
      name: 'صغير',
      extraPrice: const Value(0),
    ));
    await db.productsDao.insertModifier(ModifiersCompanion.insert(
      id: _uuid.v4(),
      groupId: groupId,
      name: 'وسط',
      extraPrice: const Value(500),
    ));
    await db.productsDao.insertModifier(ModifiersCompanion.insert(
      id: _uuid.v4(),
      groupId: groupId,
      name: 'كبير',
      extraPrice: const Value(1000),
    ));
  }

  // Employees
  await db.employeesDao.insertEmployee(EmployeesCompanion.insert(
    id: _uuid.v4(),
    name: 'المدير',
    pin: '0000',
    role: EmployeeRole.admin,
  ));
  await db.employeesDao.insertEmployee(EmployeesCompanion.insert(
    id: _uuid.v4(),
    name: 'الكاشير',
    pin: '1234',
    role: EmployeeRole.cashier,
  ));
  await db.employeesDao.insertEmployee(EmployeesCompanion.insert(
    id: _uuid.v4(),
    name: 'الجرسون',
    pin: '5678',
    role: EmployeeRole.waiter,
  ));
}
