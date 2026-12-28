import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show Printing;

const bool _demoMode = bool.fromEnvironment('DEMO_MODE');

/// Sends a PDF to an OS printer. An empty [systemName] means "the Windows
/// default printer". Throws when the printer is missing or rejects the job,
/// so the print queue can record the failure instead of printing elsewhere.
Future<void> printPdfToPrinter(
  pw.Document doc, {
  required String systemName,
  required String jobName,
}) async {
  if (_demoMode) return;
  final printers = await Printing.listPrinters();
  final printer = systemName.isEmpty
      ? printers.where((p) => p.isDefault).firstOrNull
      : printers.where((p) => p.name == systemName).firstOrNull;
  if (printer == null) {
    throw Exception(
      systemName.isEmpty
          ? 'لا توجد طابعة افتراضية في ويندوز'
          : 'الطابعة "$systemName" غير متصلة',
    );
  }
  final ok = await Printing.directPrintPdf(
    printer: printer,
    name: jobName,
    onLayout: (_) async => doc.save(),
    usePrinterSettings: true,
  );
  if (!ok) throw Exception('رفضت الطابعة "${printer.name}" المهمة');
}
