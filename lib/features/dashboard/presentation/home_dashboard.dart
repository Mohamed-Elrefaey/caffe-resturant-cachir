import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';

import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
import '../../auth/presentation/pin_confirm_dialog.dart';
import '../../auth/presentation/shift_button.dart';
import '../../customers/presentation/customers_screen.dart';
import '../../employees/presentation/employees_screen.dart';
import '../../expenses/presentation/expenses_screen.dart';
import '../../menu_management/presentation/menu_management_screen.dart';
import '../../orders/presentation/orders_screen.dart';
import '../../orders/presentation/pos_screen.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../reservations/presentation/reservations_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../tables/presentation/floor_plan_screen.dart';
import '../application/dashboard_providers.dart';

class HomeDashboardScreen extends ConsumerWidget {
  const HomeDashboardScreen({super.key});

  String _roleLabel(dynamic role) {
    switch (role.toString()) {
      case 'EmployeeRole.admin':
        return 'مدير عام';
      case 'EmployeeRole.manager':
        return 'مدير فرع';
      case 'EmployeeRole.cashier':
        return 'كاشير';
      case 'EmployeeRole.waiter':
        return 'جرسون';
      default:
        return '';
    }
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _openAdmin(
    BuildContext context,
    WidgetRef ref,
    EmployeeRole role,
  ) async {
    if (role == EmployeeRole.admin || role == EmployeeRole.manager) {
      _push(context, const SettingsScreen());
      return;
    }
    final confirmed = await showPinConfirmDialog(
      context,
      ref,
      title: 'تسجيل دخول الإدارة',
      allowedRoles: const [EmployeeRole.admin, EmployeeRole.manager],
    );
    if (confirmed && context.mounted) _push(context, const SettingsScreen());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final employee = auth.employee;
    final shift = auth.shift;
    final isAdminOrManager =
        employee != null &&
        (employee.role == EmployeeRole.admin ||
            employee.role == EmployeeRole.manager);

    return Scaffold(
      appBar: AppBar(
        title: Text(employee != null ? 'أهلاً، ${employee.name}' : 'الرئيسية'),
        actions: [
          if (employee != null) Chip(label: Text(_roleLabel(employee.role))),
          const Gap(12),
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined),
            tooltip: 'إدارة الطلبات',
            onPressed: () => _push(context, const OrdersScreen()),
          ),
          IconButton(
            icon: const Icon(Icons.people_alt_outlined),
            tooltip: 'العملاء',
            onPressed: () => _push(context, const CustomersScreen()),
          ),
          IconButton(
            icon: const Icon(Icons.event_available_outlined),
            tooltip: 'الحجوزات',
            onPressed: () => _push(context, const ReservationsScreen()),
          ),
          if (isAdminOrManager)
            IconButton(
              icon: const Icon(Icons.request_quote_outlined),
              tooltip: 'المصروفات',
              onPressed: () => _push(context, const ExpensesScreen()),
            ),
          IconButton(
            icon: const Icon(Icons.admin_panel_settings_outlined),
            tooltip: 'لوحة الإدارة',
            onPressed: () => _openAdmin(
              context,
              ref,
              employee?.role ?? EmployeeRole.cashier,
            ),
          ),
          if (employee != null && employee.role == EmployeeRole.admin)
            IconButton(
              icon: const Icon(Icons.restaurant_menu_outlined),
              tooltip: 'إدارة القائمة',
              onPressed: () => _push(context, const MenuManagementScreen()),
            ),
          if (employee != null && employee.role == EmployeeRole.admin)
            IconButton(
              icon: const Icon(Icons.badge_outlined),
              tooltip: 'إدارة الموظفين',
              onPressed: () => _push(context, const EmployeesScreen()),
            ),
          const ShiftButton(),
          const Gap(8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ShiftInfoCard(shift: shift),
            const Gap(16),
            const _QuickStatsRow(),
            const Gap(28),
            Row(
              children: [
                const Icon(Icons.bolt, color: AppColors.gold),
                const Gap(6),
                Text(
                  'إجراءات سريعة',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const Gap(14),
            _QuickActionsGrid(onPush: _push),
          ],
        ),
      ),
    );
  }
}

class _ShiftInfoCard extends StatefulWidget {
  const _ShiftInfoCard({required this.shift});

  final dynamic shift;

  @override
  State<_ShiftInfoCard> createState() => _ShiftInfoCardState();
}

class _ShiftInfoCardState extends State<_ShiftInfoCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shift = widget.shift;
    if (shift == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'لا توجد وردية نشطة',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }

    final startedLocal = shift.startedAt.toLocal();
    final elapsed = DateTime.now().difference(startedLocal);
    final hours = elapsed.inHours;
    final minutes = elapsed.inMinutes % 60;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.timer_outlined, color: AppColors.gold),
            const Gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الوردية بدأت الساعة ${DateFormat.jm('ar').format(startedLocal)}',
                  ),
                  Text(
                    'منذ $hours س $minutes د',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _cardBorder = Color(0x1FFFFFFF);

/// Dark rounded surface with a hairline border; gold border on hover.
class _Panel extends StatefulWidget {
  const _Panel({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = _hover && widget.onTap != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: active
              ? Color.alphaBlend(
                  AppColors.gold.withValues(alpha: 0.06),
                  Theme.of(context).cardColor,
                )
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? AppColors.gold : _cardBorder,
            width: active ? 1.4 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onTap,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _IconBubble extends StatelessWidget {
  const _IconBubble(this.icon, this.color, {this.size = 56});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.valueIcon,
    this.footer,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final IconData? valueIcon;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (valueIcon != null) ...[
                      Icon(valueIcon, size: 18, color: theme.hintColor),
                      const Gap(6),
                    ],
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const Gap(4),
                Text(label, style: theme.textTheme.bodySmall),
                if (footer != null) ...[
                  const Gap(6),
                  Text(
                    footer!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Gap(12),
          _IconBubble(icon, color, size: 52),
        ],
      ),
    );
  }
}

class _LiveClockCard extends StatefulWidget {
  const _LiveClockCard();

  @override
  State<_LiveClockCard> createState() => _LiveClockCardState();
}

class _LiveClockCardState extends State<_LiveClockCard> {
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _StatCard(
    icon: Icons.schedule,
    color: AppColors.gold,
    value: DateFormat('HH:mm:ss').format(_now),
    label: 'الوقت الحالي',
    footer: DateFormat.yMMMMEEEEd('ar').format(_now),
  );
}

class _QuickStatsRow extends ConsumerWidget {
  const _QuickStatsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String v<T>(AsyncValue<T> a, String Function(T) f) =>
        a.when(data: f, loading: () => '...', error: (_, _) => '-');
    final occupied = ref.watch(occupiedTablesCountProvider);
    final total = ref.watch(totalTablesCountProvider);

    final cards = [
      _StatCard(
        icon: Icons.timer_outlined,
        color: AppColors.gold,
        label: 'متوسط قيمة الطلب',
        value: v(ref.watch(todayAverageOrderProvider), formatMoney),
      ),
      _StatCard(
        icon: Icons.savings_outlined,
        color: AppColors.gold,
        label: 'مبيعات اليوم',
        value: v(ref.watch(todaySalesProvider), formatMoney),
      ),
      _StatCard(
        icon: Icons.table_bar_outlined,
        color: AppColors.gold,
        label: 'طلبات مفتوحة',
        valueIcon: Icons.receipt_long_outlined,
        value: v(ref.watch(openOrdersCountProvider), (n) => '$n'),
      ),
      _StatCard(
        icon: Icons.groups_outlined,
        color: AppColors.gold,
        label: 'طاولات مشغولة',
        valueIcon: Icons.person_outline,
        value: v(occupied, (o) => '$o / ${total.value ?? '-'}'),
      ),
      const _LiveClockCard(),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 900) {
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final card in cards)
                SizedBox(width: (c.maxWidth - 12) / 2, child: card),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, card) in cards.indexed) ...[
                if (i > 0) const Gap(12),
                Expanded(flex: i == cards.length - 1 ? 5 : 4, child: card),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid({required this.onPush});

  final void Function(BuildContext, Widget) onPush;

  @override
  Widget build(BuildContext context) {
    final actions = [
      (
        Icons.table_restaurant_outlined,
        Colors.white70,
        'الطاولات',
        'إدارة طاولات المطعم',
        const FloorPlanScreen(),
      ),
      (
        Icons.takeout_dining_outlined,
        Colors.white70,
        'تيك أواي',
        'طلبات الاستلام الخارجي',
        const PosScreen(mode: PosMode.takeaway),
      ),
      (
        Icons.delivery_dining_outlined,
        AppColors.success,
        'دليفري',
        'إدارة طلبات التوصيل',
        const PosScreen(mode: PosMode.delivery),
      ),
      (
        Icons.bar_chart_rounded,
        AppColors.gold,
        'التقارير',
        'عرض التقارير والإحصائيات',
        const ReportsScreen(),
      ),
    ];
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final columns = c.maxWidth < 700 ? 2 : 4;
        final width = (c.maxWidth - 16 * (columns - 1)) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final (icon, color, title, subtitle, screen) in actions)
              SizedBox(
                width: width,
                child: _Panel(
                  onTap: () => onPush(context, screen),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 28,
                  ),
                  child: Column(
                    children: [
                      _IconBubble(icon, color, size: 72),
                      const Gap(16),
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Gap(6),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const Gap(20),
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        // arrow_back is mirrored in RTL, so it points right like the design.
                        child: const Icon(Icons.arrow_back, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
