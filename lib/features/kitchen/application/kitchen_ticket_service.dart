import '../../../core/database/daos/printers_dao.dart';
import '../../../core/database/database.dart';
import '../../../core/database/tables.dart';
import '../../printing/print_models.dart';

class KitchenTicketItem {
  final String orderItemId;
  final String name;
  final int quantity;
  final List<PrintModifier> modifiers;
  final String notes;
  final String? categoryId;
  final CategoryDepartment department;

  KitchenTicketItem({
    required this.orderItemId,
    required this.name,
    required this.quantity,
    this.modifiers = const [],
    this.notes = '',
    this.categoryId,
    this.department = CategoryDepartment.general,
  });

  Map<String, dynamic> toJson() => {
    'orderItemId': orderItemId,
    'name': name,
    'qty': quantity,
    'mods': [for (final m in modifiers) m.toJson()],
    'notes': notes,
  };
}

/// ticketType values stored on PrintJobs.
abstract final class TicketType {
  static const kitchen = 'kitchen';
  static const bar = 'bar';
  static const category = 'category';
  static const receipt = 'receipt';
  static const deliveryReceipt = 'delivery_receipt';
  static const shiftReport = 'shift_report';
}

class TicketRoute {
  /// Null when the mode requires a printer type that is not configured.
  final Printer? printer;
  final String ticketType;
  final String label;
  final List<KitchenTicketItem> items;
  TicketRoute(this.printer, this.ticketType, this.label, this.items);
}

/// Printer Routing Engine. Routing uses only printer *type* and explicit
/// category assignments — never printer names. Category printers are
/// additional copies and never remove items from the main kitchen/bar ticket.
/// Items in a "general" department are treated as kitchen items.
Future<List<TicketRoute>> routeKitchenItems({
  required List<KitchenTicketItem> items,
  required PrintMode mode,
  required PrintersDao printersDao,
}) async {
  if (items.isEmpty) return [];
  final barItems = items
      .where((i) => i.department == CategoryDepartment.bar)
      .toList();
  final kitchenItems = items
      .where((i) => i.department != CategoryDepartment.bar)
      .toList();

  final routes = <TicketRoute>[];
  switch (mode) {
    case PrintMode.mainPrinter:
      final main = await resolveMainPrinter(printersDao);
      if (kitchenItems.isNotEmpty) {
        routes.add(TicketRoute(main, TicketType.kitchen, 'مطبخ', kitchenItems));
      }
      if (barItems.isNotEmpty) {
        routes.add(TicketRoute(main, TicketType.bar, 'بار', barItems));
      }

    case PrintMode.threePrinters:
    case PrintMode.categoryBased:
      final kitchen = await printersDao.getByType(PrinterType.mainKitchen);
      final bar = await printersDao.getByType(PrinterType.mainBar);
      if (kitchenItems.isNotEmpty) {
        routes.add(
          TicketRoute(kitchen, TicketType.kitchen, 'مطبخ', kitchenItems),
        );
      }
      if (barItems.isNotEmpty) {
        routes.add(TicketRoute(bar, TicketType.bar, 'بار', barItems));
      }
      if (mode == PrintMode.categoryBased) {
        for (final printer in await printersDao.getAll()) {
          if (printer.type != PrinterType.category || !printer.isActive) {
            continue;
          }
          final cats = (await printersDao.categoriesForPrinter(
            printer.id,
          )).toSet();
          final subset = items
              .where((i) => cats.contains(i.categoryId))
              .toList();
          if (subset.isNotEmpty) {
            routes.add(
              TicketRoute(printer, TicketType.category, printer.name, subset),
            );
          }
        }
      }
  }
  return routes;
}

/// Mode 1's single printer: the customer printer, else the main kitchen one.
Future<Printer?> resolveMainPrinter(PrintersDao dao) async =>
    await dao.getByType(PrinterType.customer) ??
    await dao.getByType(PrinterType.mainKitchen);

Future<Printer?> resolveReceiptPrinter(PrintMode mode, PrintersDao dao) =>
    mode == PrintMode.mainPrinter
    ? resolveMainPrinter(dao)
    : dao.getByType(PrinterType.customer);
