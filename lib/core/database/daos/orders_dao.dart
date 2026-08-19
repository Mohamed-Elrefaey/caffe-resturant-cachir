import 'package:drift/drift.dart';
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

@DriftAccessor(tables: [Orders, OrderItems, OrderItemModifiers, TablesTb])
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
    return (select(orders)
          ..where((t) =>
              t.status.equalsValue(OrderStatus.paid) & t.paidAt.isBetweenValues(start, end)))
        .get();
  }

  Stream<List<Order>> watchAllOrders() {
    return (select(orders)..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();
  }

  Future<Order?> getOrderById(String id) =>
      (select(orders)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Order?> watchOrderById(String id) =>
      (select(orders)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<Order?> getOpenOrderForTable(String tableId) {
    return (select(orders)
          ..where((t) =>
              t.tableId.equals(tableId) &
              t.status.equalsValue(OrderStatus.paid).not() &
              t.status.equalsValue(OrderStatus.cancelled).not())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .getSingleOrNull();
  }

  Stream<Order?> watchOpenOrderForTable(String tableId) {
    return (select(orders)
          ..where((t) =>
              t.tableId.equals(tableId) &
              t.status.equalsValue(OrderStatus.paid).not() &
              t.status.equalsValue(OrderStatus.cancelled).not())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watchSingleOrNull();
  }

  Future<void> reassignItemsToOrder(String fromOrderId, String toOrderId) async {
    await (update(orderItems)..where((t) => t.orderId.equals(fromOrderId)))
        .write(OrderItemsCompanion(orderId: Value(toOrderId)));
  }

  /// Merges the open order of [secondaryTableId] into the open order of
  /// [primaryTableId]. If the primary table has no open order yet, the
  /// secondary order is simply reassigned to it.
  Future<void> mergeTables(String primaryTableId, String secondaryTableId) async {
    final primaryOrder = await getOpenOrderForTable(primaryTableId);
    final secondaryOrder = await getOpenOrderForTable(secondaryTableId);
    if (secondaryOrder == null) return;

    if (primaryOrder == null) {
      await updateOrder(OrdersCompanion(
        id: Value(secondaryOrder.id),
        tableId: Value(primaryTableId),
      ));
    } else {
      await reassignItemsToOrder(secondaryOrder.id, primaryOrder.id);
      await updateOrder(OrdersCompanion(
        id: Value(secondaryOrder.id),
        status: const Value(OrderStatus.cancelled),
      ));
    }
  }

  Future<void> transferOrder(String orderId, String newTableId) async {
    await updateOrder(OrdersCompanion(id: Value(orderId), tableId: Value(newTableId)));
  }

  Stream<List<OrderItem>> watchItemsForOrder(String orderId) {
    return (select(orderItems)..where((t) => t.orderId.equals(orderId))).watch();
  }

  Future<List<OrderItem>> itemsForOrder(String orderId) {
    return (select(orderItems)..where((t) => t.orderId.equals(orderId))).get();
  }

  Future<List<OrderItemModifier>> modifiersForItem(String orderItemId) {
    return (select(orderItemModifiers)..where((t) => t.orderItemId.equals(orderItemId))).get();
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
    final rows = await (update(orders)..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> insertOrderItem(OrderItemsCompanion entry) => into(orderItems).insert(entry);

  Future<bool> updateOrderItem(OrderItemsCompanion entry) async {
    final rows =
        await (update(orderItems)..where((t) => t.id.equals(entry.id.value))).write(entry);
    return rows > 0;
  }

  Future<int> deleteOrderItem(String id) =>
      (delete(orderItems)..where((t) => t.id.equals(id))).go();

  Future<int> insertOrderItemModifier(OrderItemModifiersCompanion entry) =>
      into(orderItemModifiers).insert(entry);

  Future<void> deleteModifiersForItem(String orderItemId) async {
    await (delete(orderItemModifiers)..where((t) => t.orderItemId.equals(orderItemId))).go();
  }

  Future<void> markItemsSentToKitchen(List<String> itemIds) async {
    await batch((b) {
      for (final id in itemIds) {
        b.update(
          orderItems,
          const OrderItemsCompanion(
            sentToKitchen: Value(true),
            status: Value(OrderItemStatus.inKitchen),
          ),
          where: (t) => t.id.equals(id),
        );
      }
    });
  }

  Stream<List<OrderItem>> watchKitchenItems() {
    return (select(orderItems)
          ..where((t) =>
              t.status.equalsValue(OrderItemStatus.inKitchen) |
              t.status.equalsValue(OrderItemStatus.pending) & t.sentToKitchen.equals(true)))
        .watch();
  }

  Future<void> setItemStatus(String itemId, OrderItemStatus status) {
    return (update(orderItems)..where((t) => t.id.equals(itemId)))
        .write(OrderItemsCompanion(status: Value(status)));
  }
}
