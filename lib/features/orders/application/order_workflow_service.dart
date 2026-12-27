import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/database/daos/orders_dao.dart';
import '../../../core/database/database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/tables.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/utils/money.dart';
import '../../printing/print_models.dart';
import '../../printing/thermal_receipt_renderer.dart';
import '../../shifts/shift_service.dart';
import '../../kitchen/application/kitchen_ticket_service.dart';
import '../../printing/printer_output.dart';

/// Physically prints one job. Replaced by a fake in tests.
typedef PrintExecutor = Future<void> Function(PrintJob job);

class SendResult {
  final KitchenBatch? batch;
  final List<String> jobIds;
  final int failed;
  const SendResult(this.batch, this.jobIds, this.failed);
  bool get nothingToSend => batch == null;
}

class PaymentInput {
  final PaymentMethod method;
  final int total;
  final int discount;
  final DiscountType discountType;
  final int deliveryFee;
  final int serviceCharge;
  final int taxBasisPoints;
  final int? cashReceived;
  final int? cardReceived;
  final String customerName;
  final String customerPhone;
  final String customerAddress;
  final String notes;

  const PaymentInput({
    required this.method,
    required this.total,
    this.discount = 0,
    this.discountType = DiscountType.fixed,
    this.deliveryFee = 0,
    this.serviceCharge = 0,
    this.taxBasisPoints = 0,
    this.cashReceived,
    this.cardReceived,
    this.customerName = '',
    this.customerPhone = '',
    this.customerAddress = '',
    this.notes = '',
  });
}

class PayResult {
  final bool alreadyClosed;
  final SendResult? sent;
  final bool receiptPrinted;
  const PayResult({
    this.alreadyClosed = false,
    this.sent,
    this.receiptPrinted = false,
  });
}

String paymentMethodLabel(PaymentMethod? m) => switch (m) {
  PaymentMethod.cash => 'نقدي',
  PaymentMethod.card => 'بطاقة',
  PaymentMethod.split => 'مقسم',
  null => '-',
};

/// Central order workflow: sending batches, routing them to printers,
/// the persistent print queue, payment, retry and reprint.
class OrderWorkflowService {
  OrderWorkflowService(
    this.db, {
    required this.settings,
    PrintExecutor? executor,
  }) {
    _executor = executor ?? _printForReal;
  }

  final AppDatabase db;
  final AppSettings Function() settings;
  late final PrintExecutor _executor;

  // ── Send ─────────────────────────────────────────────────────────────────

  /// Creates a batch of only the unsent quantities, routes it and stores one
  /// PrintJob per target printer — all in one transaction — then prints each
  /// job independently. Concurrent calls are serialized by the transaction,
  /// so a double click yields one batch and one set of jobs.
  Future<SendResult> sendNewItems({
    required String orderId,
    required String employeeId,
    required String waiterName,
    String source = 'pos',
  }) async {
    final prepared = await db.transaction(() async {
      final batch = await db.ordersDao.createKitchenBatch(
        orderId: orderId,
        employeeId: employeeId,
        source: source,
      );
      if (batch == null) return null;
      final order = (await db.ordersDao.getOrderById(orderId))!;
      final items = await _ticketItems(batch.items);
      final routes = await routeKitchenItems(
        items: items,
        mode: settings().effectivePrintMode,
        printersDao: db.printersDao,
      );
      final label = await orderLabel(order);
      final tableName = order.type == OrderType.dineIn ? label : '';
      final sentAt = DateTime.now().toUtc();
      final jobIds = <String>[];
      for (final (i, r) in routes.indexed) {
        final id = '${batch.id}-j${i + 1}';
        await db.printJobsDao.insertJob(
          PrintJobsCompanion.insert(
            id: id,
            orderId: Value(orderId),
            batchId: Value(batch.id),
            printerId: Value(r.printer?.id),
            printerSystemName: Value(r.printer?.systemName ?? ''),
            ticketType: r.ticketType,
            department: Value(r.ticketType),
            payload: Value(
              jsonEncode({
                'label': r.label,
                'orderNumber': order.orderNumber,
                'table': label,
                'orderType': order.type.name,
                'tableName': tableName,
                'waiter': waiterName,
                'sentAt': sentAt.toIso8601String(),
                'batchNumber': batch.batchNumber,
                'items': [for (final it in r.items) it.toJson()],
              }),
            ),
            createdAt: sentAt,
          ),
        );
        jobIds.add(id);
      }
      if (order.status == OrderStatus.open) {
        await db.ordersDao.updateOrder(
          OrdersCompanion(
            id: Value(orderId),
            status: const Value(OrderStatus.inKitchen),
          ),
        );
      }
      return (batch, jobIds);
    });
    if (prepared == null) return const SendResult(null, [], 0);
    final (batch, jobIds) = prepared;
    var failed = 0;
    for (final id in jobIds) {
      if (!await processJob(id)) failed++;
    }
    return SendResult(batch, jobIds, failed);
  }

