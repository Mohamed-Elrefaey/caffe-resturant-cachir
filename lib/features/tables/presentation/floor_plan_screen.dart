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
import '../../auth/presentation/shift_button.dart';
import '../../customers/presentation/customers_screen.dart';
import '../../menu_management/presentation/menu_management_screen.dart';
import '../../orders/presentation/orders_screen.dart';
import '../../orders/presentation/pos_screen.dart';
import '../../orders/application/orders_list_providers.dart';
import '../application/tables_providers.dart';
import 'table_illustration.dart';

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
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const MenuManagementScreen()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {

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
                    MaterialPageRoute(
                      builder: (_) => const PosScreen(mode: PosMode.takeaway),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delivery_dining_outlined),
                  tooltip: 'دليفري',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PosScreen(mode: PosMode.delivery),
                    ),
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
                const ShiftButton(),
                const Gap(8),
              ]
            : null,
      ),
      body: const _TablesBody(),
    );
  }
}

enum _TableFilter { all, free, occupied, reserved }

enum _TableState { free, occupied, reserved }

/// Filter chips, search and the tables grid (one tab per section when there
/// are several sections).
class _TablesBody extends ConsumerStatefulWidget {
  const _TablesBody();

  @override
  ConsumerState<_TablesBody> createState() => _TablesBodyState();
}

