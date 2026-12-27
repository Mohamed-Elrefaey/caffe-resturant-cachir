import 'dart:typed_data';

import '../../core/database/tables.dart';

/// Thermal roll widths. Everything in the renderer is derived from these
/// numbers, never from a fixed pixel width.
enum PaperWidth {
  mm58(58, 2.0, 0.80),
  mm80(80, 3.0, 1.0);

  const PaperWidth(this.mm, this.marginMm, this.scale);
  final int mm;
  final double marginMm;

  /// Font/spacing multiplier relative to the 80mm design.
  final double scale;

  /// 58mm is too narrow for a separate unit-price column.
  bool get showUnitPrice => this == mm80;

  static PaperWidth fromMm(int? mm) => (mm ?? 80) <= 58 ? mm58 : mm80;
}

abstract final class ModifierKindName {
  static const choice = 'choice';
  static const extra = 'extra';
}

class PrintModifier {
  final String name;

  /// [ModifierKindName.choice] (e.g. a size — printed plainly),
  /// [ModifierKindName.extra] (printed as "+ name"), or '' for legacy data.
  final String kind;
  final int extraPrice;
  const PrintModifier(this.name, {this.kind = '', this.extraPrice = 0});

  bool get isExtra =>
      kind == ModifierKindName.extra || (kind.isEmpty && extraPrice > 0);

  Map<String, dynamic> toJson() => {'name': name, 'kind': kind};

  static PrintModifier fromJson(Object? j) => j is Map
      ? PrintModifier(
          j['name'] as String? ?? '',
          kind: j['kind'] as String? ?? '',
        )
      : PrintModifier('$j');
}

class TicketLine {
  final String name;
  final int quantity;
  final List<PrintModifier> modifiers;
  final String notes;
  const TicketLine(
    this.name,
    this.quantity, {
    this.modifiers = const [],
    this.notes = '',
  });
}

enum TicketKind { kitchen, bar, category }

/// Data for a kitchen / bar / category station ticket.
class TicketData {
  final TicketKind kind;

  /// Station title for category printers (printer configuration name).
  final String stationName;
  final int orderNumber;
  final OrderType? orderType;
  final String tableName;
  final DateTime dateTime;
  final String cashier;
  final int batchNumber;
  final List<TicketLine> lines;
  final bool isReprint;

  const TicketData({
    required this.kind,
    this.stationName = '',
    required this.orderNumber,
    this.orderType,
    this.tableName = '',
    required this.dateTime,
    this.cashier = '',
    this.batchNumber = 1,
    required this.lines,
    this.isReprint = false,
  });

  bool get isAdditional => batchNumber > 1;

  /// Reads a stored print-job payload, including payloads written before the
  /// template redesign (no orderType/tableName, modifiers as plain strings).
  factory TicketData.fromPayload(String ticketType, Map<String, dynamic> p) {
    final kind = switch (ticketType) {
      'bar' => TicketKind.bar,
      'category' => TicketKind.category,
      _ => TicketKind.kitchen,
    };
    final type = OrderType.values
        .where((t) => t.name == p['orderType'])
        .firstOrNull;
    return TicketData(
      kind: kind,
      stationName: p['label'] as String? ?? '',
      orderNumber: p['orderNumber'] as int? ?? 0,
      orderType: type,
      tableName: p['tableName'] as String? ?? '',
      dateTime:
          DateTime.tryParse(p['sentAt'] as String? ?? '') ??
          DateTime.now().toUtc(),
      cashier: p['waiter'] as String? ?? '',
      batchNumber: p['batchNumber'] as int? ?? 1,
      isReprint: p.containsKey('reprintOf'),
      lines: [
        for (final i
            in (p['items'] as List? ?? const []).cast<Map<String, dynamic>>())
          TicketLine(
            i['name'] as String? ?? '',
            i['qty'] as int? ?? 0,
            modifiers: [
              for (final m in (i['mods'] as List? ?? const []))
                PrintModifier.fromJson(m),
            ],
            notes: i['notes'] as String? ?? '',
          ),
      ],
    );
  }
}

