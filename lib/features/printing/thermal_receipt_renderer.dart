import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/database/tables.dart';
import '../shifts/shift_service.dart';
import 'print_models.dart';

class ThermalFonts {
  final pw.Font regular;
  final pw.Font bold;
  const ThermalFonts(this.regular, this.bold);

  static ThermalFonts? _cached;

  /// Static Regular/Bold instances of Noto Sans Arabic (covers Arabic + Latin).
  static Future<ThermalFonts> load() async => _cached ??= ThermalFonts(
    pw.Font.ttf(
      await rootBundle.load(
        'assets/fonts/print/NotoSansArabic-Regular-static.ttf',
      ),
    ),
    pw.Font.ttf(
      await rootBundle.load(
        'assets/fonts/print/NotoSansArabic-Bold-static.ttf',
      ),
    ),
  );
}

class ReceiptLabels {
  const ReceiptLabels(this.ar);
  final bool ar;

  String _(String a, String e) => ar ? a : e;

  // Titles
  String get kitchenTicket => _('ريسيت المطبخ', 'KITCHEN TICKET');
  String get barTicket => _('ريسيت البار', 'BAR TICKET');
  String get categoryTicket => _('ريسيت القسم', 'STATION TICKET');
  String get customerReceipt => _('فاتورة العميل', 'CUSTOMER RECEIPT');
  String get deliveryReceipt => _('فاتورة دليفري', 'DELIVERY RECEIPT');
  String get shiftReport => _('تقرير جرد الوردية', 'SHIFT REPORT');
  String get reprint => _('إعادة طباعة', 'REPRINT');
  String get additionalTicket => _('ريسيت إضافي', 'ADDITIONAL TICKET');
  String section(String name) =>
      !ar || name.startsWith('قسم') ? name : 'قسم $name';

  // Order info
  String get orderNumber => _('رقم الطلب', 'ORDER');
  String get type => _('النوع', 'TYPE');
  String get table => _('الطاولة', 'TABLE');
  String get date => _('التاريخ', 'DATE');
  String get time => _('الوقت', 'TIME');
  String get cashier => _('الكاشير', 'CASHIER');
  String get batch => _('الدفعة', 'BATCH');
  String get dineIn => _('صالة', 'DINE-IN');
  String get takeaway => _('تيك أواي', 'TAKEAWAY');
  String get delivery => _('دليفري', 'DELIVERY');

  // Items
  String get item => _('الصنف', 'ITEM');
  String get qty => _('كمية', 'QTY');
  String get options => _('الاختيارات', 'OPTIONS');
  String get unitPrice => _('سعر الوحدة', 'PRICE');
  String get price => _('السعر', 'PRICE');
  String get total => _('الإجمالي', 'TOTAL');
  String get note => _('ملاحظة', 'NOTE');

  // Money
  String get subtotal => _('المجموع', 'SUBTOTAL');
  String get serviceCharge => _('خدمة الصالة', 'SERVICE');
  String get deliveryFee => _('رسوم التوصيل', 'DELIVERY FEE');
  String get discount => _('الخصم', 'DISCOUNT');
  String get tax => _('الضريبة', 'TAX');
  String get paymentMethod => _('طريقة الدفع', 'PAYMENT');
  String get amountReceived => _('المبلغ المستلم', 'RECEIVED');
  String get amount => _('المبلغ', 'AMOUNT');
  String get cash => _('نقدي', 'CASH');
  String get card => _('بطاقة', 'CARD');
  String get change => _('الباقي', 'CHANGE');
  String get unpaid => _('غير مدفوع', 'UNPAID');
  String get collection => _('طريقة التحصيل', 'COLLECT');
  String get onDelivery => _('عند الاستلام', 'ON DELIVERY');

  // Delivery customer
  String get customerInfo => _('بيانات العميل', 'CUSTOMER');
  String get name => _('الاسم', 'NAME');
  String get phone => _('التليفون', 'PHONE');
  String get address => _('العنوان', 'ADDRESS');
  String get deliveryNotes => _('ملاحظات التوصيل', 'NOTES');

