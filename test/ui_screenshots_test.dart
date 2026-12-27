// Renders every screen to PNG for design review.
// Run: SCREENSHOT_DIR=<dir> flutter test test/ui_screenshots_test.dart
// Uses a throwaway SQLite file in a temp directory, never the real database.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cafe_pos/core/database/database.dart';
import 'package:cafe_pos/core/database/database_provider.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/core/settings/app_settings.dart';
import 'package:cafe_pos/core/theme/app_theme.dart';
import 'package:cafe_pos/features/auth/application/auth_provider.dart';
import 'package:cafe_pos/features/auth/presentation/login_screen.dart';
import 'package:cafe_pos/features/customers/presentation/customers_screen.dart';
import 'package:cafe_pos/features/dashboard/presentation/home_dashboard.dart';
import 'package:cafe_pos/features/employees/presentation/employees_screen.dart';
import 'package:cafe_pos/features/expenses/presentation/expenses_screen.dart';
import 'package:cafe_pos/features/menu_management/presentation/menu_management_screen.dart';
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:cafe_pos/features/orders/presentation/orders_screen.dart';
import 'package:cafe_pos/features/orders/presentation/pos_screen.dart';
import 'package:cafe_pos/features/printers/presentation/printers_screen.dart';
import 'package:cafe_pos/features/reports/presentation/reports_screen.dart';
import 'package:cafe_pos/features/reservations/presentation/reservations_screen.dart';
import 'package:cafe_pos/features/settings/presentation/settings_screen.dart';
import 'package:cafe_pos/features/shifts/presentation/shift_close_screen.dart';
import 'package:cafe_pos/features/shifts/presentation/shift_schedules_screen.dart';
import 'package:cafe_pos/features/tables/presentation/floor_plan_screen.dart';
import 'package:cafe_pos/features/workspace/service_workspace.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

final _outDir = Platform.environment['SCREENSHOT_DIR'];
final _boundary = GlobalKey();
const _uuid = Uuid();
final _errors = <String>[];

Future<void> _loadFonts() async {
  final regular = File(
    'assets/fonts/NotoSansArabic-Regular.ttf',
  ).readAsBytesSync();
  final bold = File(
    'assets/fonts/print/NotoSansArabic-Bold-static.ttf',
  ).readAsBytesSync();
  for (final family in [
    'NotoSansArabic',
    'FlutterTest',
    'Segoe UI',
    'Roboto',
  ]) {
    await (FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(regular)))
          ..addFont(Future.value(ByteData.sublistView(bold))))
        .load();
  }
  final root =
      Platform.environment['FLUTTER_ROOT'] ?? r'C:\flutter\src\flutter';
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
      .load();
}