  Future<List<KitchenTicketItem>> _ticketItems(
    List<({OrderItem item, int quantity})> pending,
  ) async {
    final result = <KitchenTicketItem>[];
    for (final p in pending) {
      final product = await db.productsDao.getById(p.item.productId);
      final category = product == null
          ? null
          : await db.categoriesDao.getById(product.categoryId);
      final mods = await db.ordersDao.modifiersForItem(p.item.id);
      result.add(
        KitchenTicketItem(
          orderItemId: p.item.id,
          name: p.item.name,
          quantity: p.quantity,
          modifiers: [
            for (final m in mods)
              PrintModifier(
                m.modifierName,
                kind: m.kind,
                extraPrice: m.extraPrice,
              ),
          ],
          notes: p.item.notes,
          categoryId: category?.id,
          department: category?.department ?? CategoryDepartment.general,
        ),
      );
    }
    return result;
  }

  Future<String> orderLabel(Order o) async {
    switch (o.type) {
      case OrderType.dineIn:
        final t = o.tableId == null
            ? null
            : await db.sectionsTablesDao.getTable(o.tableId!);
        return t?.name ?? 'صالة';
      case OrderType.takeaway:
        return 'تيك أواي${o.customerName.isNotEmpty ? ' - ${o.customerName}' : ''}';
      case OrderType.delivery:
        return 'دليفري${o.customerName.isNotEmpty ? ' - ${o.customerName}' : ''}';
    }
  }

  // ── Pay ──────────────────────────────────────────────────────────────────

  /// Dine-in: [sendNewItems] = false → only the customer receipt is printed.
  /// Takeaway/Delivery "Pay & Send": unsent items are batched and sent first.
  /// Closing the order (paid + table available) and enqueuing the receipt job
  /// happen in one transaction; paying an already-closed order is a no-op.
  Future<PayResult> payOrder({
    required String orderId,
    required String employeeId,
    required String cashierName,
    required PaymentInput payment,
    required bool sendNewItems,
    String? shiftId,
  }) async {
    final current = await db.ordersDao.getOrderById(orderId);
    if (current == null ||
        current.status == OrderStatus.paid ||
        current.status == OrderStatus.cancelled) {
      return const PayResult(alreadyClosed: true);
    }

    SendResult? sent;
    if (sendNewItems) {
      sent = await this.sendNewItems(
        orderId: orderId,
        employeeId: employeeId,
        waiterName: cashierName,
      );
    }

    final receiptJobId = await db.transaction(() async {
      final order = (await db.ordersDao.getOrderById(orderId))!;
      if (order.status == OrderStatus.paid ||
          order.status == OrderStatus.cancelled) {
        return null;
      }
      final now = DateTime.now().toUtc();
      final customerId = await db.customersDao.upsertFromOrder(
        name: payment.customerName,
        phone: payment.customerPhone,
        address: payment.customerAddress,
      );
      await db.ordersDao.updateOrder(
        OrdersCompanion(
          id: Value(orderId),
          customerId: Value(customerId ?? order.customerId),
          status: const Value(OrderStatus.paid),
          paidAt: Value(now),
          totalAmount: Value(payment.total),
          discount: Value(payment.discount),
          discountType: Value(payment.discountType),
          deliveryFee: Value(payment.deliveryFee),
          serviceCharge: Value(payment.serviceCharge),
          tax: Value(payment.taxBasisPoints),
          paymentMethod: Value(payment.method),
          customerName: Value(payment.customerName),
          customerPhone: Value(payment.customerPhone),
          customerAddress: Value(payment.customerAddress),
          notes: Value(payment.notes),
          cashReceived: Value(payment.cashReceived),
          cardReceived: Value(payment.cardReceived),
        ),
      );
      await db.ordersDao.logAudit(
        employeeId: employeeId,
        orderId: orderId,
        action: 'pay_order',
        details:
            '${formatMoney(payment.total)} • ${paymentMethodLabel(payment.method)}',
      );
      if (payment.discount > 0) {
        await db.ordersDao.logAudit(
          employeeId: employeeId,
          orderId: orderId,
          action: 'discount',
          details: formatMoney(payment.discount),
        );
      }
      if (order.tableId != null) {
        await db.sectionsTablesDao.setOccupied(order.tableId!, false);
      }
      if (shiftId != null) {
        await db.employeesDao.incrementShiftSales(shiftId, payment.total);
      }

      final printer = await resolveReceiptPrinter(
        settings().effectivePrintMode,
        db.printersDao,
      );
      final isDelivery = order.type == OrderType.delivery;
      final id = '$orderId-receipt';
      await db.printJobsDao.insertJob(
        PrintJobsCompanion.insert(
          id: id,
          orderId: Value(orderId),
          printerId: Value(printer?.id),
          printerSystemName: Value(printer?.systemName ?? ''),
          ticketType: isDelivery
              ? TicketType.deliveryReceipt
              : TicketType.receipt,
          department: const Value('customer'),
          payload: Value(
            jsonEncode({'orderId': orderId, 'cashier': cashierName}),
          ),
          createdAt: now,
        ),
      );
      return id;
    });
    if (receiptJobId == null) return PayResult(alreadyClosed: true, sent: sent);
    final ok = await processJob(receiptJobId);
    return PayResult(sent: sent, receiptPrinted: ok);
  }