  // Footer
  String get thanks => _('شكرًا لكم', 'THANK YOU');
  String get thankVisit => _('شكرًا لزيارتكم', 'THANK YOU FOR VISITING');
  String get seeYouAgain =>
      _('نتمنى رؤيتكم مرة أخرى', 'WE HOPE TO SEE YOU AGAIN');

  // Shift report
  String get shiftInfo => _('معلومات الوردية', 'SHIFT');
  String get shiftName => _('اسم الوردية', 'SHIFT');
  String get start => _('البداية', 'START');
  String get end => _('النهاية', 'END');
  String get sales => _('المبيعات', 'SALES');
  String get paidCount => _('عدد الطلبات المدفوعة', 'PAID ORDERS');
  String get totalSales => _('إجمالي المبيعات', 'TOTAL SALES');
  String get discounts => _('الخصومات', 'DISCOUNTS');
  String get deliveryFees => _('التوصيل', 'DELIVERY');
  String get expenses => _('المصروفات', 'EXPENSES');
  String get carriedOver => _('المرحّل للوردية القادمة', 'CARRIED OVER');
  String get carriedTotal => _('إجمالي المرحّل', 'CARRIED TOTAL');
  String get paidOrders => _('الطلبات المدفوعة', 'PAID ORDERS');
  String get order => _('الطلب', 'ORDER');
  String get payment => _('الدفع', 'PAYMENT');
  String get cancelledOrders => _('الطلبات الملغاة', 'CANCELLED');
  String get itemsSold => _('الأصناف المباعة', 'ITEMS SOLD');
  String get cashDrawer => _('جرد الدرج', 'CASH DRAWER');
  String get openingCash => _('الرصيد الافتتاحي', 'OPENING');
  String get expected => _('المتوقع', 'EXPECTED');
  String get counted => _('الفعلي', 'COUNTED');
  String get shortage => _('العجز', 'SHORTAGE');
  String get surplus => _('الزيادة', 'SURPLUS');
  String get balanced => _('العجز / الزيادة', 'DIFFERENCE');
  String get none => _('لا يوجد', 'NONE');

  // Header
  String get taxNo => _('الرقم الضريبي', 'TAX NO');
  String get cr => _('السجل التجاري', 'C.R.');

  String orderNo(int n) => '#$n';

  String orderType(OrderType t) => switch (t) {
    OrderType.dineIn => dineIn,
    OrderType.takeaway => takeaway,
    OrderType.delivery => delivery,
  };

  String method(PaymentMethod? m) => switch (m) {
    PaymentMethod.cash => cash,
    PaymentMethod.card => card,
    PaymentMethod.split => _('نقدي + بطاقة', 'CASH + CARD'),
    null => '-',
  };
}

final _arabic = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');

String formatAmount(int piastres) => (piastres / 100).toStringAsFixed(2);

/// Amount with thousands separators (1,234.50) for the shift report.
String formatGrouped(int piastres) {
  final s = formatAmount(piastres.abs());
  final dot = s.indexOf('.');
  final whole = s.substring(0, dot);
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  return '${piastres < 0 ? '-' : ''}$buf${s.substring(dot)}';
}

/// Thermal receipt design system. Every receipt shares one structure:
/// header (shop identity) → reprint mark → title → order info grid →
/// content → totals → footer. Takes ready-made data models plus a printer
/// profile and produces a roll-width PDF page sized to its content.
class ThermalReceiptRenderer {
  ThermalReceiptRenderer({
    required this.restaurant,
    required this.fonts,
    required this.profile,
    required String language,
  }) : labels = ReceiptLabels(language != 'en');

  final RestaurantInfo restaurant;
  final ThermalFonts fonts;
  final PrinterProfile profile;
  final ReceiptLabels labels;

  bool get _rtl => labels.ar;
  bool get _wide => profile.paper.showUnitPrice;
  double _s(double pt) => pt * profile.paper.scale;
  double get _mm => PdfPageFormat.mm * profile.paper.scale;

  /// Column width expressed in printer characters.
  double _cols(int chars) => chars * profile.charWidthMm * PdfPageFormat.mm;

