// Generates the screenshots used in the user manual.
// Run: flutter test test/manual_screenshots_test.dart --dart-define=SCREENSHOTS=true
// Output: build/manual_screens/*.png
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
import 'package:cafe_pos/features/orders/application/order_workflow_service.dart';
import 'package:cafe_pos/features/orders/presentation/orders_screen.dart';
import 'package:cafe_pos/features/orders/presentation/pos_screen.dart';
import 'package:cafe_pos/features/settings/presentation/settings_screen.dart';
import 'package:cafe_pos/features/shifts/presentation/shift_close_screen.dart';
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

const _enabled = bool.fromEnvironment('SCREENSHOTS');
final _out = Directory('build/manual_screens');
final _boundary = GlobalKey();
const _uuid = Uuid();

Future<void> _loadFonts() async {
  // The theme asks for NotoSansArabic, some widgets fall back to the platform
  // font, and tests default to "FlutterTest" — map them all to the real font.
  for (final family in [
    'NotoSansArabic',
    'FlutterTest',
    'Segoe UI',
    'Roboto',
  ]) {
    final loader = FontLoader(family)
      ..addFont(
        rootBundle.load('assets/fonts/print/NotoSansArabic-Regular-static.ttf'),
      )
      ..addFont(
        rootBundle.load('assets/fonts/print/NotoSansArabic-Bold-static.ttf'),
      );
    await loader.load();
  }
  final root =
      Platform.environment['FLUTTER_ROOT'] ?? r'C:\flutter\src\flutter';
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  );
  final iconLoader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
  await iconLoader.load();
}

