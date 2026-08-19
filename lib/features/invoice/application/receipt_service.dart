import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/utils/money.dart';

class ReceiptItem {
  final String name;
  final int quantity;
  final int unitPrice;
  final List<String> modifiers;
  final int lineTotal;

  ReceiptItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.modifiers = const [],
  });
}

pw.Font? _receiptFont;

Future<pw.Font> _loadFont() async {
  return _receiptFont ??= pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'),
  );
}

Future<void> printCustomerReceipt({
  required AppSettings settings,
  required int receiptNumber,
  required DateTime dateTime,
  required String cashierName,
  required String tableOrCustomerLabel,
  required List<ReceiptItem> items,
  required int subtotal,
  required int taxAmount,
  required int discountAmount,
  required int total,
  required String paymentMethodLabel,
  int? cashReceived,
  int? cardReceived,
}) async {
  final font = await _loadFont();
  final local = dateTime.toLocal();
  final dateStr =
      '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}';
  final timeStr = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  final change = (cashReceived != null && cashReceived > total) ? cashReceived - total : null;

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
                child: pw.Text(settings.businessName,
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              ),
              if (settings.address.isNotEmpty)
                pw.Center(child: pw.Text(settings.address, style: const pw.TextStyle(fontSize: 10))),
              if (settings.phone.isNotEmpty)
                pw.Center(child: pw.Text(settings.phone, style: const pw.TextStyle(fontSize: 10))),
              if (settings.taxNumber.isNotEmpty)
                pw.Center(
                    child: pw.Text('الرقم الضريبي: ${settings.taxNumber}',
                        style: const pw.TextStyle(fontSize: 10))),
              pw.SizedBox(height: 6),
              pw.Divider(),
              pw.Text('فاتورة رقم #$receiptNumber', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
              pw.Text('$dateStr - $timeStr', style: const pw.TextStyle(fontSize: 10)),
              pw.Text('الكاشير: $cashierName', style: const pw.TextStyle(fontSize: 10)),
              pw.Text(tableOrCustomerLabel, style: const pw.TextStyle(fontSize: 10)),
              pw.Divider(),
              for (final item in items) ...[
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Text('${item.quantity} × ${item.name}',
                          style: const pw.TextStyle(fontSize: 11)),
                    ),
                    pw.Text(formatMoney(item.lineTotal), style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
                for (final m in item.modifiers)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(right: 10),
                    child: pw.Text(m, style: const pw.TextStyle(fontSize: 9)),
                  ),
              ],
              pw.Divider(),
              _totalsRow('الإجمالي الفرعي', formatMoney(subtotal)),
              if (taxAmount > 0) _totalsRow('الضريبة', formatMoney(taxAmount)),
              if (discountAmount > 0) _totalsRow('الخصم', '- ${formatMoney(discountAmount)}'),
              pw.Divider(),
              _totalsRow('الإجمالي', formatMoney(total), bold: true, fontSize: 14),
              pw.SizedBox(height: 6),
              _totalsRow('طريقة الدفع', paymentMethodLabel),
              if (cashReceived != null) _totalsRow('المبلغ المستلم', formatMoney(cashReceived)),
              if (cardReceived != null && cardReceived > 0) _totalsRow('بالبطاقة', formatMoney(cardReceived)),
              if (change != null) _totalsRow('الباقي', formatMoney(change)),
              pw.SizedBox(height: 10),
              pw.Center(
                child: pw.BarcodeWidget(
                  data: 'RECEIPT-$receiptNumber',
                  barcode: pw.Barcode.qrCode(),
                  width: 70,
                  height: 70,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Center(child: pw.Text(settings.footerMessage, style: const pw.TextStyle(fontSize: 11))),
            ],
          ),
        );
      },
    ),
  );

  await Printing.layoutPdf(onLayout: (format) async => doc.save());
}

pw.Widget _totalsRow(String label, String value, {bool bold = false, double fontSize = 11}) {
  final style = pw.TextStyle(fontSize: fontSize, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [pw.Text(label, style: style), pw.Text(value, style: style)],
    ),
  );
}