  // ── Templates ────────────────────────────────────────────────────────────

  Future<pw.Document> renderCustomerReceipt(ReceiptData d) => _page([
    ...renderRestaurantHeader(customer: true),
    if (d.isReprint) renderReprintMark(),
    renderTitle(labels.customerReceipt),
    renderInfoGrid([
      (labels.orderNumber, labels.orderNo(d.orderNumber)),
      (labels.type, labels.orderType(d.orderType)),
      if (d.orderType == OrderType.dineIn && d.tableName.isNotEmpty)
        (labels.table, _tableText(d.tableName)),
      (labels.date, _date(d.dateTime)),
      (labels.time, _time(d.dateTime)),
      if (d.cashier.isNotEmpty) (labels.cashier, d.cashier),
    ]),
    renderSeparator(),
    ...renderReceiptItems(d.lines),
    renderSeparator(),
    ...renderTotals(d),
    renderSeparator(),
    ...renderPayment(d),
    ...renderFooter(customer: true),
  ]);

  Future<pw.Document> renderDeliveryReceipt(ReceiptData d) => _page([
    ...renderRestaurantHeader(customer: true),
    if (d.isReprint) renderReprintMark(),
    renderTitle(labels.deliveryReceipt),
    renderInfoGrid([
      (labels.orderNumber, labels.orderNo(d.orderNumber)),
      (labels.type, labels.delivery),
      (labels.date, _date(d.dateTime)),
      (labels.time, _time(d.dateTime)),
      if (d.cashier.isNotEmpty) (labels.cashier, d.cashier),
    ]),
    ...renderDeliveryInfo(d.delivery ?? const DeliveryInfo()),
    ...renderReceiptItems(d.lines),
    renderSeparator(),
    ...renderTotals(d),
    renderSeparator(),
    if (d.isPaid)
      ...renderPayment(d)
    else ...[
      _banner(labels.unpaid, size: 14),
      _kv(labels.collection, labels.onDelivery, bold: true),
    ],
    ...renderFooter(customer: true),
  ]);

  /// End-of-shift count (جرد) on the cashier printer.
  Future<pw.Document> renderShiftReport(ShiftReportData r, {int? countedCash}) {
    final t = r.totals;
    final diff = countedCash == null ? null : countedCash - t.expectedCash;
    return _page([
      ...renderRestaurantHeader(customer: false),
      renderTitle(labels.shiftReport),
      renderSectionTitle(labels.shiftInfo, first: true),
      if (r.shift.scheduleName.isNotEmpty)
        _kv(labels.shiftName, r.shift.scheduleName),
      _kv(
        labels.start,
        '${_date(r.shift.startedAt)}  ${_time(r.shift.startedAt)}',
      ),
      _kv(labels.end, '${_date(r.until)}  ${_time(r.until)}'),
      _kv(
        labels.cashier,
        r.shift.cashierName.isNotEmpty ? r.shift.cashierName : r.employeeName,
      ),

      renderSectionTitle(labels.sales),
      _kv(labels.paidCount, '${t.paidOrders}'),
      _kv(labels.cash, formatGrouped(t.cashSales)),
      _kv(labels.card, formatGrouped(t.cardSales)),
      _kv(labels.totalSales, formatGrouped(t.totalSales), bold: true, size: 12),
      _kv(labels.discounts, formatGrouped(t.discounts)),
      _kv(labels.deliveryFees, formatGrouped(t.deliveryFees)),
      if (t.serviceCharges > 0)
        _kv(labels.serviceCharge, formatGrouped(t.serviceCharges)),
      _kv(labels.expenses, formatGrouped(t.expenses)),

      renderSectionTitle(labels.carriedOver),
      if (r.carriedOver.isEmpty) _text(labels.none, _s(9)),
      for (final o in r.carriedOver)
        _kv(
          '${labels.orderNo(o.orderNumber)} — ${o.label}',
          formatGrouped(o.amount),
          size: 9.5,
        ),
      if (r.carriedOver.isNotEmpty)
        _kv(labels.carriedTotal, formatGrouped(r.carriedOverValue), bold: true),

      renderSectionTitle(labels.paidOrders),
      if (r.paid.isEmpty)
        _text(labels.none, _s(9))
      else ...[
        _row3(labels.order, labels.payment, labels.amount, bold: true),
        for (final o in r.paid)
          _row3(
            labels.orderNo(o.orderNumber),
            labels.method(o.method),
            formatGrouped(o.amount),
          ),
      ],

      renderSectionTitle(labels.cancelledOrders),
      if (r.cancelled.isEmpty) _text(labels.none, _s(9)),
      for (final o in r.cancelled)
        _kv(
          '${labels.orderNo(o.orderNumber)} — ${o.label}',
          formatGrouped(o.amount),
          size: 9.5,
        ),

      renderSectionTitle(labels.itemsSold),
      if (r.itemsSold.isEmpty) _text(labels.none, _s(9)),
      for (final e in r.itemsSold.entries) _kv(e.key, '${e.value}', size: 9.5),

      renderSectionTitle(labels.cashDrawer),
      _kv(labels.openingCash, formatGrouped(t.openingCash)),
      _kv('+ ${labels.cash}', formatGrouped(t.cashSales)),
      _kv('− ${labels.expenses}', formatGrouped(t.expenses)),
      renderSeparator(solid: true),
      _kv(labels.expected, formatGrouped(t.expectedCash), bold: true),
      if (countedCash != null && diff != null) ...[
        _kv(labels.counted, formatGrouped(countedCash), bold: true),
        renderSeparator(solid: true),
        _kv(
          diff == 0
              ? labels.balanced
              : (diff < 0 ? labels.shortage : labels.surplus),
          formatGrouped(diff.abs()),
          bold: true,
          size: 13,
        ),
      ],
      ...renderFooter(customer: false),
    ]);
  }

