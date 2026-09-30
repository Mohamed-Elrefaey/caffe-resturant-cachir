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
        pw.Font.ttf(await rootBundle.load('assets/fonts/print/NotoSansArabic-Regular-static.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/fonts/print/NotoSansArabic-Bold-static.ttf')),
      );
}

class ReceiptLabels {
  const ReceiptLabels(this.ar);
  final bool ar;

  String _(String a, String e) => ar ? a : e;
  String get receipt => _('فاتورة', 'RECEIPT');
  String get takeawayReceipt => _('فاتورة تيك أواي', 'TAKEAWAY RECEIPT');
  String get delivery => _('دليفري', 'DELIVERY');
  String get kitchen => _('المطبخ', 'KITCHEN');
  String get bar => _('البار', 'BAR');
  String get dineIn => _('صالة', 'DINE-IN');
  String get takeaway => _('تيك أواي', 'TAKEAWAY');
  String get table => _('طاولة', 'TABLE');
  String get date => _('التاريخ', 'DATE');
  String get time => _('الوقت', 'TIME');
  String get cashier => _('الكاشير', 'CASHIER');
  String get batch => _('دفعة', 'BATCH');
  String get items => _('الأصناف', 'ITEMS');
  String get newOrder => _('طلب جديد', 'NEW ORDER');
  String get additional => _('إضافة', 'ADDITIONAL');
  String get reprint => _('إعادة طباعة', 'REPRINT');
  String get item => _('الصنف', 'ITEM');
  String get qty => _('كمية', 'QTY');
  String get price => _('سعر', 'PRICE');
  String get total => _('الإجمالي', 'TOTAL');
  String get subtotal => _('المجموع', 'SUBTOTAL');
  String get deliveryFee => _('خدمة التوصيل', 'DELIVERY FEE');
  String get serviceCharge => _('الخدمة', 'SERVICE');
  String get discount => _('الخصم', 'DISCOUNT');
  String get tax => _('الضريبة', 'TAX');
  String get payment => _('الدفع', 'PAYMENT');
  String get status => _('الحالة', 'STATUS');
  String get paid => _('المدفوع', 'PAID');
  String get paidStatus => _('مدفوع', 'PAID');
  String get unpaidStatus => _('غير مدفوع', 'UNPAID');
  String get card => _('بطاقة', 'CARD');
  String get change => _('الباقي', 'CHANGE');
  String get customer => _('العميل', 'CUSTOMER');
  String get phone => _('التليفون', 'PHONE');
  String get address => _('العنوان', 'ADDRESS');
  String get notes => _('ملاحظات', 'NOTES');
  String get note => _('ملاحظة', 'NOTE');
  String get thankYou => _('شكرًا لكم', 'THANK YOU');
  String get seeYouAgain => _('نتمنى رؤيتكم مرة أخرى', 'WE HOPE TO SEE YOU AGAIN');
  String get endOfTicket => _('نهاية التذكرة', 'END OF TICKET');
  String get shiftReport => _('تقرير الوردية', 'SHIFT REPORT');
  String get shift => _('الوردية', 'SHIFT');
  String get from => _('من', 'FROM');
  String get to => _('إلى', 'TO');
  String get paidOrders => _('الطلبات المدفوعة', 'PAID ORDERS');
  String get carriedOver => _('طلبات مرحّلة للوردية التالية', 'CARRIED OVER');
  String get cancelledOrders => _('طلبات ملغاة', 'CANCELLED');
  String get itemsSold => _('الأصناف المباعة', 'ITEMS SOLD');
  String get cashDrawer => _('الدرج', 'CASH DRAWER');
  String get openingCash => _('الرصيد الافتتاحي', 'OPENING');
  String get cashSales => _('مبيعات نقدية', 'CASH SALES');
  String get cardSales => _('مبيعات بطاقة', 'CARD SALES');
  String get expenses => _('مصروفات', 'EXPENSES');
  String get expected => _('المتوقع', 'EXPECTED');
  String get counted => _('الفعلي', 'COUNTED');
  String get difference => _('الفرق', 'DIFFERENCE');
  String get ordersCount => _('عدد الطلبات', 'ORDERS');
  String get none => _('لا يوجد', 'NONE');
  String get tel => _('تليفون', 'Tel');
  String get whatsapp => 'WhatsApp';
  String get website => _('الموقع', 'Web');
  String get taxNo => _('الرقم الضريبي', 'TAX NO');
  String get cr => _('سجل تجاري', 'C.R.');

