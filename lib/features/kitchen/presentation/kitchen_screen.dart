import 'dart:async';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';

class KitchenScreen extends ConsumerStatefulWidget {
  const KitchenScreen({super.key});

  @override
  ConsumerState<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends ConsumerState<KitchenScreen> {
  List<OrderItem> _items = [];
  final Map<String, List<OrderItemModifier>> _modsCache = {};
  final Map<String, Order> _ordersCache = {};
  final Map<String, TablesTbData?> _tablesCache = {};
  StreamSubscription<List<OrderItem>>? _sub;

  @override
  void initState() {
    super.initState();
    final dao = ref.read(ordersDaoProvider);
    _sub = dao.watchKitchenItems().listen((items) async {
      for (final item in items) {
        if (!_modsCache.containsKey(item.id)) {
          _modsCache[item.id] = await dao.modifiersForItem(item.id);
        }
        if (!_ordersCache.containsKey(item.orderId)) {
          final order = await dao.getOrderById(item.orderId);
          if (order != null) {
            _ordersCache[item.orderId] = order;
            if (order.tableId != null && !_tablesCache.containsKey(order.tableId)) {
              _tablesCache[order.tableId!] =
                  await ref.read(sectionsTablesDaoProvider).getTable(order.tableId!);
            }
          }
        }
      }
      if (mounted) setState(() => _items = items);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _markReady(OrderItem item) async {
    final dao = ref.read(ordersDaoProvider);
    await dao.setItemStatus(item.id, OrderItemStatus.ready);

    final siblings = await dao.itemsForOrder(item.orderId);
    final allReady = siblings.every((i) =>
        i.id == item.id ||
        i.status == OrderItemStatus.ready ||
        i.status == OrderItemStatus.served);
    if (allReady) {
      await dao.updateOrder(
        OrdersCompanion(id: Value(item.orderId), status: const Value(OrderStatus.ready)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<OrderItem>>{};
    for (final item in _items) {
      grouped.putIfAbsent(item.orderId, () => []).add(item);
    }
    final orderIds = grouped.keys.toList()
      ..sort((a, b) {
        final oa = _ordersCache[a]?.createdAt ?? DateTime(0);
        final ob = _ordersCache[b]?.createdAt ?? DateTime(0);
        return oa.compareTo(ob);
      });

    return Scaffold(
      appBar: AppBar(
        title: const Text('شاشة المطبخ'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => context.go('/home'),
        ),
      ),
      body: orderIds.isEmpty
          ? const Center(child: Text('لا توجد طلبات في المطبخ حاليًا'))
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 320,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.8,
              ),
              itemCount: orderIds.length,
              itemBuilder: (context, i) {
                final orderId = orderIds[i];
                final order = _ordersCache[orderId];
                final table = order?.tableId != null ? _tablesCache[order!.tableId] : null;
                final label = order == null
                    ? ''
                    : (order.type == OrderType.dineIn
                        ? (table?.name ?? 'صالة')
                        : 'تيك أواي${order.customerName.isNotEmpty ? ' - ${order.customerName}' : ''}');

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('#${order?.orderNumber ?? ''}',
                                style: Theme.of(context).textTheme.titleMedium),
                            const Gap(8),
                            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                        const Divider(),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final item in grouped[orderId]!)
                                _KitchenItemTile(
                                  item: item,
                                  modifiers: _modsCache[item.id] ?? const [],
                                  onMarkReady: () => _markReady(item),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _KitchenItemTile extends StatelessWidget {
  const _KitchenItemTile({
    required this.item,
    required this.modifiers,
    required this.onMarkReady,
  });

  final OrderItem item;
  final List<OrderItemModifier> modifiers;
  final VoidCallback onMarkReady;

  @override
  Widget build(BuildContext context) {
    final isReady = item.status == OrderItemStatus.ready || item.status == OrderItemStatus.served;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${item.quantity} × ${item.name}',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold)),
                for (final m in modifiers)
                  Text('- ${m.modifierName}', style: Theme.of(context).textTheme.bodySmall),
                if (item.notes.isNotEmpty)
                  Text('ملاحظة: ${item.notes}', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (!isReady)
            IconButton(
              icon: const Icon(Icons.check_circle_outline, color: AppColors.success),
              tooltip: 'جاهز',
              onPressed: onMarkReady,
            )
          else
            const Icon(Icons.check_circle, color: AppColors.success),
        ],
      ),
    );
  }
}
