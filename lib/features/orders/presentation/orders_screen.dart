import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/database/dao_providers.dart';
import '../../../core/database/daos/orders_dao.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../../auth/presentation/pin_confirm_dialog.dart';
import '../application/orders_list_providers.dart';
import 'pos_screen.dart';

const _tabs = [
  OrderStatus.open,
  OrderStatus.inKitchen,
  OrderStatus.ready,
  OrderStatus.paid,
  OrderStatus.cancelled,
];

String _statusLabel(OrderStatus s) {
  switch (s) {
    case OrderStatus.open:
      return 'مفتوحة';
    case OrderStatus.inKitchen:
      return 'في المطبخ';
    case OrderStatus.ready:
      return 'جاهزة';
    case OrderStatus.paid:
      return 'مدفوعة';
    case OrderStatus.cancelled:
      return 'ملغاة';
  }
}

Color _statusColor(OrderStatus s) {
  switch (s) {
    case OrderStatus.open:
      return AppColors.warning;
    case OrderStatus.inKitchen:
      return AppColors.info;
    case OrderStatus.ready:
      return AppColors.success;
    case OrderStatus.paid:
      return AppColors.gold;
    case OrderStatus.cancelled:
      return AppColors.danger;
  }
}

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الطلبات'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_forward),
            onPressed: () => Navigator.of(context).pop(),
          ),
          bottom: TabBar(
            isScrollable: true,
            tabs: [for (final s in _tabs) Tab(text: _statusLabel(s))],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'ابحث برقم الطلب أو اسم العميل...',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [for (final s in _tabs) _OrdersList(status: s, search: _search)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrdersList extends ConsumerWidget {
  const _OrdersList({required this.status, required this.search});

  final OrderStatus status;
  final String search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(ordersByStatusProvider(status));

    return ordersAsync.when(
      data: (orders) {
        final filtered = search.isEmpty
            ? orders
            : orders
                .where((o) =>
                    o.orderNumber.toString().contains(search) ||
                    o.customerName.toLowerCase().contains(search.toLowerCase()))
                .toList();

        if (filtered.isEmpty) {
          return const Center(child: Text('لا توجد طلبات'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: filtered.length,
          itemBuilder: (context, i) => _OrderCard(order: filtered[i]),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ: $e')),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiterAsync = ref.watch(employeeNameProvider(order.employeeId));
    final tableAsync = order.tableId != null ? ref.watch(tableNameProvider(order.tableId!)) : null;

    final label = order.type == OrderType.dineIn
        ? (tableAsync?.value ?? '...')
        : (order.type == OrderType.delivery
            ? 'دليفري${order.customerName.isNotEmpty ? ' - ${order.customerName}' : ''}'
            : 'تيك أواي${order.customerName.isNotEmpty ? ' - ${order.customerName}' : ''}');

    final elapsed = DateTime.now().difference(order.createdAt.toLocal());

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        onTap: () => _showDetails(context, ref),
        leading: CircleAvatar(
          backgroundColor: _statusColor(order.status).withValues(alpha: 0.18),
          child: Text('#${order.orderNumber}', style: const TextStyle(fontSize: 11)),
        ),
        title: Text(label),
        subtitle: Text(
          'الجرسون: ${waiterAsync.value ?? '...'} · منذ ${elapsed.inMinutes} د',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(formatMoney(order.totalAmount), style: Theme.of(context).textTheme.titleSmall),
            Chip(
              label: Text(_statusLabel(order.status), style: const TextStyle(fontSize: 10)),
              backgroundColor: _statusColor(order.status).withValues(alpha: 0.18),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDetails(BuildContext context, WidgetRef ref) async {
    final dao = ref.read(ordersDaoProvider);
    final full = await dao.getFullOrder(order.id);

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (context) => _OrderDetailsDialog(order: full.order, items: full.items),
    );
  }
}

class _OrderDetailsDialog extends ConsumerWidget {
  const _OrderDetailsDialog({required this.order, required this.items});

  final Order order;
  final List<OrderItemWithModifiers> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final role = auth.employee?.role;
    final canManage = role == EmployeeRole.admin || role == EmployeeRole.manager || role == EmployeeRole.cashier;
    final canVoid = order.status != OrderStatus.paid && order.status != OrderStatus.cancelled;
    final canReopen = canVoid;

    return AlertDialog(
      title: Text('طلب #${order.orderNumber}'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (order.customerName.isNotEmpty) Text('العميل: ${order.customerName}'),
              if (order.customerPhone.isNotEmpty) Text('الهاتف: ${order.customerPhone}'),
              const Divider(),
              for (final entry in items) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text('${entry.item.quantity} × ${entry.item.name}')),
                    Text(formatMoney(entry.item.price * entry.item.quantity)),
                  ],
                ),
                for (final m in entry.modifiers)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    child: Text('- ${m.modifierName}', style: Theme.of(context).textTheme.bodySmall),
                  ),
              ],
              const Divider(),
              if (order.discount > 0) _row('الخصم', '- ${formatMoney(order.discount)}'),
              if (order.tax > 0) _row('نسبة الضريبة', '${(order.tax / 100).toStringAsFixed(0)}%'),
              _row('الإجمالي', formatMoney(order.totalAmount), bold: true),
              if (order.notes.isNotEmpty) ...[
                const Gap(8),
                Text('ملاحظات: ${order.notes}', style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('إغلاق')),
        if (canManage && canReopen)
          OutlinedButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
  MaterialPageRoute(builder: (_) => PosScreen(orderId: order.id)),
);
            },
            child: const Text('فتح في نقطة البيع'),
          ),
        if (canManage && canVoid)
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              final confirmed = await showPinConfirmDialog(context, ref, title: 'تأكيد إلغاء الطلب');
              if (!confirmed) return;
              final ordersDao = ref.read(ordersDaoProvider);
              await ordersDao.updateOrder(
                OrdersCompanion(id: Value(order.id), status: const Value(OrderStatus.cancelled)),
              );
              if (order.tableId != null) {
                await ref.read(sectionsTablesDaoProvider).setOccupied(order.tableId!, false);
              }
              await ordersDao.logAudit(
                employeeId: ref.read(authProvider).employee?.id,
                orderId: order.id,
                action: 'cancel_order',
                details: '#${order.orderNumber}',
              );
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('إلغاء الطلب'),
          ),
      ],
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null),
          Text(value, style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null),
        ],
      ),
    );
  }
}