class ReceiptLine {
  final String name;
  final int quantity;
  final int unitPrice;
  final int lineTotal;
  final List<PrintModifier> modifiers;
  final String notes;
  const ReceiptLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.modifiers = const [],
    this.notes = '',
  });
}

class DeliveryInfo {
  final String name;
  final String phone;
  final String address;
  final String notes;
  const DeliveryInfo({
    this.name = '',
    this.phone = '',
    this.address = '',
    this.notes = '',
  });
}

/// Restaurant identity printed at the top of every ticket. Built from the
/// app settings at print time — nothing here is hardcoded.
class RestaurantInfo {
  final String name;
  final Uint8List? logoBytes;
  final List<String> addressLines;
  final List<String> phones;
  final String whatsapp;
  final String website;
  final String facebook;
  final String instagram;
  final String taxNumber;
  final String commercialRegistration;
  final String footerMessage;
  final String currencySymbol;

  const RestaurantInfo({
    required this.name,
    this.logoBytes,
    this.addressLines = const [],
    this.phones = const [],
    this.whatsapp = '',
    this.website = '',
    this.facebook = '',
    this.instagram = '',
    this.taxNumber = '',
    this.commercialRegistration = '',
    this.footerMessage = '',
    this.currencySymbol = '',
  });
}

/// What a given printer can do; every layout measurement derives from it.
class PrinterProfile {
  const PrinterProfile(this.paper);
  final PaperWidth paper;

  factory PrinterProfile.forWidthMm(int? mm) =>
      PrinterProfile(PaperWidth.fromMm(mm));

  int get paperWidthMm => paper.mm;
  double get printableWidthMm => paper.mm - 2 * paper.marginMm;

  /// Standard ESC/POS Font A characters per line (12×24 dots).
  int get charsPerLine => paper == PaperWidth.mm58 ? 32 : 48;

  /// Width of one character cell, used to size columns in "characters".
  double get charWidthMm => printableWidthMm / charsPerLine;

  double get baseFontPt => 10 * paper.scale;
  bool get supportsBold => true;

  /// Arabic is shaped by the PDF renderer, so any Windows driver prints it.
  bool get supportsArabic => true;
  bool get supportsCut => true;
  bool get supportsLogo => true;

  /// Station tickets carry the logo only when the roll is wide enough.
  bool get logoOnStationTickets => paper == PaperWidth.mm80;
  double get logoMaxWidthMm => printableWidthMm * 0.6;
  double get logoMaxHeightMm => paper == PaperWidth.mm58 ? 16 : 22;
}

/// Data for customer / takeaway / delivery receipts. Amounts in piastres.
class ReceiptData {
  final int orderNumber;
  final OrderType orderType;
  final String tableName;
  final DateTime dateTime;
  final String cashier;
  final List<ReceiptLine> lines;
  final int subtotal;
  final int deliveryFee;
  final int serviceCharge;
  final int discount;
  final int tax;

  /// Tax rate in basis points (1400 = 14%).
  final int taxRate;
  final int total;
  final PaymentMethod? paymentMethod;
  final int? cashReceived;
  final int? cardReceived;
  final bool isPaid;
  final DeliveryInfo? delivery;
  final bool isReprint;

  const ReceiptData({
    required this.orderNumber,
    required this.orderType,
    this.tableName = '',
    required this.dateTime,
    this.cashier = '',
    required this.lines,
    required this.subtotal,
    this.deliveryFee = 0,
    this.serviceCharge = 0,
    this.discount = 0,
    this.tax = 0,
    this.taxRate = 0,
    required this.total,
    this.paymentMethod,
    this.cashReceived,
    this.cardReceived,
    this.isPaid = true,
    this.delivery,
    this.isReprint = false,
  });

  int? get change =>
      cashReceived != null && cashReceived! + (cardReceived ?? 0) > total
      ? cashReceived! + (cardReceived ?? 0) - total
      : null;
}
