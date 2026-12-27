import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../../../core/database/tables.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../application/report_pdf_service.dart';
import '../application/reports_providers.dart';

const _categoryColors = [
  AppColors.gold,
  AppColors.info,
  AppColors.success,
  AppColors.warning,
  AppColors.danger,
];

String _paymentLabel(PaymentMethod m) {
  switch (m) {
    case PaymentMethod.cash:
      return 'نقدي';
    case PaymentMethod.card:
      return 'بطاقة';
    case PaymentMethod.split:
      return 'مقسم';
  }
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day);
    _end = _start.add(const Duration(days: 1));
  }

  Future<void> _pickRange() async {
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(
        start: _start,
        end: _end.subtract(const Duration(days: 1)),
      ),
    );
    if (result == null) return;
    setState(() {
      _start = DateTime(
        result.start.year,
        result.start.month,
        result.start.day,
      );
      _end = DateTime(
        result.end.year,
        result.end.month,
        result.end.day,
      ).add(const Duration(days: 1));
    });
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final range = ReportDateRange(_start, _end);
    final reportAsync = ref.watch(reportDataProvider(range));

    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_forward),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range_outlined),
            tooltip: 'تغيير الفترة',
            onPressed: _pickRange,
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'تصدير PDF',
            onPressed: reportAsync.value == null
                ? null
                : () => exportReportPdf(
                    settings: ref.read(settingsProvider),
                    range: range,
                    data: reportAsync.value!,
                  ),
          ),
          const Gap(8),
        ],
      ),
      body: reportAsync.when(
        data: (data) => _ReportBody(
          range: range,
          data: data,
          dateLabel:
              '${_fmt(_start)} - ${_fmt(_end.subtract(const Duration(days: 1)))}',
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({
    required this.range,
    required this.data,
    required this.dateLabel,
  });

  final ReportDateRange range;
  final ReportData data;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(dateLabel, style: Theme.of(context).textTheme.bodyMedium),
          const Gap(12),
          _SummaryGrid(data: data),
          const Gap(24),
          Text(
            'المبيعات حسب الساعة',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Gap(12),
          SizedBox(height: 220, child: _SalesByHourChart(data: data)),
          const Gap(24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المبيعات حسب الفئة',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Gap(12),
                    SizedBox(
                      height: 200,
                      child: _SalesByCategoryChart(data: data),
                    ),
                  ],
                ),
              ),
              const Gap(16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المبيعات حسب طريقة الدفع',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Gap(12),
                    _PaymentMethodBreakdown(data: data),
                  ],
                ),
              ),
            ],
          ),
          const Gap(24),
          Text('أفضل 10 أصناف', style: Theme.of(context).textTheme.titleMedium),
          const Gap(12),
          _TopProductsTable(data: data),
          const Gap(24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ملخص المصروفات والربح',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Gap(8),
                  _row(
                    context,
                    'إجمالي تكلفة البضاعة المباعة',
                    formatMoney(data.totalCogs),
                  ),
                  _row(
                    context,
                    'إجمالي المصروفات',
                    formatMoney(data.totalExpenses),
                  ),
                  const Divider(),
                  _row(
                    context,
                    'صافي الربح',
                    formatMoney(data.netProfit),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          const Gap(24),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
  }) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.gold,
            fontWeight: FontWeight.bold,
          )
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.data});

  final ReportData data;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        'إجمالي المبيعات',
        formatMoney(data.totalSales),
        Icons.payments_outlined,
        AppColors.success,
      ),
      (
        'عدد الطلبات',
        '${data.totalOrders}',
        Icons.receipt_long_outlined,
        AppColors.info,
      ),
      (
        'متوسط الطلب',
        formatMoney(data.avgOrderValue),
        Icons.trending_up_outlined,
        AppColors.gold,
      ),
      (
        'الأكثر مبيعًا',
        data.topProductName,
        Icons.star_outline,
        AppColors.warning,
      ),
    ];

    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.6,
      children: [
        for (final (label, value, icon, color) in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: color),
                  const Gap(8),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SalesByHourChart extends StatelessWidget {
  const _SalesByHourChart({required this.data});

  final ReportData data;

  @override
  Widget build(BuildContext context) {
    if (data.salesByHour.isEmpty) {
      return const Center(child: Text('لا توجد بيانات'));
    }
    final maxY = data.salesByHour.values
        .fold<int>(0, (m, v) => v > m ? v : m)
        .toDouble();

    return BarChart(
      BarChartData(
        maxY: maxY == 0 ? 1 : maxY * 1.2,
        barGroups: [
          for (var h = 0; h < 24; h++)
            if (data.salesByHour[h] != null)
              BarChartGroupData(
                x: h,
                barRods: [
                  BarChartRodData(
                    toY: data.salesByHour[h]!.toDouble(),
                    color: AppColors.gold,
                    width: 10,
                  ),
                ],
              ),
        ],
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) => Text(
                '${value.toInt()}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ),
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
      ),
    );
  }
}

class _SalesByCategoryChart extends StatelessWidget {
  const _SalesByCategoryChart({required this.data});

  final ReportData data;

  @override
  Widget build(BuildContext context) {
    if (data.salesByCategoryName.isEmpty) {
      return const Center(child: Text('لا توجد بيانات'));
    }
    final entries = data.salesByCategoryName.entries.toList();
    final total = entries.fold<int>(0, (s, e) => s + e.value);

    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sections: [
                for (var i = 0; i < entries.length; i++)
                  PieChartSectionData(
                    value: entries[i].value.toDouble(),
                    color: _categoryColors[i % _categoryColors.length],
                    title: total == 0
                        ? ''
                        : '${(entries[i].value / total * 100).round()}%',
                    radius: 60,
                    titleStyle: const TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
              sectionsSpace: 2,
              centerSpaceRadius: 30,
            ),
          ),
        ),
        const Gap(8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < entries.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        color: _categoryColors[i % _categoryColors.length],
                      ),
                      const Gap(6),
                      Expanded(
                        child: Text(
                          entries[i].key,
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PaymentMethodBreakdown extends StatelessWidget {
  const _PaymentMethodBreakdown({required this.data});

  final ReportData data;

  @override
  Widget build(BuildContext context) {
    if (data.salesByPaymentMethod.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 20),
        child: Text('لا توجد بيانات'),
      );
    }
    return Column(
      children: [
        for (final entry in data.salesByPaymentMethod.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_paymentLabel(entry.key)),
                Text(
                  formatMoney(entry.value),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TopProductsTable extends StatelessWidget {
  const _TopProductsTable({required this.data});

  final ReportData data;

  @override
  Widget build(BuildContext context) {
    if (data.topProducts.isEmpty) {
      return const Center(child: Text('لا توجد بيانات'));
    }
    return Card(
      child: DataTable(
        columns: const [
          DataColumn(label: Text('الصنف')),
          DataColumn(label: Text('الكمية')),
          DataColumn(label: Text('الإجمالي')),
        ],
        rows: [
          for (final p in data.topProducts)
            DataRow(
              cells: [
                DataCell(Text(p.name)),
                DataCell(Text('${p.quantity}')),
                DataCell(Text(formatMoney(p.total))),
              ],
            ),
        ],
      ),
    );
  }
}
