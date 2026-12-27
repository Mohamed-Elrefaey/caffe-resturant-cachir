import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/dao_providers.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/tables.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/toast.dart';
import '../../auth/application/auth_provider.dart';
import '../../orders/application/order_workflow_service.dart';
import '../shift_logic.dart';
import '../shift_providers.dart';
import '../shift_service.dart';

String _time(DateTime d) {
  final l = d.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'ص' : 'م'}';
}

String _method(PaymentMethod? m) => switch (m) {
  PaymentMethod.cash => 'نقدي',
  PaymentMethod.card => 'بطاقة',
  PaymentMethod.split => 'مقسم',
  null => '',
};

/// Detailed end-of-shift count (جرد): totals, paid orders, orders carried over
/// to the next shift, cancelled orders, items sold and the drawer count.
/// Closing prints the report, ends the shift and starts the handover.
class ShiftCloseScreen extends ConsumerStatefulWidget {
  const ShiftCloseScreen({super.key, this.dueByTime = false});

  /// Opened automatically because the scheduled end arrived (allows snooze).
  final bool dueByTime;

  @override
  ConsumerState<ShiftCloseScreen> createState() => _ShiftCloseScreenState();
}

class _ShiftCloseScreenState extends ConsumerState<ShiftCloseScreen> {
  late final Future<ShiftReportData?> _report = _load();
  final _counted = TextEditingController();
  bool _closing = false;

  Future<ShiftReportData?> _load() async {
    final shift = await ref.read(authProvider.notifier).currentShift();
    if (shift == null) return null;
    final r = await buildShiftReport(
      ref.read(appDatabaseProvider),
      shift,
      DateTime.now().toUtc(),
    );
    _counted.text = (r.totals.expectedCash / 100).toStringAsFixed(2);
    return r;
  }

  int get _countedCents =>
      ((double.tryParse(_counted.text.trim()) ?? 0) * 100).round();

