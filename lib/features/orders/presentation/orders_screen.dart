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
    final shifts = ref.watch(allShiftsProvider).value ?? const <Shift>[];
    final ordersAsync = ref.watch(allOrdersProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('الطلبات حسب الورديات'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(),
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
            child: ordersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
              data: (orders) {
                final q = _search.toLowerCase();
                final filtered = q.isEmpty
                    ? orders
                    : orders
                          .where(
                            (o) =>
                                o.orderNumber.toString().contains(q) ||
                                o.customerName.toLowerCase().contains(q),
                          )
                          .toList();
                final groups = groupOrdersByShift(shifts, filtered)
                    // Empty ended shifts only add noise; the running one stays.
                    .where(
                      (g) =>
                          g.orders.isNotEmpty ||
                          (q.isEmpty && g.shift?.endedAt == null),
                    )
                    .toList();
                if (groups.isEmpty) {
                  return const Center(child: Text('لا توجد طلبات'));
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (final g in groups)
                      _ShiftGroup(group: g, expanded: g.orders.isNotEmpty),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

String _clock(DateTime d) {
  final l = d.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '${l.day}/${l.month}  $h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'ص' : 'م'}';
}

/// One shift with every order that belongs to it.
class _ShiftGroup extends ConsumerWidget {
  const _ShiftGroup({required this.group, required this.expanded});

  final ShiftOrders group;
  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = group.shift;
    final running = s != null && s.endedAt == null;
    final cashier = s == null
        ? null
        : ref.watch(employeeNameProvider(s.employeeId)).value;
    final title = s == null
        ? 'طلبات خارج الورديات'
        : [
            s.scheduleName.isEmpty ? 'وردية' : s.scheduleName,
            if (cashier != null && cashier.isNotEmpty) cashier,
          ].join(' • ');
    final period = s == null
        ? ''
        : 'من ${_clock(s.startedAt)} ${s.endedAt == null ? '— جارية' : 'إلى ${_clock(s.endedAt!)}'}';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: expanded,
        shape: const Border(),
        leading: Icon(
          running ? Icons.play_circle_fill : Icons.history,
          color: running ? AppColors.success : null,
        ),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(
          [
            if (period.isNotEmpty) period,
            '${group.orders.length} طلب',
            'مبيعات ${formatMoney(group.paidTotal)}',
          ].join('  •  '),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        children: group.orders.isEmpty
            ? const [
                Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('لا توجد طلبات في هذه الوردية'),
                ),
              ]
            : [for (final o in group.orders) _OrderCard(order: o)],
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiterAsync = ref.watch(employeeNameProvider(order.employeeId));
    final tableAsync = order.tableId != null
        ? ref.watch(tableNameProvider(order.tableId!))
        : null;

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
        leading: Container(
          // Grows with long order numbers instead of clipping them.
          constraints: const BoxConstraints(minWidth: 64),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: _statusColor(order.status).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '#${order.orderNumber}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: _statusColor(order.status),
            ),
          ),
        ),
        title: Text(label),
        subtitle: Text(
          'الجرسون: ${waiterAsync.value ?? '...'} · منذ ${elapsed.inMinutes} د',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatMoney(
                order.status == OrderStatus.paid
                    ? order.totalAmount
                    : ref.watch(orderValueProvider(order.id)).value ?? 0,
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(width: 8),
            Chip(
              label: Text(
                _statusLabel(order.status),
                style: const TextStyle(fontSize: 12),
              ),
              backgroundColor: _statusColor(
                order.status,
              ).withValues(alpha: 0.18),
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
      builder: (context) =>
          _OrderDetailsDialog(order: full.order, items: full.items),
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
    final canManage =
        role == EmployeeRole.admin ||
        role == EmployeeRole.manager ||
        role == EmployeeRole.cashier;
    final canVoid =
        order.status != OrderStatus.paid &&
        order.status != OrderStatus.cancelled;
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
              if (order.customerName.isNotEmpty)
                Text('العميل: ${order.customerName}'),
              if (order.customerPhone.isNotEmpty)
                Text('الهاتف: ${order.customerPhone}'),
              const Divider(),
              for (final entry in items) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${entry.item.quantity} × ${entry.item.name}',
                      ),
                    ),
                    Text(formatMoney(entry.item.price * entry.item.quantity)),
                  ],
                ),
                for (final m in entry.modifiers)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    child: Text(
                      m.extraPrice > 0
                          ? '+ ${m.modifierName} (${formatMoney(m.extraPrice)})'
                          : '- ${m.modifierName}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
              const Divider(),
              if (order.discount > 0)
                _row('الخصم', '- ${formatMoney(order.discount)}'),
              if (order.tax > 0)
                _row(
                  'نسبة الضريبة',
                  '${(order.tax / 100).toStringAsFixed(0)}%',
                ),
              _row(
                order.status == OrderStatus.paid
                    ? 'الإجمالي'
                    : 'قيمة الأصناف حتى الآن',
                formatMoney(
                  order.status == OrderStatus.paid
                      ? order.totalAmount
                      : items.fold<int>(
                          0,
                          (s, e) =>
                              s +
                              (e.item.price +
                                      e.modifiers.fold<int>(
                                        0,
                                        (m, x) => m + x.extraPrice,
                                      )) *
                                  e.item.quantity,
                        ),
                ),
                bold: true,
              ),
              if (order.notes.isNotEmpty) ...[
                const Gap(8),
                Text(
                  'ملاحظات: ${order.notes}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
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
              final confirmed = await showPinConfirmDialog(
                context,
                ref,
                title: 'تأكيد إلغاء الطلب',
              );
              if (!confirmed) return;
              final ordersDao = ref.read(ordersDaoProvider);
              await ordersDao.updateOrder(
                OrdersCompanion(
                  id: Value(order.id),
                  status: const Value(OrderStatus.cancelled),
                ),
              );
              if (order.tableId != null) {
                await ref
                    .read(sectionsTablesDaoProvider)
                    .setOccupied(order.tableId!, false);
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
          Text(
            label,
            style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
          ),
          Text(
            value,
            style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
          ),
        ],
      ),
    );
  }
}
