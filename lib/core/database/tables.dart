import 'package:drift/drift.dart';

// Money is stored as integers (piastres/cents) everywhere.
// Timestamps are stored as UTC DateTime, converted to local time in the UI layer.

/// Which station a category belongs to for print routing.
/// 'kitchen' items go to the main kitchen printer.
/// 'bar' items go to the main bar printer.
/// 'general' items go to whichever matches.
enum CategoryDepartment { kitchen, bar, general }

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('🍽️'))();
  IntColumn get color => integer().withDefault(const Constant(0xFFC9A84C))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get displayOrder => integer().withDefault(const Constant(0))();

  /// Station: 'kitchen', 'bar', or 'general' (default).
  TextColumn get department =>
      textEnum<CategoryDepartment>().withDefault(const Constant('general'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Print mode for the whole system.
enum PrintMode {
  /// Mode 1: one printer handles customer receipt + kitchen + bar.
  mainPrinter,

  /// Mode 2: three printers — customer, main kitchen, main bar.
  threePrinters,

  /// Mode 3: unlimited category-based printers.
  categoryBased,
}

/// Type of a configured printer.
enum PrinterType { customer, mainKitchen, mainBar, category }

/// A printer entry configured by the admin.
class Printers extends Table {
  TextColumn get id => text()();

  /// Display name chosen by the admin, e.g. "Pizza Printer".
  TextColumn get name => text()();

  /// Role of this printer in routing.
  TextColumn get type => textEnum<PrinterType>()();

  /// The OS-level printer name returned by Printing.listPrinters().
  TextColumn get systemName => text().withDefault(const Constant(''))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// Thermal roll width in mm (58 or 80).
  IntColumn get paperWidth => integer().withDefault(const Constant(80))();
  IntColumn get displayOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Many-to-many: which categories a PrinterType.category printer handles.
class PrinterCategories extends Table {
  TextColumn get printerId => text().references(Printers, #id)();
  TextColumn get categoryId => text().references(Categories, #id)();

  @override
  Set<Column> get primaryKey => {printerId, categoryId};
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
  IntColumn get preparationTime =>
      integer().withDefault(const Constant(0))(); // minutes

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
  IntColumn get extraPrice =>
      integer().withDefault(const Constant(0))(); // piastres

  @override
  Set<Column> get primaryKey => {id};
}

enum SectionType { indoor, outdoor, bar, terrace }

class Sections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type =>
      textEnum<SectionType>().withDefault(const Constant('indoor'))();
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

/// A daily shift slot, e.g. 08:00 → 16:00. Times are minutes after midnight;
/// an end at or before the start means the shift crosses midnight.
class ShiftSchedules extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get startMinute => integer()();
  IntColumn get endMinute => integer()();
  IntColumn get displayOrder => integer().withDefault(const Constant(0))();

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
  TextColumn get scheduleId => text().nullable()();
  TextColumn get scheduleName => text().withDefault(const Constant(''))();

  /// When the shift is due to end according to its schedule.
  DateTimeColumn get plannedEnd => dateTime().nullable()();

  /// Cashier name typed when opening the shift; printed on receipts.
  TextColumn get cashierName => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

enum OrderType { dineIn, takeaway, delivery }

enum OrderStatus { open, inKitchen, ready, paid, cancelled }

enum DiscountType { fixed, percent }

enum PaymentMethod { cash, card, split }

class Orders extends Table {
  TextColumn get id => text()();
  TextColumn get tableId => text().nullable().references(TablesTb, #id)();
  TextColumn get employeeId => text().references(Employees, #id)();
  TextColumn get type => textEnum<OrderType>()();
  TextColumn get status =>
      textEnum<OrderStatus>().withDefault(const Constant('open'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get paidAt => dateTime().nullable()();
  IntColumn get totalAmount => integer().withDefault(const Constant(0))();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  TextColumn get discountType =>
      textEnum<DiscountType>().withDefault(const Constant('fixed'))();
  IntColumn get tax => integer().withDefault(
    const Constant(0),
  )(); // stored as basis points *100 (e.g. 1400 = 14.00%)
  TextColumn get paymentMethod => textEnum<PaymentMethod>().nullable()();
  TextColumn get customerName => text().withDefault(const Constant(''))();
  TextColumn get customerPhone => text().withDefault(const Constant(''))();
  TextColumn get customerAddress => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get orderNumber => integer().withDefault(const Constant(0))();
  IntColumn get cashReceived => integer().nullable()();
  IntColumn get cardReceived => integer().nullable()();
  IntColumn get deliveryFee =>
      integer().withDefault(const Constant(0))(); // piastres
  IntColumn get serviceCharge =>
      integer().withDefault(const Constant(0))(); // piastres, dine-in only
  TextColumn get customerId => text().nullable()();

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
  TextColumn get status =>
      textEnum<OrderItemStatus>().withDefault(const Constant('pending'))();
  BoolColumn get sentToKitchen =>
      boolean().withDefault(const Constant(false))();
  IntColumn get sentQuantity => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A customer can have several phones; each phone belongs to one customer.
class CustomerPhones extends Table {
  TextColumn get id => text()();
  TextColumn get customerId => text().references(Customers, #id)();
  TextColumn get phone => text().unique()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CustomerAddress')
class CustomerAddresses extends Table {
  TextColumn get id => text()();
  TextColumn get customerId => text().references(Customers, #id)();
  TextColumn get address => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class OrderBatches extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  IntColumn get batchNumber => integer()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text()();
  TextColumn get source => text().withDefault(const Constant('pos'))();

  @override
  Set<Column> get primaryKey => {id};
}

class OrderBatchItems extends Table {
  TextColumn get id => text()();
  TextColumn get batchId => text().references(OrderBatches, #id)();
  TextColumn get orderItemId => text().references(OrderItems, #id)();
  IntColumn get quantity => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

enum PrintJobStatus { pending, printing, printed, failed, cancelled }

class PrintJobs extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().nullable()();
  TextColumn get batchId => text().nullable()();
  TextColumn get printerId => text().nullable()();
  TextColumn get printerSystemName => text().withDefault(const Constant(''))();
  TextColumn get ticketType => text()();
  TextColumn get department => text().withDefault(const Constant(''))();
  TextColumn get payload => text().withDefault(const Constant(''))();
  IntColumn get copies => integer().withDefault(const Constant(1))();
  TextColumn get status =>
      textEnum<PrintJobStatus>().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get printedAt => dateTime().nullable()();
  TextColumn get error => text().withDefault(const Constant(''))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get employeeId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get orderId => text().nullable()();
  TextColumn get action => text()();
  TextColumn get details => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

class OrderItemModifiers extends Table {
  TextColumn get id => text()();
  TextColumn get orderItemId => text().references(OrderItems, #id)();
  TextColumn get modifierName => text()();
  IntColumn get extraPrice => integer().withDefault(const Constant(0))();
  TextColumn get kind => text().withDefault(const Constant(''))();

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
  TextColumn get status =>
      textEnum<ReservationStatus>().withDefault(const Constant('upcoming'))();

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
