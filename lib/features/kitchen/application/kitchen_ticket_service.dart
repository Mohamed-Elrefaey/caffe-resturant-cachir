import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class KitchenTicketItem {
  final String name;
  final int quantity;
  final List<String> modifiers;
  final String notes;

  KitchenTicketItem({
    required this.name,
    required this.quantity,
    this.modifiers = const [],
    this.notes = '',
  });
}

pw.Font? _arabicFont;

Future<pw.Font> _loadArabicFont() async {
  return _arabicFont ??= pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'),
  );
}

Future<void> printKitchenTicket({
  required int orderNumber,
  required String tableOrCustomerLabel,
  required String waiterName,
  required DateTime sentAt,
  required List<KitchenTicketItem> items,
}) async {
  final font = await _loadArabicFont();
  final local = sentAt.toLocal();
  final time =
      '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 4 * PdfPageFormat.mm),
      theme: pw.ThemeData.withFont(base: font, bold: font),
      build: (context) {
        return pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: pw.Text('طلب مطبخ', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              ),
              pw.Center(
                child: pw.Text('#$orderNumber', style: pw.TextStyle(fontSize: 30, fontWeight: pw.FontWeight.bold)),
              ),
              pw.SizedBox(height: 6),
              pw.Text(tableOrCustomerLabel, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
              pw.Text('الجرسون: $waiterName', style: const pw.TextStyle(fontSize: 11)),
              pw.Text('الوقت: $time', style: const pw.TextStyle(fontSize: 11)),
              pw.Divider(),
              for (final item in items) ...[
                pw.Text('${item.quantity} × ${item.name}',
                    style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
                for (final m in item.modifiers)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(right: 10),
                    child: pw.Text('- $m', style: const pw.TextStyle(fontSize: 11)),
                  ),
                if (item.notes.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(right: 10),
                    child: pw.Text('ملاحظة: ${item.notes}', style: const pw.TextStyle(fontSize: 11)),
                  ),
                pw.SizedBox(height: 6),
              ],
            ],
          ),
        );
      },
    ),
  );

  await Printing.layoutPdf(onLayout: (format) async => doc.save());
}
