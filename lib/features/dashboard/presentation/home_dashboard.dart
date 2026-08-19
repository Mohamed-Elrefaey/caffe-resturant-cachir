import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../auth/application/auth_provider.dart';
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final employee = auth.employee;
    final shift = auth.shift;

    return Scaffold(
      appBar: AppBar(
        title: Text(employee != null ? 'أهلاً، ${employee.name}' : 'الرئيسية'),
        actions: [
          if (employee != null) Chip(label: Text(_roleLabel(employee.role))),
          const Gap(12),
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined),
            tooltip: 'إدارة الطلبات',
            onPressed: () => context.go('/orders'),
          ),
          IconButton(
            icon: const Icon(Icons.event_available_outlined),
            tooltip: 'الحجوزات',
            onPressed: () => context.go('/reservations'),
          ),
          IconButton(
            icon: const Icon(Icons.soup_kitchen_outlined),
            tooltip: 'شاشة المطبخ',
            onPressed: () => context.go('/kitchen'),
          ),
          if (employee != null &&
              (employee.role == EmployeeRole.admin || employee.role == EmployeeRole.manager))
            IconButton(
              icon: const Icon(Icons.request_quote_outlined),
              tooltip: 'المصروفات',
              onPressed: () => context.go('/expenses'),
            ),
          if (employee != null && employee.role == EmployeeRole.admin)
            IconButton(
              icon: const Icon(Icons.restaurant_menu_outlined),
              tooltip: 'إدارة القائمة',
              onPressed: () => context.go('/menu-management'),
            ),
          if (employee != null && employee.role == EmployeeRole.admin)
            IconButton(
              icon: const Icon(Icons.badge_outlined),
              tooltip: 'إدارة الموظفين',
              onPressed: () => context.go('/employees'),
            ),
          if (employee != null && employee.role == EmployeeRole.admin)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'الإعدادات',
              onPressed: () => context.go('/settings'),
            ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'تسجيل الخروج',
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
          const Gap(8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _ShiftInfoCard(shift: shift)),
                const Gap(16),
                const _LiveClockCard(),
              ],
            ),
            const Gap(20),
            const _QuickStatsRow(),
            const Gap(24),
            Text('إجراءات سريعة', style: Theme.of(context).textTheme.titleMedium),
            const Gap(12),
            const _QuickActionsGrid(),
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
          child: Text('لا توجد وردية نشطة', style: Theme.of(context).textTheme.bodyMedium),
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
                  Text('الوردية بدأت الساعة ${DateFormat.jm('ar').format(startedLocal)}'),
                  Text('منذ $hours س $minutes د', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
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
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          children: [
            Text(
              DateFormat.Hms('ar').format(_now),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            Text(DateFormat.yMMMMd('ar').format(_now), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _QuickStatsRow extends ConsumerWidget {
  const _QuickStatsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sales = ref.watch(todaySalesProvider);
    final openOrders = ref.watch(openOrdersCountProvider);
    final occupied = ref.watch(occupiedTablesCountProvider);
    final total = ref.watch(totalTablesCountProvider);

    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.payments_outlined,
            label: 'مبيعات اليوم',
            value: sales.when(
              data: (v) => formatMoney(v),
              loading: () => '...',
              error: (_, _) => '-',
            ),
            color: AppColors.success,
          ),
        ),
        const Gap(12),
        Expanded(
          child: _StatCard(
            icon: Icons.receipt_long_outlined,
            label: 'طلبات مفتوحة',
            value: openOrders.when(
              data: (v) => '$v',
              loading: () => '...',
              error: (_, _) => '-',
            ),
            color: AppColors.info,
          ),
        ),
        const Gap(12),
        Expanded(
          child: _StatCard(
            icon: Icons.table_bar_outlined,
            label: 'طاولات مشغولة',
            value: occupied.when(
              data: (o) => total.when(
                data: (t) => '$o / $t',
                loading: () => '$o',
                error: (_, _) => '$o',
              ),
              loading: () => '...',
              error: (_, _) => '-',
            ),
            color: AppColors.warning,
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const Gap(10),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid();

  @override
  Widget build(BuildContext context) {
    final actions = [
      (Icons.add_circle_outline, 'طلب جديد', '/pos'),
      (Icons.table_restaurant_outlined, 'الطاولات', '/tables'),
      (Icons.takeout_dining_outlined, 'تيك أواي', '/takeaway'),
      (Icons.bar_chart_outlined, 'التقارير', '/reports'),
    ];

    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.2,
      children: [
        for (final (icon, label, route) in actions)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.go(route),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 32, color: AppColors.gold),
                  const Gap(8),
                  Text(label, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