  // ── Queue ────────────────────────────────────────────────────────────────

  /// Prints a pending job. Returns true if the job ends up printed.
  Future<bool> processJob(String jobId) async {
    if (!await db.printJobsDao.claim(jobId)) {
      return (await db.printJobsDao.getById(jobId))?.status ==
          PrintJobStatus.printed;
    }
    return _runClaimed(jobId);
  }

  Future<bool> _runClaimed(String jobId) async {
    final job = (await db.printJobsDao.getById(jobId))!;
    try {
      if (job.printerId == null) {
        throw Exception('لا توجد طابعة معرّفة لهذا النوع في إعدادات الطابعات');
      }
      await _executor(job);
      await db.printJobsDao.markPrinted(jobId);
      return true;
    } catch (e) {
      await db.printJobsDao.markFailed(
        jobId,
        e.toString().replaceFirst('Exception: ', ''),
      );
      return false;
    }
  }

  /// Retries one failed job only. Successful jobs, the batch and sent
  /// quantities are untouched.
  Future<bool> retryJob(String jobId, {String? employeeId}) async {
    final job = await db.printJobsDao.getById(jobId);
    if (job == null || job.status != PrintJobStatus.failed) return false;
    if (!await db.printJobsDao.claim(jobId)) return false;
    await db.printJobsDao.incrementRetry(jobId);
    await db.ordersDao.logAudit(
      employeeId: employeeId,
      orderId: job.orderId,
      action: 'print_retry',
      details: '${job.ticketType} • ${job.printerSystemName}',
    );
    return _runClaimed(jobId);
  }

  /// Reprints an existing ticket/receipt as a new job with the same content.
  /// Does not create a batch and does not change sentQuantity.
  Future<String> reprintJob(String jobId, {String? employeeId}) async {
    final newId = await db.printJobsDao.createReprint(jobId);
    final job = (await db.printJobsDao.getById(newId))!;
    await db.ordersDao.logAudit(
      employeeId: employeeId,
      orderId: job.orderId,
      action: 'reprint',
      details: '${job.ticketType} • ${job.printerSystemName}',
    );
    await processJob(newId);
    return newId;
  }

  /// Queues the end-of-shift count on the cashier printer.
  Future<bool> printShiftReport(
    String shiftId, {
    required DateTime until,
    int? countedCash,
  }) async {
    final printer = await resolveReceiptPrinter(
      settings().effectivePrintMode,
      db.printersDao,
    );
    final id = 'shift-$shiftId-${until.microsecondsSinceEpoch}';
    await db.printJobsDao.insertJob(
      PrintJobsCompanion.insert(
        id: id,
        printerId: Value(printer?.id),
        printerSystemName: Value(printer?.systemName ?? ''),
        ticketType: TicketType.shiftReport,
        department: const Value('customer'),
        payload: Value(
          jsonEncode({
            'shiftId': shiftId,
            'until': until.toUtc().toIso8601String(),
            'counted': countedCash,
          }),
        ),
        createdAt: DateTime.now().toUtc(),
      ),
    );
    return processJob(id);
  }

  // ── Physical printing ────────────────────────────────────────────────────

  Future<void> _printForReal(PrintJob job) async {
    final doc = await renderJob(job);
    await printPdfToPrinter(
      doc,
      systemName: job.printerSystemName,
      jobName: job.id,
    );
  }

