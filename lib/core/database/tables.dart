import 'package:drift/drift.dart';

// Money is stored as integers (piastres/cents) everywhere.
// Timestamps are stored as UTC DateTime, converted to local time in the UI layer.

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('🍽️'))();
  IntColumn get color => integer().withDefault(const Constant(0xFFC9A84C))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get displayOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class Products extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get price => integer()(); // piastres
  IntColumn get cost => integer().withDefault(const Constant(0))(); // piastres
  BlobColumn get imageBytes => blob().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get preparationTime => integer().withDefault(const Constant(0))(); // minutes

  @override
  Set<Column> get primaryKey => {id};
}

class ModifierGroups extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get name => text()();
  BoolColumn get isRequired => boolean().withDefault(const Constant(false))();
  IntColumn get maxSelections => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

class Modifiers extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text().references(ModifierGroups, #id)();
  TextColumn get name => text()();
  IntColumn get extraPrice => integer().withDefault(const Constant(0))(); // piastres

  @override
  Set<Column> get primaryKey => {id};
}

enum SectionType { indoor, outdoor, bar, terrace }

class Sections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => textEnum<SectionType>().withDefault(const Constant('indoor'))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class TablesTb extends Table {
  TextColumn get id => text()();
  TextColumn get sectionId => text().references(Sections, #id)();
  TextColumn get name => text()();
  IntColumn get capacity => integer().withDefault(const Constant(4))();
  BoolColumn get isOccupied => boolean().withDefault(const Constant(false))();
  RealColumn get positionX => real().withDefault(const Constant(0))();
  RealColumn get positionY => real().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

enum EmployeeRole { admin, manager, cashier, waiter }

class Employees extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get pin => text()(); // 4-digit
  TextColumn get role => textEnum<EmployeeRole>()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class Shifts extends Table {
  TextColumn get id => text()();
  TextColumn get employeeId => text().references(Employees, #id)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  IntColumn get openingCash => integer().withDefault(const Constant(0))();
  IntColumn get closingCash => integer().nullable()();
  IntColumn get totalSales => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

enum OrderType { dineIn, takeaway }

enum OrderStatus { open, inKitchen, ready, paid, cancelled }

enum DiscountType { fixed, percent }

enum PaymentMethod { cash, card, split }

class Orders extends Table {
  TextColumn get id => text()();
  TextColumn get tableId => text().nullable().references(TablesTb, #id)();
  TextColumn get employeeId => text().references(Employees, #id)();
  TextColumn get type => textEnum<OrderType>()();
  TextColumn get status => textEnum<OrderStatus>().withDefault(const Constant('open'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get paidAt => dateTime().nullable()();
  IntColumn get totalAmount => integer().withDefault(const Constant(0))();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  TextColumn get discountType => textEnum<DiscountType>().withDefault(const Constant('fixed'))();
  IntColumn get tax => integer().withDefault(const Constant(0))(); // stored as basis points *100 (e.g. 1400 = 14.00%)
  TextColumn get paymentMethod => textEnum<PaymentMethod>().nullable()();
  TextColumn get customerName => text().withDefault(const Constant(''))();
  TextColumn get customerPhone => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get orderNumber => integer().withDefault(const Constant(0))();
  IntColumn get cashReceived => integer().nullable()();
  IntColumn get cardReceived => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

enum OrderItemStatus { pending, inKitchen, ready, served }

class OrderItems extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get name => text()();
  IntColumn get price => integer()(); // unit price at time of order, piastres
  IntColumn get quantity => integer().withDefault(const Constant(1))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get status => textEnum<OrderItemStatus>().withDefault(const Constant('pending'))();
  BoolColumn get sentToKitchen => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class OrderItemModifiers extends Table {
  TextColumn get id => text()();
  TextColumn get orderItemId => text().references(OrderItems, #id)();
  TextColumn get modifierName => text()();
  IntColumn get extraPrice => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

enum ReservationStatus { upcoming, seated, cancelled }

class Reservations extends Table {
  TextColumn get id => text()();
  TextColumn get tableId => text().references(TablesTb, #id)();
  TextColumn get customerName => text()();
  TextColumn get customerPhone => text().withDefault(const Constant(''))();
  IntColumn get partySize => integer().withDefault(const Constant(2))();
  DateTimeColumn get reservedAt => dateTime()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get status => textEnum<ReservationStatus>().withDefault(const Constant('upcoming'))();

  @override
  Set<Column> get primaryKey => {id};
}

class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get employeeId => text().references(Employees, #id)();
  TextColumn get category => text()();
  IntColumn get amount => integer()(); // piastres
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