  /// '#' is omitted in Arabic: bidi reordering would misplace it.
  String orderNo(int n) {
    final num = n.toString().padLeft(5, '0');
    return ar ? 'طلب رقم $num' : 'ORDER #$num';
  }

  String orderType(OrderType t) => switch (t) {
        OrderType.dineIn => dineIn,
        OrderType.takeaway => takeaway,
        OrderType.delivery => delivery,
      };

  String method(PaymentMethod? m) => switch (m) {
        PaymentMethod.cash => _('نقدي', 'CASH'),
        PaymentMethod.card => card,
        PaymentMethod.split => _('نقدي + بطاقة', 'CASH + CARD'),
        null => '-',
      };
}

final _arabic = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');

String formatAmount(int piastres) => (piastres / 100).toStringAsFixed(2);

/// Thermal receipt design system. Takes ready-made data models plus a
/// printer profile and produces a roll-width PDF page sized to its content.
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
  double _s(double pt) => pt * profile.paper.scale;
  double get _mm => PdfPageFormat.mm * profile.paper.scale;

  /// Column width expressed in printer characters.
  double _cols(int chars) => chars * profile.charWidthMm * PdfPageFormat.mm;

  // ── Templates ────────────────────────────────────────────────────────────

  Future<pw.Document> renderCustomerReceipt(ReceiptData d) => _page([
        ...renderRestaurantHeader(customer: true),
        _banner(d.orderType == OrderType.takeaway ? labels.takeawayReceipt : labels.receipt,
            size: 13),
        ...renderOrderHeader(d.orderNumber, d.orderType, d.tableName, station: false),
        if (d.isReprint) _banner(labels.reprint, size: 10, inverted: false),
        ..._meta(d.dateTime, d.cashier),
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
        _banner(labels.delivery, size: 24),
        _center(labels.orderNo(d.orderNumber), _fit(labels.orderNo(d.orderNumber), _s(20)),
            bold: true),
        if (d.isReprint) _banner(labels.reprint, size: 10, inverted: false),
        ..._meta(d.dateTime, d.cashier),
        renderSeparator(solid: true),
        ...renderDeliveryInfo(d.delivery ?? const DeliveryInfo()),
        renderSeparator(solid: true),
        ...renderReceiptItems(d.lines),
        renderSeparator(),
        ...renderTotals(d),
        renderSeparator(),
        _kv(labels.payment, labels.method(d.paymentMethod), bold: true),
        _kv(labels.status, d.isPaid ? labels.paidStatus : labels.unpaidStatus,
            bold: true, size: 12),
        ...renderFooter(customer: true),
      ]);

  /// End-of-shift count (جرد) on the cashier printer.
  Future<pw.Document> renderShiftReport(ShiftReportData r, {int? countedCash}) {
    final t = r.totals;
    List<pw.Widget> orders(String title, List<ShiftOrderLine> list, {bool method = false}) => [
          renderSeparator(solid: true),
          _text('$title (${list.length})', _s(11), bold: true),
          if (list.isEmpty) _text(labels.none, _s(9)),
          for (final o in list)
            _kv('#${o.orderNumber}  ${o.label}',
                '${method ? '${labels.method(o.method)}  ' : ''}${formatAmount(o.amount)}',
                size: 9),
        ];
    return _page([
      ...renderRestaurantHeader(customer: false),
      _banner(labels.shiftReport, size: 15),
      if (r.shift.scheduleName.isNotEmpty) _center(r.shift.scheduleName, _s(12), bold: true),
      _kv(labels.cashier, r.employeeName, size: 9),
      _kv(labels.from, '${_date(r.shift.startedAt)} ${_time(r.shift.startedAt)}', size: 9),
      _kv(labels.to, '${_date(r.until)} ${_time(r.until)}', size: 9),
      renderSeparator(solid: true),
      _kv(labels.ordersCount, '${t.paidOrders}', bold: true),
      _kv(labels.total, formatAmount(t.totalSales), bold: true, size: 13),
      _kv(labels.cashSales, formatAmount(t.cashSales)),
      _kv(labels.cardSales, formatAmount(t.cardSales)),
      _kv(labels.discount, formatAmount(t.discounts)),
      _kv(labels.deliveryFee, formatAmount(t.deliveryFees)),
      if (t.serviceCharges > 0) _kv(labels.serviceCharge, formatAmount(t.serviceCharges)),
      ...orders(labels.paidOrders, r.paid, method: true),
      ...orders(labels.carriedOver, r.carriedOver),
      ...orders(labels.cancelledOrders, r.cancelled),
      renderSeparator(solid: true),
      _text(labels.itemsSold, _s(11), bold: true),
      if (r.itemsSold.isEmpty) _text(labels.none, _s(9)),
      for (final e in r.itemsSold.entries) _kv(e.key, '${e.value}', size: 9),
      renderSeparator(solid: true),
      _text(labels.cashDrawer, _s(11), bold: true),
      _kv(labels.openingCash, formatAmount(t.openingCash)),
      _kv(labels.cashSales, formatAmount(t.cashSales)),
      _kv(labels.expenses, '-${formatAmount(t.expenses)}'),
      _kv(labels.expected, formatAmount(t.expectedCash), bold: true),
      if (countedCash != null) ...[
        _kv(labels.counted, formatAmount(countedCash), bold: true),
        _kv(labels.difference, formatAmount(countedCash - t.expectedCash), bold: true),
      ],
      ...renderFooter(customer: false),
    ]);
  }

  Future<pw.Document> renderKitchenTicket(TicketData d) => _station(d, labels.kitchen);

  Future<pw.Document> renderBarTicket(TicketData d) => _station(d, labels.bar);

  Future<pw.Document> renderCategoryTicket(TicketData d) =>
      _station(d, d.stationName.isEmpty ? labels.kitchen : d.stationName);

  Future<pw.Document> renderTicket(TicketData d) => switch (d.kind) {
        TicketKind.kitchen => renderKitchenTicket(d),
        TicketKind.bar => renderBarTicket(d),
        TicketKind.category => renderCategoryTicket(d),
      };

  Future<pw.Document> _station(TicketData d, String station) {
    final status = d.isAdditional ? labels.additional : labels.newOrder;
    return _page([
      ...renderRestaurantHeader(customer: false),
      _banner(station.toUpperCase(), size: 15),
      ...renderOrderHeader(d.orderNumber, d.orderType, d.tableName, station: true),
      if (d.isReprint) _banner(labels.reprint, size: 11, inverted: false),
      ..._meta(d.dateTime, d.cashier, date: false),
      _kv(labels.batch, '#${d.batchNumber.toString().padLeft(3, '0')}', bold: true, size: 11),
      _banner(status, size: 13, inverted: d.isAdditional),
      renderSeparator(solid: true),
      ...renderItems(d.lines),
      renderSeparator(solid: true),
      _center(status, _s(11), bold: true),
      ...renderFooter(customer: false),
    ]);
  }

  // ── Building blocks ──────────────────────────────────────────────────────

  /// Logo, name, address lines, phones and optional contacts. Only fields that
  /// exist are printed; a missing logo takes no space.
  List<pw.Widget> renderRestaurantHeader({required bool customer}) {
    final r = restaurant;
    final showLogo = r.logoBytes != null &&
        profile.supportsLogo &&
        (customer || profile.logoOnStationTickets);
    return [
      if (showLogo) ?_logo(r.logoBytes!, compact: !customer),
      if (r.name.isNotEmpty) _center(r.name, _s(customer ? 16 : 12), bold: true),
      for (final line in r.addressLines) _center(line, _s(8.5)),
      for (final p in r.phones) _center('${labels.tel}: $p', _s(8.5)),
      if (r.whatsapp.isNotEmpty) _center('${labels.whatsapp}: ${r.whatsapp}', _s(8.5)),
      if (r.website.isNotEmpty) _center('${labels.website}: ${r.website}', _s(8.5)),
      if (customer && r.taxNumber.isNotEmpty) _center('${labels.taxNo}: ${r.taxNumber}', _s(8)),
      if (customer && r.commercialRegistration.isNotEmpty)
        _center('${labels.cr}: ${r.commercialRegistration}', _s(8)),
      renderSeparator(double: true),
    ];
  }

  /// ORDER #, the order type directly under it, then the table (dine-in).
  List<pw.Widget> renderOrderHeader(int number, OrderType? type, String table,
          {required bool station}) =>
      [
        _center(labels.orderNo(number), _fit(labels.orderNo(number), _s(station ? 28 : 15)),
            bold: true),
        if (type != null) renderOrderType(type, big: station),
        if (type == OrderType.dineIn && table.isNotEmpty)
          _center(_tableText(table), _s(station ? 20 : 13), bold: true),
      ];

  pw.Widget renderOrderType(OrderType type, {required bool big}) =>
      _banner(labels.orderType(type), size: big ? 14 : 11, inverted: big);

  /// Kitchen/bar/category items: big "2x NAME"; sizes, extras and notes are
  /// indented under the name so they never merge with it.
  List<pw.Widget> renderItems(List<TicketLine> lines) => [
        _text(labels.items, _s(9), bold: true),
        for (final (i, l) in lines.indexed) ...[
          if (i > 0) renderSeparator(),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(
              width: _cols(5),
              child: _text('${l.quantity}x', _s(15), bold: true, dir: pw.TextDirection.ltr),
            ),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                _text(l.name.toUpperCase(), _s(15), bold: true),
                ...renderModifiers(l.modifiers, size: 12),
                if (l.notes.isNotEmpty) ...[
                  _text('${labels.note}:', _s(10), bold: true),
                  _text(l.notes.toUpperCase(), _s(12), bold: true),
                ],
              ]),
            ),
          ]),
        ],
      ];

  /// Choices (sizes) print as the plain value; extras as "+ value".
  List<pw.Widget> renderModifiers(List<PrintModifier> mods, {double size = 10}) => [
        for (final m in mods)
          _text(m.isExtra ? '+ ${m.name.toUpperCase()}' : m.name.toUpperCase(), _s(size),
              bold: true),
      ];

  /// ITEM | QTY | PRICE (80mm only) | TOTAL, sized in printer characters.
  /// Long names wrap inside ITEM; numbers keep their columns.
  List<pw.Widget> renderReceiptItems(List<ReceiptLine> lines) {
    final showPrice = profile.paper.showUnitPrice;
    pw.Widget row(String name, String qty, String price, String total,
            {bool bold = false, double size = 9.5, List<pw.Widget> under = const []}) =>
        pw.Padding(
          padding: pw.EdgeInsets.symmetric(vertical: 0.5 * _mm),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [_text(name, _s(size), bold: bold), ...under],
              ),
            ),
            pw.SizedBox(width: _cols(4), child: _num(qty, size, bold: bold, center: true)),
            if (showPrice) pw.SizedBox(width: _cols(9), child: _num(price, size, bold: bold)),
            pw.SizedBox(width: _cols(10), child: _num(total, size, bold: bold)),
          ]),
        );

    return [
      row(labels.item, labels.qty, labels.price, labels.total, bold: true, size: 8.5),
      renderSeparator(),
      for (final l in lines)
        row(
          l.name,
          '${l.quantity}',
          formatAmount(l.unitPrice),
          formatAmount(l.lineTotal),
          under: [
            for (final m in l.modifiers)
              _text(
                  m.isExtra
                      ? '+ ${m.name}${m.extraPrice > 0 ? ' (${formatAmount(m.extraPrice)})' : ''}'
                      : m.name,
                  _s(8.5)),
            if (l.notes.isNotEmpty) _text('${labels.note}: ${l.notes}', _s(8.5)),
          ],
        ),
    ];
  }

  List<pw.Widget> renderTotals(ReceiptData d) => [
        _kv(labels.subtotal, formatAmount(d.subtotal)),
        if (d.deliveryFee > 0) _kv(labels.deliveryFee, formatAmount(d.deliveryFee)),
        if (d.serviceCharge > 0) _kv(labels.serviceCharge, formatAmount(d.serviceCharge)),
        _kv(labels.discount, d.discount > 0 ? '-${formatAmount(d.discount)}' : formatAmount(0)),
        _kv(labels.tax, formatAmount(d.tax)),
        renderSeparator(solid: true),
        _kv(labels.total,
            '${formatAmount(d.total)}${restaurant.currencySymbol.isEmpty ? '' : ' ${restaurant.currencySymbol}'}',
            bold: true, size: 14),
      ];

  List<pw.Widget> renderPayment(ReceiptData d) => [
        _kv(labels.payment, labels.method(d.paymentMethod), bold: true),
        if (d.cashReceived != null)
          _kv(labels.paid, formatAmount(d.cashReceived!))
        else if (d.paymentMethod == PaymentMethod.card)
          _kv(labels.paid, formatAmount(d.cardReceived ?? d.total)),
        if (d.paymentMethod == PaymentMethod.split && (d.cardReceived ?? 0) > 0)
          _kv(labels.card, formatAmount(d.cardReceived!)),
        if (d.change != null) _kv(labels.change, formatAmount(d.change!), bold: true),
      ];

  /// Customer block of the delivery receipt; empty fields print nothing.
  List<pw.Widget> renderDeliveryInfo(DeliveryInfo i) {
    pw.Widget field(String label, String value, double size) => pw.Padding(
          padding: pw.EdgeInsets.only(bottom: 0.8 * _mm),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            _text(label, _s(8.5), bold: true),
            _text(value, _s(size), bold: true),
          ]),
        );
    return [
      for (final (label, value, size) in [
        (labels.customer, i.name, 13.0),
        (labels.phone, i.phone, 13.0),
        (labels.address, i.address, 12.0),
        (labels.notes, i.notes, 11.0),
      ])
        if (value.trim().isNotEmpty) field(label, value.trim(), size),
    ];
  }

  List<pw.Widget> renderFooter({required bool customer}) {
    final r = restaurant;
    if (!customer) {
      return [
        _center('— ${labels.endOfTicket} —', _s(8)),
        pw.SizedBox(height: 3 * _mm),
      ];
    }
    return [
      pw.SizedBox(height: 2 * _mm),
      _center(labels.thankYou, _s(13), bold: true),
      _center(labels.seeYouAgain, _s(9.5), bold: true),
      if (r.footerMessage.isNotEmpty &&
          r.footerMessage != labels.thankYou &&
          r.footerMessage != labels.seeYouAgain)
        _center(r.footerMessage, _s(9)),
      if (r.facebook.isNotEmpty || r.instagram.isNotEmpty) renderSeparator(),
      if (r.facebook.isNotEmpty) _center('Facebook: ${r.facebook}', _s(8)),
      if (r.instagram.isNotEmpty) _center('Instagram: ${r.instagram}', _s(8)),
      pw.SizedBox(height: 3 * _mm),
    ];
  }

  pw.Widget renderSeparator({bool solid = false, bool double = false}) => double
      ? pw.Container(
          margin: pw.EdgeInsets.symmetric(vertical: 1 * _mm),
          height: 1.6 * _mm,
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(width: 1),
              bottom: pw.BorderSide(width: 1),
            ),
          ),
        )
      : pw.Divider(
          height: 2.2 * _mm,
          thickness: solid ? 1.2 : 0.8,
          color: PdfColors.black,
          borderStyle: solid ? pw.BorderStyle.solid : pw.BorderStyle.dashed,
        );

  // ── Primitives ───────────────────────────────────────────────────────────

  Future<pw.Document> _page(List<pw.Widget> children) async {
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat(profile.paperWidthMm * PdfPageFormat.mm, double.infinity,
          marginAll: profile.paper.marginMm * PdfPageFormat.mm),
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      build: (_) => pw.Directionality(
        textDirection: _rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: children),
      ),
    ));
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
    final maxW = profile.logoMaxWidthMm * PdfPageFormat.mm * (compact ? 0.7 : 1);
    final maxH = profile.logoMaxHeightMm * PdfPageFormat.mm * (compact ? 0.6 : 1);
    final scale = [maxW / w, maxH / h].reduce((a, b) => a < b ? a : b);
    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: 1 * _mm),
      child: pw.Center(child: pw.Image(image, width: w * scale, height: h * scale)),
    );
  }

  List<pw.Widget> _meta(DateTime dt, String cashier, {bool date = true}) => [
        if (date) _kv(labels.date, _date(dt), size: 9),
        _kv(labels.time, _time(dt), size: 9),
        if (cashier.isNotEmpty) _kv(labels.cashier, cashier, size: 9),
      ];

  pw.TextDirection _dirOf(String s) =>
      _arabic.hasMatch(s) ? pw.TextDirection.rtl : pw.TextDirection.ltr;

  pw.TextAlign get _startAlign => _rtl ? pw.TextAlign.right : pw.TextAlign.left;
  pw.TextAlign get _endAlign => _rtl ? pw.TextAlign.left : pw.TextAlign.right;

  pw.Widget _text(String s, double size,
          {bool bold = false, pw.TextAlign? align, pw.TextDirection? dir, PdfColor? color}) =>
      pw.Text(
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

  pw.Widget _num(String s, double size, {bool bold = false, bool center = false}) =>
      _text(s, _s(size), bold: bold, align: center ? pw.TextAlign.center : _endAlign);

  pw.Widget _center(String s, double size, {bool bold = false}) =>
      _text(s, size, bold: bold, align: pw.TextAlign.center);

  pw.Widget _kv(String k, String v, {bool bold = false, double size = 10}) => pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: 0.3 * _mm),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _text(k, _s(size), bold: bold),
          pw.SizedBox(width: 2 * _mm),
          pw.Expanded(child: _text(v, _s(size), bold: bold, align: _endAlign)),
        ]),
      );

  /// High-contrast block: white on solid black, or a black outline box.
  pw.Widget _banner(String s, {double size = 12, bool inverted = true}) => pw.Container(
        margin: pw.EdgeInsets.symmetric(vertical: 0.8 * _mm),
        padding: pw.EdgeInsets.symmetric(vertical: 0.8 * _mm, horizontal: 1 * _mm),
        decoration: inverted
            ? const pw.BoxDecoration(color: PdfColors.black)
            : pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
        child: _text(s, _s(size),
            bold: true,
            align: pw.TextAlign.center,
            color: inverted ? PdfColors.white : PdfColors.black),
      );

  String _tableText(String table) {
    final lower = table.toLowerCase();
    return lower.contains('table') || table.contains('طاولة') || table.contains('ترابيزة')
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