  /// Picks the template for a stored job and renders it at the paper width
  /// configured on the job's printer. Reprints render the stored data again.
  Future<pw.Document> renderJob(PrintJob job, {ThermalFonts? fonts}) async {
    final printer = job.printerId == null
        ? null
        : await db.printersDao.getById(job.printerId!);
    final s = settings();
    final renderer = ThermalReceiptRenderer(
      restaurant: await restaurantInfo(s),
      fonts: fonts ?? await ThermalFonts.load(),
      profile: PrinterProfile.forWidthMm(printer?.paperWidth),
      language: s.language,
    );
    final payload = jsonDecode(job.payload) as Map<String, dynamic>;
    final isReprint = payload.containsKey('reprintOf');
    switch (job.ticketType) {
      case TicketType.shiftReport:
        final shift = (await db.employeesDao.getShift(
          payload['shiftId'] as String,
        ))!;
        final report = await buildShiftReport(
          db,
          shift,
          DateTime.parse(payload['until'] as String),
        );
        return renderer.renderShiftReport(
          report,
          countedCash: payload['counted'] as int?,
        );
      case TicketType.receipt:
      case TicketType.deliveryReceipt:
        final data = await receiptData(
          payload['orderId'] as String,
          payload['cashier'] as String? ?? '',
          isReprint,
        );
        return data.orderType == OrderType.delivery
            ? renderer.renderDeliveryReceipt(data)
            : renderer.renderCustomerReceipt(data);
      default:
        return renderer.renderTicket(
          TicketData.fromPayload(job.ticketType, payload),
        );
    }
  }

  /// Restaurant header data from settings. Multi-line addresses and several
  /// phone numbers (separated by newline , / or ،) print as separate lines.
  static Future<RestaurantInfo> restaurantInfo(AppSettings s) async {
    List<String> split(String v, Pattern sep) =>
        v.split(sep).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    Uint8List? logo;
    if (s.logoPath.isNotEmpty) {
      try {
        final f = File(s.logoPath);
        if (await f.exists()) logo = await f.readAsBytes();
      } catch (_) {}
    }
    return RestaurantInfo(
      name: s.businessName.trim(),
      logoBytes: logo,
      addressLines: split(s.address, '\n'),
      phones: [
        for (final p in [s.phone, s.secondaryPhone])
          ...split(p, RegExp(r'[\n,/،]')),
      ],
      whatsapp: s.whatsapp.trim(),
      website: s.website.trim(),
      facebook: s.facebook.trim(),
      instagram: s.instagram.trim(),
      taxNumber: s.taxNumber.trim(),
      commercialRegistration: s.commercialRegistration.trim(),
      footerMessage: s.footerMessage.trim(),
      currencySymbol: s.currencySymbol.trim(),
    );
  }

  /// Receipt data read from the stored order; amounts are exactly what was
  /// saved at payment time (no recalculation of totals).
  Future<ReceiptData> receiptData(
    String orderId,
    String cashier,
    bool isReprint,
  ) async {
    final full = await db.ordersDao.getFullOrder(orderId);
    final o = full.order;
    final lines = [
      for (final it in full.items)
        ReceiptLine(
          name: it.item.name,
          quantity: it.item.quantity,
          unitPrice: it.item.price,
          lineTotal:
              (it.item.price +
                  it.modifiers.fold<int>(0, (s, m) => s + m.extraPrice)) *
              it.item.quantity,
          modifiers: [
            for (final m in it.modifiers)
              PrintModifier(
                m.modifierName,
                kind: m.kind,
                extraPrice: m.extraPrice,
              ),
          ],
          notes: it.item.notes,
        ),
    ];
    final subtotal = lines.fold<int>(0, (s, l) => s + l.lineTotal);
    return ReceiptData(
      orderNumber: o.orderNumber,
      orderType: o.type,
      tableName: o.type == OrderType.dineIn ? await orderLabel(o) : '',
      dateTime: o.paidAt ?? o.createdAt,
      cashier: cashier,
      lines: lines,
      subtotal: subtotal,
      deliveryFee: o.deliveryFee,
      serviceCharge: o.serviceCharge,
      discount: o.discount,
      tax: (subtotal * o.tax / 10000).round(),
      taxRate: o.tax,
      total: o.totalAmount,
      paymentMethod: o.paymentMethod,
      cashReceived: o.cashReceived,
      cardReceived: o.cardReceived,
      isPaid: o.status == OrderStatus.paid,
      delivery: o.type == OrderType.delivery
          ? DeliveryInfo(
              name: o.customerName,
              phone: o.customerPhone,
              address: o.customerAddress,
              notes: o.notes,
            )
          : null,
      isReprint: isReprint,
    );
  }
}

final orderWorkflowProvider = Provider<OrderWorkflowService>((ref) {
  return OrderWorkflowService(
    ref.watch(appDatabaseProvider),
    settings: () => ref.read(settingsProvider),
  );
});