  Future<pw.Document> renderKitchenTicket(TicketData d) =>
      _station(d, labels.kitchenTicket);

  Future<pw.Document> renderBarTicket(TicketData d) =>
      _station(d, labels.barTicket);

  Future<pw.Document> renderCategoryTicket(TicketData d) =>
      d.stationName.isEmpty
      ? _station(d, labels.kitchenTicket)
      : _station(
          d,
          labels.categoryTicket,
          section: labels.section(d.stationName),
        );

  Future<pw.Document> renderTicket(TicketData d) => switch (d.kind) {
    TicketKind.kitchen => renderKitchenTicket(d),
    TicketKind.bar => renderBarTicket(d),
    TicketKind.category => renderCategoryTicket(d),
  };

  /// Preparation ticket — never shows prices, totals or payment.
  Future<pw.Document> _station(
    TicketData d,
    String title, {
    String? section,
  }) => _page([
    ...renderRestaurantHeader(customer: false),
    if (d.isReprint) renderReprintMark(),
    renderTitle(title),
    if (section != null) _center(section, _fit(section, _s(18)), bold: true),
    if (d.isAdditional)
      _banner(
        '${labels.additionalTicket} — ${labels.batch} ${d.batchNumber}',
        size: 12,
      ),
    renderInfoGrid([
      (labels.orderNumber, labels.orderNo(d.orderNumber)),
      if (d.orderType != null) (labels.type, labels.orderType(d.orderType!)),
      if (d.orderType == OrderType.dineIn && d.tableName.isNotEmpty)
        (labels.table, _tableText(d.tableName)),
      (labels.date, _date(d.dateTime)),
      (labels.time, _time(d.dateTime)),
      if (d.cashier.isNotEmpty) (labels.cashier, d.cashier),
      (labels.batch, '${d.batchNumber}'),
    ]),
    renderSeparator(),
    ...renderItems(d.lines),
    ...renderFooter(customer: false),
  ]);

  // ── Building blocks ──────────────────────────────────────────────────────