/// Lets real I/O (SQLite, streams) complete, then renders the result.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _show(
  WidgetTester tester,
  ProviderContainer c,
  Widget screen,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: RepaintBoundary(
        key: _boundary,
        child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: KeyedSubtree(key: UniqueKey(), child: screen),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await _settle(tester);
  final bytes = await tester.runAsync(() async {
    final ro =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await ro.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  File('$_outDir/$name.png').writeAsBytesSync(bytes!);
}

void main() {
  testWidgets('ui screenshots', (tester) async {
    Directory(_outDir!).createSync(recursive: true);
    // flutter_test draws shadows as hard outlines by default; render them for real.
    debugDisableShadows = false;
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      _errors.add(details.exceptionAsString().split('\n').first);
    };
    addTearDown(() => FlutterError.onError = original);

    await tester.runAsync(_loadFonts);
    await tester.runAsync(() => initializeDateFormatting('ar'));
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({
      'settings.businessName': 'Caffe & Resturant',
      'settings.address': '123 شارع الجيش، شبين الكوم',
      'settings.phone': '01000000000',
      'settings.printMode': 'categoryBased',
    });
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final tmp = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('cafe_ui_'),
    ))!;
    final db = AppDatabase.forTesting(
      NativeDatabase(File('${tmp.path}/ui.sqlite')),
    );
    final c = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final settings = AppSettings(
      businessName: 'Caffe & Resturant',
      printMode: PrintMode.categoryBased.name,
    );
    final service = OrderWorkflowService(
      db,
      settings: () => settings,
      executor: (_) async {},
    );

    // ── Sample data ──────────────────────────────────────────────────────
    await tester.runAsync(
      () => c.read(authProvider.notifier).loginWithPin('0000'),
    );
    final admin = c.read(authProvider).employee!;
    await tester.runAsync(() async {
      if (c.read(authProvider).shift == null) {
        final slots = await db.employeesDao.getSchedules();
        await c
            .read(authProvider.notifier)
            .startShift(50000, schedule: slots.first);
      }
    });

    late String dineIn;
    late String tableId;
    late String customerId;
    await tester.runAsync(() async {
      final cats = await db.select(db.categories).get();
      final hot = cats.first;
      await db.printersDao.insertPrinter(
        PrintersCompanion.insert(
          id: _uuid.v4(),
          name: 'طابعة الكاشير الرئيسية بجوار الباب',
          type: PrinterType.customer,
          systemName: const Value('XP-80C Cashier Printer (USB001)'),
        ),
      );
      await db.printersDao.insertPrinter(
        PrintersCompanion.insert(
          id: _uuid.v4(),
          name: 'المطبخ',
          type: PrinterType.mainKitchen,
          systemName: const Value('XP-80 Kitchen'),
        ),
      );

      final longId = _uuid.v4();
      await db.productsDao.insertProduct(
        ProductsCompanion.insert(
          id: longId,
          categoryId: hot.id,
          name: 'فرابتشينو كراميل بالكريمة المخفوقة وصوص الشوكولاتة البلجيكية',
          price: 12500,
        ),
      );
      final sized = _uuid.v4();
      await db.productsDao.insertProduct(
        ProductsCompanion.insert(
          id: sized,
          categoryId: hot.id,
          name: 'لاتيه بالأحجام',
          price: 6000,
        ),
      );
      final group = _uuid.v4();
      await db.productsDao.insertModifierGroup(
        ModifierGroupsCompanion.insert(
          id: group,
          productId: sized,
          name: 'الحجم',
          isRequired: const Value(true),
        ),
      );
      for (final (n, p) in [('صغير', 0), ('وسط', 1000), ('كبير', 2000)]) {
        await db.productsDao.insertModifier(
          ModifiersCompanion.insert(
            id: _uuid.v4(),
            groupId: group,
            name: n,
            extraPrice: Value(p),
          ),
        );
      }

      final tables = await db.sectionsTablesDao.allTables();
      tableId = tables[1].id;
      Future<String> order(OrderType type, int number, {String? table}) async {
        final id = _uuid.v4();
        await db.ordersDao.insertOrder(
          OrdersCompanion.insert(
            id: id,
            employeeId: admin.id,
            type: type,
            createdAt: DateTime.now().toUtc(),
            tableId: Value(table),
            orderNumber: Value(number),
          ),
        );
        if (table != null) await db.sectionsTablesDao.setOccupied(table, true);
        return id;
      }

      Future<void> item(
        String orderId,
        String productId,
        String name,
        int price,
        int qty, {
        String notes = '',
      }) => db.ordersDao.insertOrderItem(
        OrderItemsCompanion.insert(
          id: _uuid.v4(),
          orderId: orderId,
          productId: productId,
          name: name,
          price: price,
          quantity: Value(qty),
          notes: Value(notes),
        ),
      );

      dineIn = await order(OrderType.dineIn, 5003, table: tableId);
      await item(
        dineIn,
        longId,
        'فرابتشينو كراميل بالكريمة المخفوقة وصوص الشوكولاتة البلجيكية',
        12500,
        12,
      );
      await item(
        dineIn,
        sized,
        'لاتيه بالأحجام',
        8000,
        2,
        notes: 'بدون سكر، حليب شوفان، ساخن جدًا من فضلك',
      );
      await service.sendNewItems(
        orderId: dineIn,
        employeeId: admin.id,
        waiterName: admin.name,
      );
      final t2 = await order(OrderType.dineIn, 12045, table: tables[3].id);
      await item(t2, sized, 'لاتيه بالأحجام', 6000, 3);

      customerId = await db.customersDao.createCustomer(
        'عبد الرحمن محمد عبد العزيز الشرقاوي',
      );
      await db.customersDao.addPhone(customerId, '01012345678');
      await db.customersDao.addAddress(
        customerId,
        '12 شارع البحر الأعظم، برج النور، الدور الحادي عشر، شقة 1104، شبين الكوم',
      );
      final past = await order(OrderType.delivery, 10231);
      await item(
        past,
        longId,
        'فرابتشينو كراميل بالكريمة المخفوقة وصوص الشوكولاتة البلجيكية',
        12500,
        2,
      );
      await service.payOrder(
        orderId: past,
        employeeId: admin.id,
        cashierName: admin.name,
        sendNewItems: true,
        payment: const PaymentInput(
          method: PaymentMethod.cash,
          total: 27500,
          cashReceived: 27500,
          deliveryFee: 2500,
          customerName: 'عبد الرحمن محمد عبد العزيز الشرقاوي',
          customerPhone: '01012345678',
          customerAddress: '12 شارع البحر الأعظم',
        ),
      );
      await db.expensesDao.insertExpense(
        ExpensesCompanion.insert(
          id: _uuid.v4(),
          employeeId: admin.id,
          category: 'خامات',
          amount: 125000,
          description: const Value(
            'شراء بن وحليب وسكر للأسبوع القادم من المورد الرئيسي',
          ),
          createdAt: DateTime.now().toUtc(),
        ),
      );
      await db.reservationsDao.insertReservation(
        ReservationsCompanion.insert(
          id: _uuid.v4(),
          tableId: tables[2].id,
          customerName: 'منى عبد الله',
          reservedAt: DateTime.now().toUtc(),
          customerPhone: const Value('01122223333'),
          partySize: const Value(6),
          notes: const Value('عيد ميلاد — تجهيز كيكة'),
        ),
      );
    });

    // ── Screens ──────────────────────────────────────────────────────────
    await _show(tester, c, const HomeDashboardScreen());
    await _shot(tester, '01_home');
    for (var i = 0; i < 3; i++) {
      await _show(tester, c, ServiceWorkspace(initial: i));
      await _shot(tester, '02_workspace_$i');
    }
    await _show(tester, c, const FloorPlanScreen());
    await _shot(tester, '03_floor_plan');
    await _show(tester, c, PosScreen(orderId: dineIn, tableId: tableId));
    await _shot(tester, '04_pos_dinein');
    await tester.enterText(
      find.descendant(
        of: find
            .ancestor(of: find.text('الخدمة'), matching: find.byType(Row))
            .first,
        matching: find.byType(TextField),
      ),
      '1250',
    );
    await _settle(tester);
    await _shot(tester, '04b_pos_dinein_service');
    await _show(tester, c, const PosScreen(mode: PosMode.takeaway));
    await tester.enterText(
      find.widgetWithText(TextField, 'ابحث عن صنف...'),
      'بالأحجام',
    );
    await _settle(tester);
    await tester.tap(find.text('لاتيه بالأحجام'));
    await _settle(tester);
    await _shot(tester, '05_pos_modifier_dialog');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    await _shot(tester, '06_pos_takeaway');
    await _show(tester, c, const PosScreen(mode: PosMode.delivery));
    await tester.enterText(
      find.widgetWithText(TextField, 'رقم الهاتف'),
      '01012345678',
    );
    await _settle(tester);
    await _shot(tester, '07_pos_delivery');

    await _show(tester, c, const OrdersScreen());
    await _shot(tester, '08_orders');
    await _show(tester, c, const CustomersScreen());
    await _shot(tester, '09_customers');
    await _show(tester, c, CustomerDetailScreen(customerId: customerId));
    await _shot(tester, '10_customer_detail');
    await _show(tester, c, const ReservationsScreen());
    await _shot(tester, '11_reservations');
    await _show(tester, c, const ExpensesScreen());
    await _shot(tester, '12_expenses');
    await _show(tester, c, const ReportsScreen());
    await _shot(tester, '13_reports');
    await _show(tester, c, const EmployeesScreen());
    await _shot(tester, '14_employees');
    await _show(tester, c, const MenuManagementScreen());
    await _shot(tester, '15_menu_0');
    for (final (i, tab) in ['الطاولات', 'الفئات', 'المنتجات'].indexed) {
      final f = find.widgetWithText(Tab, tab);
      if (f.evaluate().isEmpty) continue;
      await tester.tap(f.first);
      await _settle(tester);
      await _shot(tester, '15_menu_${i + 1}');
    }
    await _show(tester, c, const PrintersScreen());
    await _shot(tester, '16_printers');
    await _show(tester, c, const SettingsScreen());
    await _shot(tester, '17_settings');
    await _show(tester, c, const ShiftSchedulesScreen());
    await _shot(tester, '18_shift_schedules');
    await _show(tester, c, const ShiftCloseScreen());
    await _shot(tester, '19_shift_close');

    await tester.runAsync(() => c.read(authProvider.notifier).endShift(50000));
    await _show(tester, c, const PosScreen(mode: PosMode.takeaway));
    await _shot(tester, '20_no_shift');
    await tester.tap(find.text('فتح وردية'));
    await _settle(tester);
    await _shot(tester, '21_open_shift_dialog');

    c.read(authProvider.notifier).logout();
    await _show(tester, c, LoginScreen(onLoggedIn: () {}));
    await _shot(tester, '00_login');

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    // close() completes on a mix of real I/O and fake-clock timers: drive both.
    var closed = false;
    db.close().then((_) => closed = true);
    for (var i = 0; i < 100 && !closed; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.runAsync(() async {
      try {
        await tmp.delete(recursive: true);
      } on FileSystemException {
        // Windows may still hold the file briefly; it is in the temp dir anyway.
      }
    });
    FlutterError.onError = original;
    debugDisableShadows = true; // the binding checks this before tearDowns run
    File('$_outDir/_errors.txt').writeAsStringSync(_errors.join('\n'));
    debugPrint('errors: ${_errors.length}\n${_errors.join('\n')}');
    expect(_errors, isEmpty, reason: _errors.join('\n'));
  }, skip: Platform.environment['SCREENSHOT_DIR'] == null);
}