Future<T> _io<T>(WidgetTester tester, Future<T> f) async {
  var done = false;
  late T value;
  f.then((v) {
    value = v;
    done = true;
  });
  for (var i = 0; i < 300 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(done, isTrue);
  return value;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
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
  File('${_out.path}/$name.png').writeAsBytesSync(bytes!);
}

void main() {
  testWidgets('manual screenshots', (tester) async {
    _out.createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    await tester.runAsync(() => initializeDateFormatting('ar'));
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({
      'settings.businessName': 'Caffe & Resturant',
      'settings.address': '123 شارع الجيش، شبين الكوم',
      'settings.phone': '01000000000',
      'settings.whatsapp': '01000000000',
      'settings.printMode': 'categoryBased',
    });
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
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
      executor: (job) async {
        if (job.printerSystemName == 'PIZZA-PRINTER') {
          throw Exception('الطابعة غير متصلة');
        }
      },
    );

    // ── Sample data ──────────────────────────────────────────────────────
    await _io(tester, () async {
      for (final cat in await db.select(db.categories).get()) {
        await (db.update(
          db.categories,
        )..where((t) => t.id.equals(cat.id))).write(
          CategoriesCompanion(
            icon: const Value(''),
            department: Value(
              cat.name == 'مشروبات'
                  ? CategoryDepartment.bar
                  : CategoryDepartment.kitchen,
            ),
          ),
        );
      }
      Future<void> printer(
        String name,
        PrinterType type,
        String sys, [
        List<String> cats = const [],
      ]) async {
        final id = _uuid.v4();
        await db.printersDao.insertPrinter(
          PrintersCompanion.insert(
            id: id,
            name: name,
            type: type,
            systemName: Value(sys),
          ),
        );
        if (cats.isNotEmpty) {
          await db.printersDao.setPrinterCategories(id, cats);
        }
      }

      final food = (await db.select(db.categories).get()).firstWhere(
        (c) => c.name == 'أكل',
      );
      await printer('طابعة الكاشير', PrinterType.customer, 'XP-80 Cashier');
      await printer('المطبخ الرئيسي', PrinterType.mainKitchen, 'XP-80 Kitchen');
      await printer('البار', PrinterType.mainBar, 'XP-58 Bar');
      await printer('طابعة البيتزا', PrinterType.category, 'PIZZA-PRINTER', [
        food.id,
      ]);
    }());
    await _io(tester, c.read(authProvider.notifier).loginWithPin('1234'));
    await _settle(tester);
    await _io(tester, c.read(authProvider.notifier).loginWithPin('1234'));
    final cashier = c.read(authProvider).employee!;
    if (c.read(authProvider).shift == null) {
      final slots = await _io(tester, db.employeesDao.getSchedules());
      await _io(
        tester,
        c.read(authProvider.notifier).startShift(50000, schedule: slots.first),
      );
    }

    final products = await _io(tester, db.select(db.products).get());
    Product p(String name) => products.firstWhere((x) => x.name == name);
    final tables = await _io(tester, db.sectionsTablesDao.allTables());

    Future<String> order(
      OrderType type, {
      String? tableId,
      int number = 0,
    }) async {
      final id = _uuid.v4();
      await db.ordersDao.insertOrder(
        OrdersCompanion.insert(
          id: id,
          employeeId: cashier.id,
          type: type,
          createdAt: DateTime.now().toUtc(),
          tableId: Value(tableId),
          orderNumber: Value(number),
        ),
      );
      if (tableId != null) {
        await db.sectionsTablesDao.setOccupied(tableId, true);
      }
      return id;
    }

    Future<void> item(
      String orderId,
      String product,
      int qty, {
      String notes = '',
    }) => db.ordersDao.insertOrderItem(
      OrderItemsCompanion.insert(
        id: _uuid.v4(),
        orderId: orderId,
        productId: p(product).id,
        name: product,
        price: p(product).price,
        quantity: Value(qty),
        notes: Value(notes),
      ),
    );

    late String dineIn;
    await _io(tester, () async {
      dineIn = await order(
        OrderType.dineIn,
        tableId: tables[1].id,
        number: 124,
      );
      await item(dineIn, 'قهوة تركي', 2);
      await item(dineIn, 'برجر لحم', 1, notes: 'بدون بصل');
      await item(dineIn, 'بيتزا مارجريتا', 1);
      await service.sendNewItems(
        orderId: dineIn,
        employeeId: cashier.id,
        waiterName: cashier.name,
      );
      await item(dineIn, 'كابتشينو', 1);
      final tea = await order(
        OrderType.dineIn,
        tableId: tables[3].id,
        number: 125,
      );
      await item(tea, 'شاي', 3);
      await service.sendNewItems(
        orderId: tea,
        employeeId: cashier.id,
        waiterName: cashier.name,
      );

      final cust = await db.customersDao.createCustomer('محمد أحمد');
      await db.customersDao.addPhone(cust, '01012345678');
      await db.customersDao.addPhone(cust, '01122223333');
      await db.customersDao.addAddress(
        cust,
        '12 شارع البحر، الدور الثالث، شقة 7، شبين الكوم',
      );
      await db.customersDao.addAddress(cust, 'العمل: 5 شارع جمال عبد الناصر');
      final past = await order(OrderType.delivery, number: 120);
      await item(past, 'ساندويتش دجاج', 2);
      await service.payOrder(
        orderId: past,
        employeeId: cashier.id,
        cashierName: cashier.name,
        sendNewItems: true,
        payment: const PaymentInput(
          method: PaymentMethod.cash,
          total: 20500,
          cashReceived: 20500,
          deliveryFee: 2500,
          customerName: 'محمد أحمد',
          customerPhone: '01012345678',
          customerAddress: '12 شارع البحر، الدور الثالث، شقة 7، شبين الكوم',
        ),
      );
      final other = await db.customersDao.createCustomer('سارة علي');
      await db.customersDao.addPhone(other, '01233334444');
    }());

    // ── Screens ──────────────────────────────────────────────────────────
    await _show(tester, c, const HomeDashboardScreen());
    await _shot(tester, '01_home');

    await _show(tester, c, const ServiceWorkspace(initial: 0));
    await _shot(tester, '02b_workspace');

    await _show(tester, c, const FloorPlanScreen(isHome: false));
    await _shot(tester, '02_tables');

    await _show(tester, c, PosScreen(orderId: dineIn, tableId: tables[1].id));
    await _shot(tester, '03_pos_dinein');

    await _show(tester, c, const PosScreen(mode: PosMode.delivery));
    await tester.enterText(
      find.widgetWithText(TextField, 'رقم الهاتف'),
      '01012345678',
    );
    await _settle(tester);
    await tester.tap(find.text('برجر لحم').first);
    await _settle(tester);
    final feeRow = find
        .ancestor(of: find.text('سعر التوصيل'), matching: find.byType(Row))
        .first;
    await tester.enterText(
      find.descendant(of: feeRow, matching: find.byType(TextField)),
      '25',
    );
    await _settle(tester);
    await _shot(tester, '04_pos_delivery');

    await _show(tester, c, const CustomersScreen());
    await _shot(tester, '05_customers');
    await tester.tap(find.text('محمد أحمد'));
    await _settle(tester);
    await _shot(tester, '06_customer_detail');

    await _show(tester, c, const OrdersScreen());
    await _shot(tester, '07_orders');

    await _show(tester, c, const SettingsScreen());
    await _shot(tester, '08_admin_general');
    await tester.tap(find.widgetWithText(ListTile, 'الطابعات'));
    await _settle(tester);
    await _shot(tester, '09_admin_printers');
    await tester.tap(find.widgetWithText(ListTile, 'القائمة والأصناف'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(Tab, 'المنتجات'));
    await _settle(tester);
    await _shot(tester, '12_menu');
    await tester.tap(find.byTooltip('تصغير القائمة'));
    await _settle(tester);
    await _shot(tester, '13_admin_collapsed');

    await tester.tap(find.byTooltip('تكبير القائمة'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'مواعيد الورديات'));
    await _settle(tester);
    await _shot(tester, '14_shift_schedules');

    await _show(tester, c, const ShiftCloseScreen());
    await _shot(tester, '15_shift_count');

    await _io(tester, c.read(authProvider.notifier).endShift(50000));
    await _show(tester, c, const PosScreen(mode: PosMode.takeaway));
    await _shot(tester, '16_no_shift');
    await tester.tap(find.text('فتح وردية'));
    await _settle(tester);
    await _shot(tester, '17_open_shift');
    await tester.tap(find.text('إلغاء'));
    await _settle(tester);

    await _io(tester, () async {
      c.read(authProvider.notifier).logout();
    }());
    await _show(tester, c, LoginScreen(onLoggedIn: () {}));
    await _shot(tester, '00_login');

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    await _io(tester, db.close());
  }, skip: !_enabled);
}