  @override
  Widget build(BuildContext context) {
    return HeroMode(enabled: false, child: _scaffold(context));
  }

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.dueByTime,
        title: Text(
          widget.dueByTime ? 'انتهى وقت الوردية — جرد الوردية' : 'جرد الوردية',
        ),
      ),
      body: FutureBuilder<ShiftReportData?>(
        future: _report,
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.connectionState == ConnectionState.done
                ? const Center(child: Text('لا توجد وردية مفتوحة'))
                : const Center(child: CircularProgressIndicator());
          }
          final r = snap.data!;
          final t = r.totals;
          final diff = _countedCents - t.expectedCash;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      '${r.shift.scheduleName.isEmpty ? 'الوردية' : r.shift.scheduleName} • ${r.employeeName} • '
                      'من ${_time(r.shift.startedAt)} إلى ${_time(r.until)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Gap(12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _Stat('الطلبات المدفوعة', '${t.paidOrders}'),
                        _Stat('إجمالي المبيعات', formatMoney(t.totalSales)),
                        _Stat('نقدي', formatMoney(t.cashSales)),
                        _Stat('بطاقة', formatMoney(t.cardSales)),
                        _Stat('الخصومات', formatMoney(t.discounts)),
                        _Stat('التوصيل', formatMoney(t.deliveryFees)),
                        _Stat('الخدمة', formatMoney(t.serviceCharges)),
                        _Stat('المصروفات', formatMoney(t.expenses)),
                        _Stat(
                          'مرحّلة للوردية التالية',
                          '${r.carriedOver.length}',
                          color: r.carriedOver.isEmpty ? null : Colors.orange,
                        ),
                      ],
                    ),
                    const Gap(16),
                    _OrdersCard(
                      title:
                          'طاولات وطلبات لم تُحاسَب — تُرحَّل للوردية التالية',
                      lines: r.carriedOver,
                      color: Colors.orange,
                      footer:
                          'إجمالي قيمتها: ${formatMoney(r.carriedOverValue)}',
                    ),
                    _OrdersCard(
                      title: 'الطلبات المدفوعة',
                      lines: r.paid,
                      showMethod: true,
                    ),
                    _OrdersCard(
                      title: 'الطلبات الملغاة',
                      lines: r.cancelled,
                      color: AppColors.dangerText,
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'الأصناف المباعة',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (r.itemsSold.isEmpty) const Text('لا يوجد'),
                            for (final e in r.itemsSold.entries)
                              Row(
                                children: [
                                  Expanded(child: Text(e.key)),
                                  Text('× ${e.value}'),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 360,
                child: Card(
                  margin: const EdgeInsets.all(16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'جرد الدرج',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const Gap(8),
                        _Line('الرصيد الافتتاحي', formatMoney(t.openingCash)),
                        _Line('+ مبيعات نقدية', formatMoney(t.cashSales)),
                        _Line('− مصروفات', formatMoney(t.expenses)),
                        const Divider(),
                        _Line(
                          'المتوقع في الدرج',
                          formatMoney(t.expectedCash),
                          bold: true,
                        ),
                        const Gap(12),
                        TextField(
                          controller: _counted,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'المبلغ الفعلي بالدرج',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const Gap(8),
                        Text(
                          diff == 0
                              ? 'مطابق'
                              : (diff > 0
                                    ? 'زيادة ${formatMoney(diff)}'
                                    : 'عجز ${formatMoney(-diff)}'),
                          style: TextStyle(
                            color: diff == 0
                                ? AppColors.success
                                : AppColors.dangerText,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.dangerFill,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.print_outlined),
                          label: const Text('طباعة الجرد وإنهاء الوردية'),
                          onPressed: _closing ? null : () => _close(r),
                        ),
                        if (widget.dueByTime) ...[
                          const Gap(8),
                          OutlinedButton(
                            onPressed: _closing
                                ? null
                                : () {
                                    ref
                                        .read(shiftSnoozeProvider.notifier)
                                        .snoozeFor(
                                          const Duration(minutes: 5),
                                          ref.read(clockProvider)(),
                                        );
                                    Navigator.pop(context);
                                  },
                            child: const Text('تذكير بعد 5 دقائق'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _close(ShiftReportData r) async {
    setState(() => _closing = true);
    final counted = _countedCents;
    final until = DateTime.now().toUtc();
    final printed = await ref
        .read(orderWorkflowProvider)
        .printShiftReport(r.shift.id, until: until, countedCash: counted);
    await ref.read(authProvider.notifier).endShift(counted);
    ref.read(shiftSnoozeProvider.notifier).clear();

    final schedules = await ref.read(employeesDaoProvider).getSchedules();
    final current = schedules
        .where((s) => s.id == r.shift.scheduleId)
        .firstOrNull;
    final next = current == null
        ? currentSchedule(schedules, ref.read(clockProvider)())
        : nextSchedule(schedules, current);
    ref.read(handoverProvider.notifier).set(Handover(next?.id, counted));
    if (!mounted) return;

    // No scheduled shifts: nothing to hand over to — just return home.
    if (schedules.isEmpty) {
      final nav = Navigator.of(context);
      nav.popUntil((route) => route.isFirst);
      showToast(
        nav.context,
        printed
            ? 'تم إنهاء الوردية وطباعة الجرد'
            : 'تم إنهاء الوردية — فشلت طباعة الجرد',
        kind: printed ? ToastKind.success : ToastKind.warning,
        overlayState: nav.overlay,
      );
      return;
    }

    final signOut = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('تسليم الوردية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              printed
                  ? 'تم إنهاء الوردية وطباعة الجرد.'
                  : 'تم إنهاء الوردية — فشلت طباعة الجرد (تأكد من توصيل طابعة الكاشير).',
            ),
            const Gap(8),
            if (next != null) Text('الوردية التالية: ${scheduleLabel(next)}'),
            Text('الرصيد المُسلَّم في الدرج: ${formatMoney(counted)}'),
            if (r.carriedOver.isNotEmpty)
              Text(
                'طلبات مرحّلة: ${r.carriedOver.length} بقيمة ${formatMoney(r.carriedOverValue)}',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('متابعة بنفس الحساب'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تسجيل دخول الكاشير التالي'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (signOut == true) ref.read(authProvider.notifier).signOut();
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 180,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const Gap(4),
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: color),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontWeight: bold ? FontWeight.bold : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _OrdersCard extends StatelessWidget {
  const _OrdersCard({
    required this.title,
    required this.lines,
    this.color,
    this.footer,
    this.showMethod = false,
  });
  final String title;
  final List<ShiftOrderLine> lines;
  final Color? color;
  final String? footer;
  final bool showMethod;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$title (${lines.length})',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: color),
          ),
          if (lines.isEmpty) const Text('لا يوجد'),
          for (final o in lines)
            Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 70),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Text('#${o.orderNumber}'),
                  ),
                ),
                Expanded(child: Text(o.label)),
                if (showMethod)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 70),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Text(_method(o.method)),
                    ),
                  ),
                Text(formatMoney(o.amount)),
              ],
            ),
          if (footer != null && lines.isNotEmpty) ...[
            const Divider(),
            Text(footer!, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ],
      ),
    ),
  );
}
