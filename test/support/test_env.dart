import 'dart:convert';

import 'package:cafe_pos/core/database/database.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/core/settings/app_settings.dart';
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Records every job that reached the "physical" printer; can simulate
/// offline printers by their Windows name.
class FakePrinter {
  final printed = <PrintJob>[];
  final offline = <String>{};

  Future<void> call(PrintJob job) async {
    if (offline.contains(job.printerSystemName)) {
      throw Exception('printer ${job.printerSystemName} offline');
    }
    printed.add(job);
  }

  List<PrintJob> to(String systemName) =>
      printed.where((j) => j.printerSystemName == systemName).toList();
}

class TestEnv {
  TestEnv._(this.db, this.printer, this.service, this.employeeId);

  final AppDatabase db;
  final FakePrinter printer;
  final OrderWorkflowService service;
  final String employeeId;
  var _orderNumber = 0;

  static Future<TestEnv> create(
    PrintMode mode, {
    String language = 'ar',
    AppSettings? appSettings,
  }) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final printer = FakePrinter();
    final service = OrderWorkflowService(
      db,
      settings: () =>
          appSettings ??
          AppSettings(
            printMode: mode.name,
            language: language,
            businessName: 'Caffe & Resturant',
          ),
      executor: printer.call,
    );
    final admin = await db.employeesDao.getByPin('0000');
    return TestEnv._(db, printer, service, admin!.id);
  }

  Future<String> category(String name, CategoryDepartment dept) async {
    final id = _uuid.v4();
    await db.categoriesDao.insertCategory(
      CategoriesCompanion.insert(id: id, name: name, department: Value(dept)),
    );
    return id;
  }

  Future<String> product(
    String name,
    String categoryId, {
    int price = 1000,
  }) async {
    final id = _uuid.v4();
    await db.productsDao.insertProduct(
      ProductsCompanion.insert(
        id: id,
        categoryId: categoryId,
        name: name,
        price: price,
      ),
    );
    return id;
  }

  Future<String> printerOf(
    PrinterType type,
    String systemName, {
    String? name,
    List<String> categoryIds = const [],
    bool active = true,
    int paperWidth = 80,
  }) async {
    final id = _uuid.v4();
    await db.printersDao.insertPrinter(
      PrintersCompanion.insert(
        id: id,
        name: name ?? systemName,
        type: type,
        systemName: Value(systemName),
        isActive: Value(active),
        paperWidth: Value(paperWidth),
      ),
    );
    if (categoryIds.isNotEmpty) {
      await db.printersDao.setPrinterCategories(id, categoryIds);
    }
    return id;
  }

  Future<TablesTbData> table(String name) async =>
      (await db.sectionsTablesDao.allTables()).firstWhere(
        (t) => t.name == name,
      );

  Future<String> order({
    OrderType type = OrderType.dineIn,
    String? tableId,
  }) async {
    final id = _uuid.v4();
    await db.ordersDao.insertOrder(
      OrdersCompanion.insert(
        id: id,
        employeeId: employeeId,
        type: type,
        createdAt: DateTime.now().toUtc(),
        tableId: Value(tableId),
        orderNumber: Value(++_orderNumber),
        customerName: Value(type == OrderType.delivery ? 'أحمد' : ''),
        customerPhone: Value(type == OrderType.delivery ? '0100' : ''),
        customerAddress: Value(type == OrderType.delivery ? 'شارع 1' : ''),
      ),
    );
    if (tableId != null) await db.sectionsTablesDao.setOccupied(tableId, true);
    return id;
  }

  /// Adds [qty] of a product the way the POS does: merges into the existing
  /// line for that product (no notes), otherwise inserts a new line.
  Future<String> add(
    String orderId,
    String productId,
    int qty, {
    String notes = '',
    List<(String, String, int)> mods = const [],
  }) async {
    final items = await db.ordersDao.itemsForOrder(orderId);
    final existing = items
        .where(
          (i) =>
              i.productId == productId &&
              i.notes.isEmpty &&
              notes.isEmpty &&
              mods.isEmpty,
        )
        .firstOrNull;
    if (existing != null) {
      await db.ordersDao.updateOrderItem(
        OrderItemsCompanion(
          id: Value(existing.id),
          quantity: Value(existing.quantity + qty),
        ),
      );
      return existing.id;
    }
    final product = (await db.productsDao.getById(productId))!;
    final id = _uuid.v4();
    await db.ordersDao.insertOrderItem(
      OrderItemsCompanion.insert(
        id: id,
        orderId: orderId,
        productId: productId,
        name: product.name,
        price: product.price,
        quantity: Value(qty),
        notes: Value(notes),
      ),
    );
    for (final (name, kind, price) in mods) {
      await db.ordersDao.insertOrderItemModifier(
        OrderItemModifiersCompanion.insert(
          id: _uuid.v4(),
          orderItemId: id,
          modifierName: name,
          extraPrice: Value(price),
          kind: Value(kind),
        ),
      );
    }
    return id;
  }

  Future<SendResult> send(String orderId) => service.sendNewItems(
    orderId: orderId,
    employeeId: employeeId,
    waiterName: 'W',
  );

  Future<PayResult> pay(
    String orderId, {
    required bool sendNewItems,
    int total = 0,
  }) => service.payOrder(
    orderId: orderId,
    employeeId: employeeId,
    cashierName: 'C',
    sendNewItems: sendNewItems,
    payment: PaymentInput(
      method: PaymentMethod.cash,
      total: total,
      cashReceived: total,
    ),
  );

  Future<List<PrintJob>> jobs(String orderId) =>
      db.printJobsDao.jobsForOrder(orderId);

  Future<List<OrderBatche>> batches(String orderId) =>
      db.ordersDao.batchesForOrder(orderId);

  Future<OrderItem> item(String id) async => (await (db.select(
    db.orderItems,
  )..where((t) => t.id.equals(id))).getSingle());

  Future<List<String>> auditActions(String orderId) async =>
      (await (db.select(
            db.auditLogs,
          )..where((t) => t.orderId.equals(orderId))).get())
          .map((a) => a.action)
          .toList();
}

/// "qty×name" lines printed on a ticket job, e.g. ["2×Tea", "1×Shawerma"].
List<String> lines(PrintJob job) {
  final items = (jsonDecode(job.payload)['items'] as List)
      .cast<Map<String, dynamic>>();
  return [for (final i in items) '${i['qty']}×${i['name']}'];
}
