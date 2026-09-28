import 'dart:async';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../../auth/presentation/pin_confirm_dialog.dart';
import '../../customers/presentation/customers_screen.dart';
import '../../menu_management/presentation/menu_management_screen.dart';
import '../../orders/presentation/orders_screen.dart';
import '../../orders/presentation/pos_screen.dart';
import '../application/tables_providers.dart';

const _uuid = Uuid();

class FloorPlanScreen extends ConsumerWidget {
  const FloorPlanScreen({super.key, this.isHome = false});

  /// When true, this screen acts as the cashier's main landing page:
  /// no back arrow, and extra quick-access actions (takeaway, orders,
  /// management, logout) are shown in the app bar instead.
  final bool isHome;

  Future<void> _openManagement(BuildContext context, WidgetRef ref) async {
    final confirmed = await showPinConfirmDialog(
      context,
      ref,
      title: 'تسجيل دخول الإدارة',
      allowedRoles: const [EmployeeRole.admin],
    );
    if (!confirmed || !context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MenuManagementScreen()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectionsAsync = ref.watch(sectionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الطاولات'),
        automaticallyImplyLeading: false,
        leading: isHome
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => Navigator.of(context).pop(),
              ),
        actions: isHome
            ? [
                IconButton(
                  icon: const Icon(Icons.takeout_dining_outlined),
                  tooltip: 'تيك أواي',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PosScreen(mode: PosMode.takeaway)),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delivery_dining_outlined),
                  tooltip: 'دليفري',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PosScreen(mode: PosMode.delivery)),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.people_alt_outlined),
                  tooltip: 'العملاء',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CustomersScreen()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.receipt_long_outlined),
                  tooltip: 'الطلبات',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const OrdersScreen()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.admin_panel_settings_outlined),
                  tooltip: 'لوحة الإدارة',
                  onPressed: () => _openManagement(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: 'تسجيل الخروج',
                  onPressed: () => ref.read(authProvider.notifier).logout(),
                ),
                const Gap(8),
              ]
            : null,
      ),
      body: sectionsAsync.when(
        data: (sections) {
          if (sections.isEmpty) {
            return const Center(child: Text('لا توجد أقسام بعد'));
          }
          return DefaultTabController(
            length: sections.length,
            child: Column(
              children: [
                Material(
                  color: Theme.of(context).cardColor,
                  child: TabBar(
                    isScrollable: true,
                    tabs: [for (final s in sections) Tab(text: s.name)],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [for (final s in sections) _SectionTablesGrid(sectionId: s.id)],
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
    );
  }
}

class _SectionTablesGrid extends ConsumerWidget {
  const _SectionTablesGrid({required this.sectionId});

  final String sectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tablesAsync = ref.watch(tablesForSectionProvider(sectionId));

    return tablesAsync.when(
      data: (tables) {
        if (tables.isEmpty) {
          return const Center(child: Text('لا توجد طاولات في هذا القسم'));
        }
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 1.1,
          ),
          itemCount: tables.length,
          itemBuilder: (context, i) => _TableCard(table: tables[i]),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ: $e')),
    );
  }
}

class _TableCard extends ConsumerStatefulWidget {
  const _TableCard({required this.table});

  final TablesTbData table;

  @override
  ConsumerState<_TableCard> createState() => _TableCardState();
}

class _TableCardState extends ConsumerState<_TableCard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    final orderAsync = ref.watch(openOrderForTableProvider(table.id));
    final reservationAsync = table.isOccupied
        ? const AsyncValue<Reservation?>.data(null)
        : ref.watch(upcomingReservationForTableProvider(table.id));

    final order = orderAsync.value;
    final reservation = reservationAsync.value;

    final isReserved = !table.isOccupied && reservation != null;
    final color = table.isOccupied
        ? AppColors.tableOccupied
        : (isReserved ? AppColors.tableReserved : AppColors.tableFree);

    String? elapsed;
    if (table.isOccupied && order != null) {
      final started = order.createdAt.toLocal();
      final diff = DateTime.now().difference(started);
      elapsed = '${diff.inHours} س ${diff.inMinutes % 60} د';
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _onTap(context, table, order),
        onLongPress: () => _showOptions(context, table, order, reservation),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const Gap(6),
                  Expanded(
                    child: Text(table.name,
                        style: Theme.of(context).textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              const Gap(4),
              Text('يتسع ${table.capacity}', style: Theme.of(context).textTheme.bodySmall),
              const Spacer(),
              if (table.isOccupied) ...[
                if (elapsed != null) Text(elapsed, style: Theme.of(context).textTheme.bodySmall),
                if (order != null) Text(formatMoney(order.totalAmount), style: Theme.of(context).textTheme.titleSmall),
                if (order != null)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => PosScreen(orderId: order.id)),
                          ),
                          icon: const Icon(Icons.point_of_sale, size: 16),
                          label: const Text('دفع / فاتورة', style: TextStyle(fontSize: 11)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            minimumSize: const Size(0, 32),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ],
                  ),
              ] else if (isReserved) ...[
                Text('محجوزة', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.tableReserved)),
              ] else
                Text('متاحة', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.tableFree)),
            ],
          ),
        ),
      ),
    );
  }

  void _onTap(BuildContext context, TablesTbData table, Order? order) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PosScreen(tableId: table.id)),
    );
  }

  void _showOptions(BuildContext context, TablesTbData table, Order? order, Reservation? reservation) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(table.name, style: Theme.of(context).textTheme.titleMedium),
              ),
              const Divider(height: 1),
              if (table.isOccupied) ...[
                ListTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: const Text('نقل الطلب لطاولة أخرى'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _transferOrderDialog(context, table, order);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.call_merge),
                  title: const Text('دمج مع طاولة أخرى'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _mergeTablesDialog(context, table);
                  },
                ),
              ] else if (reservation != null) ...[
                ListTile(
                  leading: const Icon(Icons.event_busy),
                  title: const Text('إلغاء الحجز'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await ref.read(reservationsDaoProvider).updateReservation(
                          ReservationsCompanion(
                            id: Value(reservation.id),
                            status: const Value(ReservationStatus.cancelled),
                          ),
                        );
                  },
                ),
              ] else ...[
                ListTile(
                  leading: const Icon(Icons.event_available),
                  title: const Text('حجز الطاولة'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _reserveTableDialog(context, table);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _reserveTableDialog(BuildContext context, TablesTbData table) async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final partySizeController = TextEditingController(text: table.capacity.toString());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حجز ${table.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'اسم العميل'), autofocus: true),
            TextField(controller: phoneController, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
            TextField(
              controller: partySizeController,
              decoration: const InputDecoration(labelText: 'عدد الأفراد'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('تأكيد الحجز')),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(reservationsDaoProvider).insertReservation(ReservationsCompanion.insert(
          id: _uuid.v4(),
          tableId: table.id,
          customerName: nameController.text.trim().isEmpty ? 'عميل' : nameController.text.trim(),
          customerPhone: Value(phoneController.text.trim()),
          partySize: Value(int.tryParse(partySizeController.text.trim()) ?? table.capacity),
          reservedAt: DateTime.now().toUtc(),
        ));
  }

  Future<void> _transferOrderDialog(BuildContext context, TablesTbData table, Order? order) async {
    if (order == null) return;
    final allTables = await ref.read(sectionsTablesDaoProvider).allTables();
    final freeTables = allTables.where((t) => t.id != table.id && !t.isOccupied).toList();

    if (!context.mounted) return;
    if (freeTables.isEmpty) return;

    final target = await showDialog<TablesTbData>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('اختر الطاولة الجديدة'),
        children: [
          for (final t in freeTables)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(t),
              child: Text(t.name),
            ),
        ],
      ),
    );

    if (target == null) return;
    final ordersDao = ref.read(ordersDaoProvider);
    final tablesDao = ref.read(sectionsTablesDaoProvider);
    await ordersDao.transferOrder(order.id, target.id);
    await tablesDao.setOccupied(table.id, false);
    await tablesDao.setOccupied(target.id, true);
    await ordersDao.logAudit(
      employeeId: ref.read(authProvider).employee?.id,
      orderId: order.id,
      action: 'table_transfer',
      details: '${table.name} → ${target.name}',
    );
  }

  Future<void> _mergeTablesDialog(BuildContext context, TablesTbData table) async {
    final allTables = await ref.read(sectionsTablesDaoProvider).allTables();
    final occupiedTables = allTables.where((t) => t.id != table.id && t.isOccupied).toList();

    if (!context.mounted) return;
    if (occupiedTables.isEmpty) return;

    final target = await showDialog<TablesTbData>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('دمج مع أي طاولة؟'),
        children: [
          for (final t in occupiedTables)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(t),
              child: Text(t.name),
            ),
        ],
      ),
    );

    if (target == null) return;
    final ordersDao = ref.read(ordersDaoProvider);
    final tablesDao = ref.read(sectionsTablesDaoProvider);
    await ordersDao.mergeTables(table.id, target.id);
    await tablesDao.setOccupied(target.id, false);
    await ordersDao.logAudit(
      employeeId: ref.read(authProvider).employee?.id,
      orderId: (await ordersDao.getOpenOrderForTable(table.id))?.id,
      action: 'table_merge',
      details: '${target.name} → ${table.name}',
    );
  }
}

