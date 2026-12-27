import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../database.dart';
import '../tables.dart';

part 'orders_dao.g.dart';

class OrderWithItems {
  final Order order;
  final List<OrderItemWithModifiers> items;
  OrderWithItems(this.order, this.items);
}

class OrderItemWithModifiers {
  final OrderItem item;
  final List<OrderItemModifier> modifiers;
  OrderItemWithModifiers(this.item, this.modifiers);
}

const _uuid = Uuid();

class KitchenBatch {
  final String id;
  final int batchNumber;
  final List<({OrderItem item, int quantity})> items;
  KitchenBatch(this.id, this.batchNumber, this.items);
}

@DriftAccessor(
  tables: [
    Orders,
    OrderItems,
    OrderItemModifiers,
    TablesTb,
    OrderBatches,
    OrderBatchItems,
    AuditLogs,
  ],
)
class OrdersDao extends DatabaseAccessor<AppDatabase> with _$OrdersDaoMixin {
  OrdersDao(super.db);

  Future<int> nextOrderNumber() async {
    final query = selectOnly(orders)..addColumns([orders.orderNumber.max()]);
    final row = await query.getSingleOrNull();
    final maxVal = row?.read(orders.orderNumber.max());
    return (maxVal ?? 0) + 1;
  }

  Stream<List<Order>> watchByStatus(OrderStatus status) {
    return (select(orders)
          ..where((t) => t.status.equalsValue(status))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<List<Order>> paidOrdersBetween(DateTime start, DateTime end) {
    return (select(orders)..where(
          (t) =>
              t.status.equalsValue(OrderStatus.paid) &
              t.paidAt.isBetweenValues(start, end),
        ))
        .get();
  }

  Stream<List<Order>> watchAllOrders() {
    return (select(
      orders,
    )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();
  }

  Future<Order?> getOrderById(String id) =>
      (select(orders)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Order?> watchOrderById(String id) =>
      (select(orders)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<Order?> getOpenOrderForTable(String tableId) {
    return (select(orders)
          ..where(
            (t) =>
                t.tableId.equals(tableId) &
                t.status.equalsValue(OrderStatus.paid).not() &
                t.status.equalsValue(OrderStatus.cancelled).not(),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .getSingleOrNull();
  }

  Stream<Order?> watchOpenOrderForTable(String tableId) {
    return (select(orders)
          ..where(
            (t) =>
                t.tableId.equals(tableId) &
                t.status.equalsValue(OrderStatus.paid).not() &
                t.status.equalsValue(OrderStatus.cancelled).not(),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watchSingleOrNull();
  }

  Future<void> reassignItemsToOrder(
    String fromOrderId,
    String toOrderId,
  ) async {
    await (update(orderItems)..where((t) => t.orderId.equals(fromOrderId)))
        .write(OrderItemsCompanion(orderId: Value(toOrderId)));
  }

  /// Merges the open order of [secondaryTableId] into the open order of
  /// [primaryTableId]. If the primary table has no open order yet, the
  /// secondary order is simply reassigned to it.
  Future<void> mergeTables(
    String primaryTableId,
    String secondaryTableId,
  ) async {
    final primaryOrder = await getOpenOrderForTable(primaryTableId);
    final secondaryOrder = await getOpenOrderForTable(secondaryTableId);
    if (secondaryOrder == null) return;

    if (primaryOrder == null) {
      await updateOrder(
        OrdersCompanion(
          id: Value(secondaryOrder.id),
          tableId: Value(primaryTableId),
        ),
      );
    } else {
      await reassignItemsToOrder(secondaryOrder.id, primaryOrder.id);
      await updateOrder(
        OrdersCompanion(
          id: Value(secondaryOrder.id),
          status: const Value(OrderStatus.cancelled),
        ),
      );
    }
  }

  Future<void> transferOrder(String orderId, String newTableId) async {
    await updateOrder(
      OrdersCompanion(id: Value(orderId), tableId: Value(newTableId)),
    );
  }

  /// Live value of an order's items incl. modifier extras (before tax/discount),
  /// used for orders that are not paid yet.
  Stream<int> watchOrderValue(String orderId) => customSelect(
    'SELECT COALESCE(SUM((i.price + COALESCE((SELECT SUM(m.extra_price) FROM order_item_modifiers m '
    'WHERE m.order_item_id = i.id), 0)) * i.quantity), 0) AS v FROM order_items i WHERE i.order_id = ?',
    variables: [Variable.withString(orderId)],
    readsFrom: {orderItems, orderItemModifiers},
  ).watchSingle().map((r) => r.read<int>('v'));

  Stream<List<OrderItem>> watchItemsForOrder(String orderId) {
    return (select(
      orderItems,
    )..where((t) => t.orderId.equals(orderId))).watch();
  }

  Future<List<OrderItem>> itemsForOrder(String orderId) {
    return (select(orderItems)..where((t) => t.orderId.equals(orderId))).get();
  }

  Future<List<OrderItemModifier>> modifiersForItem(String orderItemId) {
    return (select(
      orderItemModifiers,
    )..where((t) => t.orderItemId.equals(orderItemId))).get();
  }

  Future<OrderWithItems> getFullOrder(String orderId) async {
    final order = await getOrderById(orderId);
    final items = await itemsForOrder(orderId);
    final itemsWithMods = <OrderItemWithModifiers>[];
    for (final item in items) {
      final mods = await modifiersForItem(item.id);
      itemsWithMods.add(OrderItemWithModifiers(item, mods));
    }
    return OrderWithItems(order!, itemsWithMods);
  }

  Future<String> insertOrder(OrdersCompanion entry) async {
    await into(orders).insert(entry);
    return entry.id.value;
  }

  Future<bool> updateOrder(OrdersCompanion entry) async {
    final rows = await (update(
      orders,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> insertOrderItem(OrderItemsCompanion entry) =>
      into(orderItems).insert(entry);

  Future<bool> updateOrderItem(OrderItemsCompanion entry) async {
    final rows = await (update(
      orderItems,
    )..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteOrderItem(String id) =>
      (delete(orderItems)..where((t) => t.id.equals(id))).go();

  Future<int> insertOrderItemModifier(OrderItemModifiersCompanion entry) =>
      into(orderItemModifiers).insert(entry);

  Future<void> deleteModifiersForItem(String orderItemId) async {
    await (delete(
      orderItemModifiers,
    )..where((t) => t.orderItemId.equals(orderItemId))).go();
  }

  /// Sets an item's ordered quantity. Going below the already-sent quantity is
  /// only allowed with [allowBelowSent] (manager permission) and lowers
  /// sentQuantity too, so a later re-add is sent as new instead of being lost.
  /// Quantity 0 removes the item. Every change is audit-logged.
  Future<void> changeItemQuantity({
    required String itemId,
    required int newQuantity,
    required String? employeeId,
    bool allowBelowSent = false,
  }) => transaction(() async {
    final item = await (select(
      orderItems,
    )..where((t) => t.id.equals(itemId))).getSingleOrNull();
    if (item == null) return;
    final qty = newQuantity < 0 ? 0 : newQuantity;
    final cancelsSent = qty < item.sentQuantity;
    if (cancelsSent && !allowBelowSent) {
      throw StateError('cannot reduce below sent quantity without permission');
    }
    if (qty == 0) {
      await deleteModifiersForItem(itemId);
      await deleteOrderItem(itemId);
    } else {
      await (update(orderItems)..where((t) => t.id.equals(itemId))).write(
        OrderItemsCompanion(
          quantity: Value(qty),
          sentQuantity: cancelsSent ? Value(qty) : const Value.absent(),
        ),
      );
    }
    await logAudit(
      employeeId: employeeId,
      orderId: item.orderId,
      action: cancelsSent ? 'cancel_sent_item' : 'modify_item',
      details:
          '${item.name}: ${item.quantity} → $qty'
          '${item.sentQuantity > 0 ? ' (sent ${item.sentQuantity})' : ''}',
    );
  });

  /// Atomically snapshots every unsent quantity into a new batch and marks it
  /// sent. Returns null when nothing is pending, so repeated clicks are no-ops.
  Future<KitchenBatch?> createKitchenBatch({
    required String orderId,
    required String employeeId,
    String source = 'pos',
  }) {
    return transaction(() async {
      final items = await (select(
        orderItems,
      )..where((t) => t.orderId.equals(orderId))).get();
      final pending = [
        for (final i in items)
          if (i.quantity > i.sentQuantity)
            (item: i, quantity: i.quantity - i.sentQuantity),
      ];
      if (pending.isEmpty) return null;

      final maxRow =
          await (selectOnly(orderBatches)
                ..addColumns([orderBatches.batchNumber.max()])
                ..where(orderBatches.orderId.equals(orderId)))
              .getSingleOrNull();
      final batchNumber =
          (maxRow?.read(orderBatches.batchNumber.max()) ?? 0) + 1;
      final batchId = '$orderId-b$batchNumber';

      await into(orderBatches).insert(
        OrderBatchesCompanion.insert(
          id: batchId,
          orderId: orderId,
          batchNumber: batchNumber,
          createdAt: DateTime.now().toUtc(),
          createdBy: employeeId,
          source: Value(source),
        ),
      );
      for (final p in pending) {
        await into(orderBatchItems).insert(
          OrderBatchItemsCompanion.insert(
            id: '$batchId-${p.item.id}',
            batchId: batchId,
            orderItemId: p.item.id,
            quantity: p.quantity,
          ),
        );
        await (update(orderItems)..where((t) => t.id.equals(p.item.id))).write(
          OrderItemsCompanion(
            sentQuantity: Value(p.item.quantity),
            sentToKitchen: const Value(true),
            status: const Value(OrderItemStatus.inKitchen),
          ),
        );
      }
      await logAudit(
        employeeId: employeeId,
        orderId: orderId,
        action: batchNumber == 1 ? 'send_to_kitchen' : 'send_additional',
        details:
            'batch $batchNumber: ${pending.map((p) => '${p.quantity}x ${p.item.name}').join(', ')}',
      );
      return KitchenBatch(batchId, batchNumber, pending);
    });
  }

  Future<List<OrderBatche>> batchesForOrder(String orderId) =>
      (select(orderBatches)
            ..where((t) => t.orderId.equals(orderId))
            ..orderBy([(t) => OrderingTerm.asc(t.batchNumber)]))
          .get();

  Future<void> logAudit({
    String? employeeId,
    String? orderId,
    required String action,
    String details = '',
  }) async {
    final now = DateTime.now().toUtc();
    await into(auditLogs).insert(
      AuditLogsCompanion.insert(
        id: _uuid.v4(),
        employeeId: Value(employeeId),
        orderId: Value(orderId),
        createdAt: now,
        action: action,
        details: Value(details),
      ),
    );
  }

  Stream<List<AuditLog>> watchAuditLogs({int limit = 500}) =>
      (select(auditLogs)
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
            ..limit(limit))
          .watch();
}