class _TablesBodyState extends ConsumerState<_TablesBody> {
  _TableFilter _filter = _TableFilter.all;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final sectionsAsync = ref.watch(sectionsProvider);
    Widget chip(_TableFilter f, String label, {Color? dot, IconData? icon}) {
      final selected = _filter == f;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => setState(() => _filter = f),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.success.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: selected
                    ? AppColors.success.withValues(alpha: 0.6)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 18, color: AppColors.success),
                if (dot != null)
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                const Gap(8),
                Text(label),
              ],
            ),
          ),
        ),
      );
    }

    return sectionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ: $e')),
      data: (sections) {
        if (sections.isEmpty) {
          return const Center(child: Text('لا توجد أقسام بعد'));
        }
        final filters = Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              chip(_TableFilter.all, 'الكل', icon: Icons.grid_view_rounded),
              chip(_TableFilter.free, 'متاحة', dot: AppColors.tableFree),
              chip(
                _TableFilter.occupied,
                'مشغولة',
                dot: AppColors.tableOccupied,
              ),
              chip(
                _TableFilter.reserved,
                'محجوزة',
                dot: AppColors.tableReserved,
              ),
              const Spacer(),
              SizedBox(
                width: 320,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'ابحث برقم الطاولة...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
              ),
            ],
          ),
        );
        Widget grid(String sectionId) => _SectionTablesGrid(
          sectionId: sectionId,
          filter: _filter,
          search: _search,
        );
        if (sections.length == 1) {
          return Column(
            children: [
              filters,
              Expanded(child: grid(sections.first.id)),
            ],
          );
        }
        return DefaultTabController(
          length: sections.length,
          child: Column(
            children: [
              filters,
              TabBar(
                isScrollable: true,
                tabs: [for (final s in sections) Tab(text: s.name)],
              ),
              Expanded(
                child: TabBarView(
                  children: [for (final s in sections) grid(s.id)],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTablesGrid extends ConsumerWidget {
  const _SectionTablesGrid({
    required this.sectionId,
    required this.filter,
    required this.search,
  });

  final String sectionId;
  final _TableFilter filter;
  final String search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tablesAsync = ref.watch(tablesForSectionProvider(sectionId));

    return tablesAsync.when(
      data: (tables) {
        _TableState stateOf(TablesTbData t) {
          if (t.isOccupied) return _TableState.occupied;
          final r = ref.watch(upcomingReservationForTableProvider(t.id)).value;
          return r != null ? _TableState.reserved : _TableState.free;
        }

        final shown = [
          for (final (i, t) in tables.indexed)
            if ((search.isEmpty || t.name.contains(search)) &&
                switch (filter) {
                  _TableFilter.all => true,
                  _TableFilter.free => stateOf(t) == _TableState.free,
                  _TableFilter.occupied => stateOf(t) == _TableState.occupied,
                  _TableFilter.reserved => stateOf(t) == _TableState.reserved,
                })
              (i, t),
        ];
        if (shown.isEmpty) {
          return const Center(child: Text('لا توجد طاولات مطابقة'));
        }
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 360,
            mainAxisSpacing: 18,
            crossAxisSpacing: 18,
            childAspectRatio: 1.05,
          ),
          itemCount: shown.length,
          itemBuilder: (context, i) =>
              _TableCard(table: shown[i].$2, index: shown[i].$1),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('خطأ: $e')),
    );
  }
}

class _TableCard extends ConsumerStatefulWidget {
  const _TableCard({required this.table, required this.index});

  final TablesTbData table;
  final int index;

  @override
  ConsumerState<_TableCard> createState() => _TableCardState();
}

class _TableCardState extends ConsumerState<_TableCard> {
  Timer? _ticker;
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    final theme = Theme.of(context);
    final order = ref.watch(openOrderForTableProvider(table.id)).value;
    final reservation = table.isOccupied
        ? null
        : ref.watch(upcomingReservationForTableProvider(table.id)).value;
    final isReserved = !table.isOccupied && reservation != null;
    final (color, status) = table.isOccupied
        ? (AppColors.tableOccupied, 'مشغولة')
        : (isReserved
              ? (AppColors.tableReserved, 'محجوزة')
              : (AppColors.tableFree, 'متاحة'));

    String? detail;
    if (table.isOccupied && order != null) {
      final diff = DateTime.now().difference(order.createdAt.toLocal());
      detail =
          'منذ ${diff.inHours > 0 ? '${diff.inHours} س ' : ''}${diff.inMinutes % 60} د';
    } else if (isReserved) {
      detail = reservation.customerName;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _hover
                ? color.withValues(alpha: 0.8)
                : Colors.white.withValues(alpha: 0.10),
            width: _hover ? 1.4 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _onTap(context, table, order),
            onLongPress: () => _showOptions(context, table, order, reservation),
            onSecondaryTap: () =>
                _showOptions(context, table, order, reservation),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          table.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      _StatusPill(label: status, color: color),
                    ],
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: TableIllustrationPainter(
                          seats: table.capacity,
                          variant: widget.index,
                          label: _tableNumber(table.name),
                        ),
                      ),
                    ),
                  ),
                  if (detail != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        order != null && table.isOccupied
                            ? '$detail  •  ${formatMoney(ref.watch(orderValueProvider(order.id)).value ?? 0)}'
                            : detail,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textOn(color),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Row(
                    children: [
                      Icon(
                        Icons.groups_outlined,
                        size: 20,
                        color: theme.hintColor,
                      ),
                      const Gap(6),
                      Text(
                        '${table.capacity} أشخاص',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const Spacer(),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.chevron_left, size: 22),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _tableNumber(String name) =>
      RegExp(r'\d+').firstMatch(name)?.group(0) ?? '';

  void _onTap(BuildContext context, TablesTbData table, Order? order) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => PosScreen(tableId: table.id)));
  }

  void _showOptions(
    BuildContext context,
    TablesTbData table,
    Order? order,
    Reservation? reservation,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  table.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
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
                    await ref
                        .read(reservationsDaoProvider)
                        .updateReservation(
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

  Future<void> _reserveTableDialog(
    BuildContext context,
    TablesTbData table,
  ) async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final partySizeController = TextEditingController(
      text: table.capacity.toString(),
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حجز ${table.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'اسم العميل'),
              autofocus: true,
            ),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(labelText: 'رقم الهاتف'),
            ),
            TextField(
              controller: partySizeController,
              decoration: const InputDecoration(labelText: 'عدد الأفراد'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('تأكيد الحجز'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref
        .read(reservationsDaoProvider)
        .insertReservation(
          ReservationsCompanion.insert(
            id: _uuid.v4(),
            tableId: table.id,
            customerName: nameController.text.trim().isEmpty
                ? 'عميل'
                : nameController.text.trim(),
            customerPhone: Value(phoneController.text.trim()),
            partySize: Value(
              int.tryParse(partySizeController.text.trim()) ?? table.capacity,
            ),
            reservedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> _transferOrderDialog(
    BuildContext context,
    TablesTbData table,
    Order? order,
  ) async {
    if (order == null) return;
    final allTables = await ref.read(sectionsTablesDaoProvider).allTables();
    final freeTables = allTables
        .where((t) => t.id != table.id && !t.isOccupied)
        .toList();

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

  Future<void> _mergeTablesDialog(
    BuildContext context,
    TablesTbData table,
  ) async {
    final allTables = await ref.read(sectionsTablesDaoProvider).allTables();
    final occupiedTables = allTables
        .where((t) => t.id != table.id && t.isOccupied)
        .toList();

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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textOn(color),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