  /// Logo, name, address, contacts, tax and C.R. Only fields that exist are
  /// printed; a missing value takes no space. Preparation tickets get a
  /// smaller header so the order itself stays the focus.
  List<pw.Widget> renderRestaurantHeader({required bool customer}) {
    final r = restaurant;
    final small = _s(customer ? 8.5 : 7.5);
    final showLogo =
        r.logoBytes != null &&
        profile.supportsLogo &&
        (customer || profile.logoOnStationTickets);
    final contacts = [
      ...r.phones,
      if (r.whatsapp.isNotEmpty && !r.phones.contains(r.whatsapp))
        'WhatsApp ${r.whatsapp}',
    ];
    final social = [
      if (r.website.isNotEmpty) r.website,
      if (r.facebook.isNotEmpty) r.facebook,
      if (r.instagram.isNotEmpty) r.instagram,
    ];
    return [
      if (showLogo) ?_logo(r.logoBytes!, compact: !customer),
      if (r.name.isNotEmpty)
        _center(r.name, _s(customer ? 16 : 13), bold: true),
      for (final line in r.addressLines) _center(line, small),
      if (contacts.isNotEmpty) _center(contacts.join('  •  '), small),
      if (social.isNotEmpty) _center(social.join('  •  '), small),
      if (r.taxNumber.isNotEmpty)
        _center('${labels.taxNo}: ${r.taxNumber}', small),
      if (r.commercialRegistration.isNotEmpty)
        _center('${labels.cr}: ${r.commercialRegistration}', small),
      renderSeparator(),
    ];
  }

  /// Bold, larger-than-normal mark so staff instantly see it's not a new order.
  pw.Widget renderReprintMark() =>
      _banner(labels.reprint, size: 14, inverted: false);

