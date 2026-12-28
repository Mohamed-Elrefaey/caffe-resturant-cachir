import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/utils/money.dart';
import 'reports_providers.dart';

const bool _demoMode = bool.fromEnvironment('DEMO_MODE');

pw.Font? _reportFont;

Future<pw.Font> _loadFont() async {
  return _reportFont ??= pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'),
  );
}

Future<void> exportReportPdf({
  required AppSettings settings,
  required ReportDateRange range,
  required ReportData data,
}) async {
  final font = await _loadFont();
  final doc = pw.Document();

  String fmtDate(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  doc.addPage(
    pw.MultiPage(
      theme: pw.ThemeData.withFont(base: font, bold: font),
      textDirection: pw.TextDirection.rtl,
      build: (context) => [
        pw.Center(
          child: pw.Text(
            settings.businessName,
            style: const pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Center(
          child: pw.Text(
            'تقرير المبيعات من ${fmtDate(range.start)} إلى ${fmtDate(range.end)}',
            style: const pw.TextStyle(fontSize: 12),
          ),
        ),
        pw.SizedBox(height: 16),
        pw.Text(
          'ملخص اليوم',
          style: const pw.TextStyle(
            fontSize: 15,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 6),
        _kv('إجمالي المبيعات', formatMoney(data.totalSales)),
        _kv('عدد الطلبات', '${data.totalOrders}'),
        _kv('متوسط قيمة الطلب', formatMoney(data.avgOrderValue)),
        _kv('الصنف الأكثر مبيعًا', data.topProductName),
        pw.SizedBox(height: 12),
        _kv('إجمالي تكلفة البضاعة المباعة', formatMoney(data.totalCogs)),
        _kv('إجمالي المصروفات', formatMoney(data.totalExpenses)),
        _kv('صافي الربح', formatMoney(data.netProfit), bold: true),
        pw.SizedBox(height: 16),
        pw.Text(
          'المبيعات حسب طريقة الدفع',
          style: const pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        for (final entry in data.salesByPaymentMethod.entries)
          _kv(entry.key.name, formatMoney(entry.value)),
        pw.SizedBox(height: 16),
        pw.Text(
          'المبيعات حسب الفئة',
          style: const pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        for (final entry in data.salesByCategoryName.entries)
          _kv(entry.key, formatMoney(entry.value)),
        pw.SizedBox(height: 16),
        pw.Text(
          'أفضل 10 أصناف',
          style: const pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headers: ['الصنف', 'الكمية', 'الإجمالي'],
          data: [
            for (final p in data.topProducts)
              [p.name, '${p.quantity}', formatMoney(p.total)],
          ],
          headerStyle: const pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 10,
          ),
          cellStyle: const pw.TextStyle(fontSize: 10),
        ),
      ],
    ),
  );

  if (_demoMode) return;
  await Printing.layoutPdf(onLayout: (format) async => doc.save());
}

pw.Widget _kv(String label, String value, {bool bold = false}) {
  final style = pw.TextStyle(
    fontSize: bold ? 13 : 11,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
  );
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: style),
        pw.Text(value, style: style),
      ],
    ),
  );
}