  pw.Widget renderTitle(String title) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(vertical: 1 * _mm),
    child: _center(title, _fit(title, _s(15)), bold: true),
  );

  pw.Widget renderSectionTitle(String title, {bool first = false}) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      if (!first) renderSeparator(solid: true),
      pw.Padding(
        padding: pw.EdgeInsets.only(bottom: 0.6 * _mm),
        child: _text(title, _s(11), bold: true),
      ),
    ],
  );

  /// Order details as a two-column grid of "label: value" cells.
  pw.Widget renderInfoGrid(List<(String, String)> cells) {
    pw.Widget cell((String, String)? c) => pw.Expanded(
      child: c == null
          ? pw.SizedBox()
          : pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _text('${c.$1}:', _s(8.5), bold: true),
                pw.SizedBox(width: 1 * _mm),
                pw.Expanded(child: _text(c.$2, _s(9.5), bold: true)),
              ],
            ),
    );
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cells.length; i += 2)
          pw.Padding(
            padding: pw.EdgeInsets.symmetric(vertical: 0.4 * _mm),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                cell(cells[i]),
                pw.SizedBox(width: 2 * _mm),
                cell(i + 1 < cells.length ? cells[i + 1] : null),
              ],
            ),
          ),
      ],
    );
  }

  /// Note under an item: the label and the note text are separate lines so
  /// mixed Arabic/English notes never reorder when they wrap.
  List<pw.Widget> _noteLines(String note, double size) => [
    _text('${labels.note}:', _s(size - 1), bold: true),
    _text(note, _s(size), bold: true),
  ];

  /// Bordered table. [widths] are in printer characters; null = takes the
  /// remaining width. Columns are listed start-to-end and mirrored for RTL.
  pw.Widget _grid(List<int?> widths, List<List<pw.Widget>> rows) {
    final order = [for (var i = 0; i < widths.length; i++) i];
    final cols = _rtl ? order.reversed.toList() : order;
    pw.Widget cell(pw.Widget w) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(
        horizontal: 0.8 * _mm,
        vertical: 0.6 * _mm,
      ),
      child: w,
    );
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(vertical: 1 * _mm),
      child: pw.Table(
        border: pw.TableBorder.all(width: 0.8),
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
        columnWidths: {
          for (final (pos, i) in cols.indexed)
            pos: widths[i] == null
                ? const pw.FlexColumnWidth()
                : pw.FixedColumnWidth(_cols(widths[i]!)),
        },
        children: [
          for (final (r, row) in rows.indexed)
            pw.TableRow(
              decoration: r == 0
                  ? const pw.BoxDecoration(color: PdfColors.grey300)
                  : null,
              children: [for (final i in cols) cell(row[i])],
            ),
        ],
      ),
    );
  }

  /// Preparation items as a table: ITEM | QTY | OPTIONS on 80mm. On 58mm the
  /// options drop under the item name. Never shows prices.
  List<pw.Widget> renderItems(List<TicketLine> lines) {
    List<pw.Widget> mods(TicketLine l) => [
      for (final m in l.modifiers)
        _text(m.isExtra ? '+ ${m.name}' : m.name, _s(10.5), bold: true),
      if (l.notes.isNotEmpty) ..._noteLines(l.notes, 10),
    ];
    pw.Widget col(List<pw.Widget> c) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: c,
    );
    return [
      _grid(_wide ? [null, 7, 18] : [null, 6], [
        [
          _text(labels.item, _s(9), bold: true),
          _num(labels.qty, 9, bold: true, center: true),
          if (_wide) _text(labels.options, _s(9), bold: true),
        ],
        for (final l in lines)
          [
            col([_text(l.name, _s(13), bold: true), if (!_wide) ...mods(l)]),
            _num('${l.quantity}', 14, bold: true, center: true),
            if (_wide)
              col(
                l.modifiers.isEmpty && l.notes.isEmpty
                    ? [_text('-', _s(10))]
                    : mods(l),
              ),
          ],
      ]),
    ];
  }

  /// Customer items as a table: ITEM | QTY | PRICE | TOTAL on every roll
  /// width. Long names wrap inside ITEM; extras print under the item.
  List<pw.Widget> renderReceiptItems(List<ReceiptLine> lines) {
    final size = _wide ? 9.5 : 8.5;
    return [
      _grid(_wide ? [null, 6, 10, 10] : [null, 5, 8, 8], [
        [
          _text(labels.item, _s(8.5), bold: true),
          _num(labels.qty, 8.5, bold: true, center: true),
          _num(labels.price, 8.5, bold: true, center: true),
          _num(labels.total, 8.5, bold: true, center: true),
        ],
        for (final l in lines)
          [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _text(l.name, _s(size), bold: true),
                for (final m in l.modifiers)
                  _text(
                    m.isExtra
                        ? '+ ${m.name}${m.extraPrice > 0 ? ' — ${formatAmount(m.extraPrice)}' : ''}'
                        : m.name,
                    _s(size - 1),
                  ),
                if (l.notes.isNotEmpty) ..._noteLines(l.notes, size - 1),
              ],
            ),
            _num('${l.quantity}', size, center: true),
            _num(formatAmount(l.unitPrice), size, center: true),
            _num(formatAmount(l.lineTotal), size, bold: true, center: true),
          ],
      ]),
    ];
  }

  List<pw.Widget> renderTotals(ReceiptData d) => [
    _kv(labels.subtotal, formatAmount(d.subtotal)),
    if (d.serviceCharge > 0)
      _kv(labels.serviceCharge, formatAmount(d.serviceCharge)),
    if (d.deliveryFee > 0) _kv(labels.deliveryFee, formatAmount(d.deliveryFee)),
    if (d.discount > 0)
      _kv(
        d.subtotal > 0
            ? '${labels.discount} (${_pct(d.discount * 10000 ~/ d.subtotal)})'
            : labels.discount,
        '-${formatAmount(d.discount)}',
      ),
    if (d.tax > 0)
      _kv(
        d.taxRate > 0 ? '${labels.tax} (${_pct(d.taxRate)})' : labels.tax,
        formatAmount(d.tax),
      ),
    renderSeparator(solid: true),
    _kv(
      labels.total,
      '${formatAmount(d.total)}${restaurant.currencySymbol.isEmpty ? '' : ' ${restaurant.currencySymbol}'}',
      bold: true,
      size: 15,
    ),
  ];

  List<pw.Widget> renderPayment(ReceiptData d) => [
    _kv(labels.paymentMethod, labels.method(d.paymentMethod), bold: true),
    ...switch (d.paymentMethod) {
      PaymentMethod.card => [
        _kv(labels.amount, formatAmount(d.cardReceived ?? d.total)),
      ],
      PaymentMethod.split => [
        _kv(labels.cash, formatAmount(d.cashReceived ?? 0)),
        _kv(labels.card, formatAmount(d.cardReceived ?? 0)),
      ],
      _ => [
        if (d.cashReceived != null)
          _kv(labels.amountReceived, formatAmount(d.cashReceived!)),
      ],
    },
    if (d.change != null)
      _kv(labels.change, formatAmount(d.change!), bold: true),
  ];

  /// Customer box of the delivery receipt; empty fields print nothing.
  List<pw.Widget> renderDeliveryInfo(DeliveryInfo i) {
    final fields = [
      (labels.name, i.name),
      (labels.phone, i.phone),
      (labels.address, i.address),
      (labels.deliveryNotes, i.notes),
    ].where((f) => f.$2.trim().isNotEmpty).toList();
    if (fields.isEmpty) return [renderSeparator()];
    return [
      pw.Container(
        margin: pw.EdgeInsets.symmetric(vertical: 1.2 * _mm),
        padding: pw.EdgeInsets.all(1.5 * _mm),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(width: 1, style: pw.BorderStyle.dashed),
          borderRadius: pw.BorderRadius.circular(1.5 * _mm),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _text(labels.customerInfo, _s(11), bold: true),
            pw.SizedBox(height: 0.8 * _mm),
            for (final (k, v) in fields)
              pw.Padding(
                padding: pw.EdgeInsets.symmetric(vertical: 0.4 * _mm),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(
                      width: _cols(_wide ? 17 : 12),
                      child: _text('$k:', _s(9), bold: true),
                    ),
                    pw.Expanded(child: _text(v.trim(), _s(10.5), bold: true)),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  /// Customer receipts thank the guest with the message from settings;
  /// tickets and reports end with a short thank-you.
  List<pw.Widget> renderFooter({required bool customer}) {
    final msg = restaurant.footerMessage.trim();
    return [
      pw.SizedBox(height: 1.5 * _mm),
      if (customer) ...[
        _center(labels.thankVisit, _s(13), bold: true),
        _center(
          msg.isNotEmpty && msg != labels.thankVisit ? msg : labels.seeYouAgain,
          _s(9.5),
        ),
      ] else
        _center('—— ${labels.thanks} ——', _s(10), bold: true),
      pw.SizedBox(height: 3 * _mm),
    ];
  }

  pw.Widget renderSeparator({bool solid = false}) => pw.Divider(
    height: 2.2 * _mm,
    thickness: solid ? 1.2 : 0.8,
    color: PdfColors.black,
    borderStyle: solid ? pw.BorderStyle.solid : pw.BorderStyle.dashed,
  );

  /// Three-column row (order | method | amount) for the shift report.
  pw.Widget _row3(String a, String b, String c, {bool bold = false}) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: 0.3 * _mm),
        child: pw.Row(
          children: [
            pw.Expanded(child: _text(a, _s(9.5), bold: bold)),
            pw.SizedBox(
              width: _cols(12),
              child: _text(b, _s(9.5), bold: bold, align: pw.TextAlign.center),
            ),
            pw.SizedBox(
              width: _cols(12),
              child: _num(c, 9.5, bold: bold),
            ),
          ],
        ),
      );

  // ── Primitives ───────────────────────────────────────────────────────────

  Future<pw.Document> _page(List<pw.Widget> children) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          profile.paperWidthMm * PdfPageFormat.mm,
          double.infinity,
          marginAll: profile.paper.marginMm * PdfPageFormat.mm,
        ),
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        build: (_) => pw.Directionality(
          textDirection: _rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
    return doc;
  }

  /// Scales the logo to fit the profile's box, keeping its aspect ratio, so a
  /// wide or tall logo never overflows or leaves a large empty area.
  pw.Widget? _logo(Uint8List bytes, {required bool compact}) {
    final pw.MemoryImage image;
    try {
      image = pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
    final w = (image.width ?? 1).toDouble();
    final h = (image.height ?? 1).toDouble();
    final maxW =
        profile.logoMaxWidthMm * PdfPageFormat.mm * (compact ? 0.7 : 1);
    final maxH =
        profile.logoMaxHeightMm * PdfPageFormat.mm * (compact ? 0.6 : 1);
    final scale = [maxW / w, maxH / h].reduce((a, b) => a < b ? a : b);
    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: 1 * _mm),
      child: pw.Center(
        child: pw.Image(image, width: w * scale, height: h * scale),
      ),
    );
  }

  pw.TextDirection _dirOf(String s) =>
      _arabic.hasMatch(s) ? pw.TextDirection.rtl : pw.TextDirection.ltr;

  pw.TextAlign get _startAlign => _rtl ? pw.TextAlign.right : pw.TextAlign.left;
  pw.TextAlign get _endAlign => _rtl ? pw.TextAlign.left : pw.TextAlign.right;

  pw.Widget _text(
    String s,
    double size, {
    bool bold = false,
    pw.TextAlign? align,
    pw.TextDirection? dir,
    PdfColor? color,
  }) => pw.Text(
    s,
    textDirection: dir ?? _dirOf(s),
    textAlign: align ?? _startAlign,
    softWrap: true,
    style: pw.TextStyle(
      fontSize: size,
      font: bold ? fonts.bold : fonts.regular,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color ?? PdfColors.black,
      lineSpacing: 0.5,
    ),
  );

  pw.Widget _num(
    String s,
    double size, {
    bool bold = false,
    bool center = false,
  }) => _text(
    s,
    _s(size),
    bold: bold,
    align: center ? pw.TextAlign.center : _endAlign,
  );

  pw.Widget _center(String s, double size, {bool bold = false}) =>
      _text(s, size, bold: bold, align: pw.TextAlign.center);

  pw.Widget _kv(String k, String v, {bool bold = false, double size = 10}) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: 0.3 * _mm),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _text(k, _s(size), bold: bold),
            pw.SizedBox(width: 2 * _mm),
            pw.Expanded(
              child: _text(v, _s(size), bold: bold, align: _endAlign),
            ),
          ],
        ),
      );

  /// High-contrast block: white on solid black, or a black outline box.
  pw.Widget _banner(String s, {double size = 12, bool inverted = true}) =>
      pw.Container(
        margin: pw.EdgeInsets.symmetric(vertical: 0.8 * _mm),
        padding: pw.EdgeInsets.symmetric(
          vertical: 0.8 * _mm,
          horizontal: 1 * _mm,
        ),
        decoration: inverted
            ? const pw.BoxDecoration(color: PdfColors.black)
            : pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
        child: _text(
          s,
          _s(size),
          bold: true,
          align: pw.TextAlign.center,
          color: inverted ? PdfColors.white : PdfColors.black,
        ),
      );

  String _tableText(String table) {
    final lower = table.toLowerCase();
    return lower.contains('table') ||
            table.contains('طاولة') ||
            table.contains('ترابيزة')
        ? table
        : '${labels.table}: $table';
  }

  /// Largest size <= [maxPt] at which [s] stays on one line (bold glyphs are
  /// ~0.66em wide on average).
  double _fit(String s, double maxPt) {
    final widthPt = profile.printableWidthMm * PdfPageFormat.mm;
    final fit = widthPt / (s.length * 0.66);
    return fit < maxPt ? fit : maxPt;
  }

  /// Basis points as a percentage: 1400 → 14%, 1250 → 12.5%.
  String _pct(int bp) {
    final s = (bp / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$s%';
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  String _date(DateTime d) {
    final l = d.toLocal();
    return '${_two(l.day)}/${_two(l.month)}/${l.year}';
  }

  String _time(DateTime d) {
    final l = d.toLocal();
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final pm = l.hour >= 12;
    return '${_two(h)}:${_two(l.minute)} ${labels.ar ? (pm ? 'م' : 'ص') : (pm ? 'PM' : 'AM')}';
  }
}
