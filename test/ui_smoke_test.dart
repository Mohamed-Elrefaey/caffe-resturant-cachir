import 'package:cafe_pos/core/database/database.dart';
import 'package:cafe_pos/core/database/database_provider.dart';
import 'package:cafe_pos/core/database/tables.dart';
import 'package:cafe_pos/core/utils/money.dart';
import 'package:cafe_pos/core/keyboard/keyboard_navigation.dart';
import 'package:cafe_pos/core/widgets/toast.dart';
import 'package:cafe_pos/features/auth/application/auth_provider.dart';
import 'package:cafe_pos/features/auth/presentation/shift_button.dart';
import 'package:cafe_pos/features/customers/presentation/customers_screen.dart';
import 'package:cafe_pos/features/menu_management/presentation/products_tab.dart';
import 'package:cafe_pos/features/orders/presentation/orders_screen.dart';
import 'package:cafe_pos/features/orders/presentation/pos_screen.dart';
import 'package:cafe_pos/features/settings/presentation/settings_screen.dart';
import 'package:cafe_pos/features/workspace/service_workspace.dart';
import 'package:cafe_pos/features/shifts/presentation/shift_watcher.dart';
import 'package:cafe_pos/features/shifts/shift_providers.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _navKey = GlobalKey<NavigatorState>();

/// Drives the real screens against an in-memory database, logged in as the
/// seeded admin (PIN 0000).
Future<(ProviderContainer, AppDatabase)> _pump(
  WidgetTester tester,
  Widget screen, {
  bool openShift = true,
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final container = ProviderContainer(
    overrides: [appDatabaseProvider.overrideWithValue(db)],
  );
  await _io(tester, container.read(authProvider.notifier).loginWithPin('0000'));
  if (openShift && container.read(authProvider).shift == null) {
    await _io(tester, container.read(authProvider.notifier).startShift(0));
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: _navKey,
        builder: (context, child) => KeyboardNavigation(
          navigator: () => _navKey.currentState,
          child: child!,
        ),
        home: Directionality(textDirection: TextDirection.rtl, child: screen),
      ),
    ),
  );
  await _settle(tester);
  return (container, db);
}

/// Completes [f] by pumping frames (drift's in-memory database finishes on
/// microtasks, so no real-time waiting is needed).
Future<T> _io<T>(WidgetTester tester, Future<T> f) async {
  var done = false;
  late T value;
  f.then((v) {
    value = v;
    done = true;
  });
  for (var i = 0; i < 200 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(done, isTrue, reason: 'database call did not complete');
  return value;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _dispose(
  WidgetTester tester,
  ProviderContainer c,
  AppDatabase db,
) async {
  await tester.pumpWidget(const SizedBox());
  c.dispose();
  await _io(tester, db.close());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('admin panel: side drawer opens every section', (tester) async {
    final (c, db) = await _pump(tester, const SettingsScreen());
    const titles = [
      'الإعدادات العامة',
      'الطابعات',
      'القائمة والأصناف',
      'التقارير',
      'الموظفون',
      'العملاء',
      'المصروفات',
      'مواعيد الورديات',
      'الطلبات',
    ];
    for (final t in titles) {
      expect(
        find.widgetWithText(ListTile, t),
        findsOneWidget,
        reason: 'drawer item $t',
      );
    }
    for (final t in titles) {
      await tester.tap(find.widgetWithText(ListTile, t));
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: 'section $t renders');
    }
    // Contact fields exist in general settings.
    await tester.tap(find.widgetWithText(ListTile, 'الإعدادات العامة'));
    await _settle(tester);
    expect(find.text('واتساب (اختياري)'), findsOneWidget);
    // Collapse to icons only.
    await tester.tap(find.byTooltip('تصغير القائمة'));
    await _settle(tester);
    expect(find.text('الطابعات'), findsNothing, reason: 'collapsed to icons');
    await tester.tap(find.byTooltip('تكبير القائمة'));
    await _settle(tester);
    expect(find.text('الطابعات'), findsOneWidget);
    await _dispose(tester, c, db);
  });

  testWidgets('customers: add a customer with phone + address, open details', (
    tester,
  ) async {
    final (c, db) = await _pump(tester, const CustomersScreen());
    expect(find.text('لا يوجد عملاء بعد'), findsOneWidget);
    await tester.tap(find.text('عميل جديد'));
    await _settle(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'الاسم'),
      'محمد أحمد',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'رقم التليفون'),
      '01012345678',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'العنوان بالكامل (اختياري)'),
      'شبين الكوم - شارع الجيش',
    );
    await tester.tap(find.text('حفظ'));
    await _settle(tester);
    // Details page opened.
    expect(find.text('01012345678'), findsWidgets); // list row + details page
    expect(find.text('شبين الكوم - شارع الجيش'), findsOneWidget);
    expect(find.text('الطلبات'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester, c, db);
  });

  testWidgets(
    'POS delivery: registered phone shows saved addresses; fee is added to total',
    (tester) async {
      final (c, db) = await _pump(
        tester,
        const PosScreen(mode: PosMode.delivery),
      );
      await _io(tester, () async {
        final id = await db.customersDao.createCustomer('Ali');
        await db.customersDao.addPhone(id, '01099999999');
        await db.customersDao.addAddress(id, 'Home: 12 Nile St.');
        await db.customersDao.addAddress(id, 'Work: 5 Bahr St.');
      }());

      await tester.enterText(
        find.widgetWithText(TextField, 'رقم الهاتف'),
        '01099999999',
      );
      await _settle(tester);
      expect(find.text('عميل مسجل: Ali'), findsOneWidget);
      expect(
        find.widgetWithText(ChoiceChip, 'Work: 5 Bahr St.'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(ChoiceChip, 'Home: 12 Nile St.'),
        findsOneWidget,
      );
      expect(find.text('عنوان جديد'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Home: 12 Nile St.'));
      await _settle(tester);
      expect(find.widgetWithText(TextField, 'العنوان بالكامل'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'العنوان بالكامل'),
            )
            .controller!
            .text,
        'Home: 12 Nile St.',
      );

      final feeRow = find
          .ancestor(of: find.text('سعر التوصيل'), matching: find.byType(Row))
          .first;
      await tester.enterText(
        find.descendant(of: feeRow, matching: find.byType(TextField)),
        '25',
      );
      await _settle(tester);
      expect(find.text('+ ${formatMoney(2500)}'), findsOneWidget);
      expect(
        find.text(formatMoney(2500)),
        findsWidgets,
        reason: 'empty cart: total = fee',
      );

      await tester.tap(find.text('عنوان جديد'));
      await _settle(tester);
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'العنوان بالكامل'),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
      await _dispose(tester, c, db);
    },
  );

  testWidgets(
    'POS pricing: dine-in service field is editable and updates the total live; '
    'takeaway/delivery have no service field',
    (tester) async {
      final (c, db) = await _pump(tester, const SizedBox());
      final table = (await _io(tester, db.sectionsTablesDao.allTables())).first;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: PosScreen(tableId: table.id),
            ),
          ),
        ),
      );
      await _settle(tester);

      Finder fieldIn(String label) => find.descendant(
        of: find
            .ancestor(of: find.text(label), matching: find.byType(Row))
            .first,
        matching: find.byType(TextField),
      );

      expect(find.text('الخدمة'), findsOneWidget);
      expect(
        tester.widget<TextField>(fieldIn('الخدمة')).controller!.text,
        '0',
        reason: 'defaults to 0',
      );
      expect(find.text('سعر التوصيل'), findsNothing);

      await tester.tap(find.text('شاي').first); // 15.00
      await _settle(tester);
      await tester.enterText(
        fieldIn('الضريبة %'),
        '0',
      ); // isolate the service charge
      await _settle(tester);
      expect(
        find.text(formatMoney(1500)),
        findsWidgets,
        reason: 'total = subtotal',
      );

      await tester.enterText(fieldIn('الخدمة'), '17');
      await _settle(tester);
      expect(find.text('+ ${formatMoney(1700)}'), findsOneWidget);
      expect(
        find.text(formatMoney(3200)),
        findsOneWidget,
        reason: 'total = 15 + 17 service',
      );

      await tester.tap(
        find.text('شاي').first,
      ); // second tea: items change → total follows
      await _settle(tester);
      expect(
        find.text(formatMoney(4700)),
        findsOneWidget,
        reason: 'total = 30 + 17 service',
      );

      for (final mode in [PosMode.takeaway, PosMode.delivery]) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: MaterialApp(
              key: UniqueKey(),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: PosScreen(mode: mode),
              ),
            ),
          ),
        );
        await _settle(tester);
        expect(
          find.text('الخدمة'),
          findsNothing,
          reason: '$mode has no service charge',
        );
        expect(
          find.text('سعر التوصيل'),
          mode == PosMode.delivery ? findsOneWidget : findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
      await _dispose(tester, c, db);
    },
  );

  testWidgets('keyboard: Backspace deletes while typing, goes back otherwise', (
    tester,
  ) async {
    final (c, db) = await _pump(tester, const CustomersScreen());
    await tester.tap(find.text('عميل جديد'));
    await _settle(tester);
    final nameField = find.widgetWithText(TextField, 'الاسم');
    await tester.enterText(nameField, 'Ali');
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await _settle(tester);
    expect(
      find.byType(AlertDialog),
      findsOneWidget,
      reason: 'typing: dialog stays open',
    );

    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await _settle(tester);
    expect(
      find.byType(AlertDialog),
      findsNothing,
      reason: 'not typing: Backspace closes dialog',
    );
    await _dispose(tester, c, db);
  });

  testWidgets(
    'keyboard: Enter in a dialog field saves; Enter in a multi-line field does not',
    (tester) async {
      final (c, db) = await _pump(tester, const CustomersScreen());
      await tester.tap(find.text('عميل جديد'));
      await _settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'العنوان بالكامل (اختياري)'),
        'Nile St.',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(
        find.byType(AlertDialog),
        findsOneWidget,
        reason: 'multi-line field keeps Enter',
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'الاسم'),
        'Enter Customer',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('Enter Customer'),
        findsWidgets,
        reason: 'customer saved by Enter',
      );
      await _dispose(tester, c, db);
    },
  );

  testWidgets('keyboard: Enter in general settings presses Save', (
    tester,
  ) async {
    final (c, db) = await _pump(tester, const SettingsScreen());
    await tester.enterText(
      find.widgetWithText(TextField, 'اسم المحل / الكافيه'),
      'My Cafe',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('تم حفظ الإعدادات'), findsOneWidget);
    // Toast: far right edge, vertically centred, semi-transparent, slides out.
    await tester.pump(const Duration(milliseconds: 400)); // slide-in finished
    final card = tester.getRect(find.byKey(const ValueKey('toast')));
    expect((card.right - 1584).abs(), lessThan(3), reason: 'far right edge');
    expect(
      (card.center.dy - 500).abs(),
      lessThan(40),
      reason: 'vertically centred',
    );
    final bg = tester
        .widget<Material>(find.byKey(const ValueKey('toast')))
        .color!;
    expect(bg.a, closeTo(toastOpacity, 0.01), reason: 'semi-transparent');
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400)); // slide-out finished
    await _settle(tester);
    expect(
      find.text('تم حفظ الإعدادات'),
      findsNothing,
      reason: 'slides out after 3s',
    );
    await _dispose(tester, c, db);
  });

  testWidgets('keyboard: Enter in POS search adds the first matching product', (
    tester,
  ) async {
    final (c, db) = await _pump(
      tester,
      const PosScreen(mode: PosMode.takeaway),
    );
    expect(find.text('لا توجد أصناف في السلة'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'ابحث عن صنف...'),
      'شاي',
    );
    // On desktop, Enter in a text field fires its text-input 'done' action.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(
      find.text('لا توجد أصناف في السلة'),
      findsNothing,
      reason: 'product added to cart',
    );
    await _dispose(tester, c, db);
  });

  testWidgets('shift button: open with opening cash, end keeps today\'s sales', (
    tester,
  ) async {
    final (c, db) = await _pump(
      tester,
      const Scaffold(appBar: _ShiftBar()),
      openShift: false,
    );
    // The app's startup auto-login (cashier) may finish after ours; log in again.
    await _io(tester, c.read(authProvider.notifier).loginWithPin('0000'));
    await _settle(tester);
    // Admin has no open shift → "open shift".
    expect(find.text('فتح وردية'), findsOneWidget);
    await tester.tap(find.text('فتح وردية'));
    await _settle(tester);
    // The dialog offers the schedule slots and the opening cash.
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    // Fields: cashier name (prefilled), then opening cash.
    await tester.enterText(find.byType(TextField).first, 'كاشير الصباح');
    await tester.enterText(find.byType(TextField).last, '100');
    await tester.sendKeyEvent(
      LogicalKeyboardKey.enter,
    ); // presses "بدء الوردية"
    await _settle(tester);

    final shift = c.read(authProvider).shift!;
    expect(shift.openingCash, 10000);
    expect(shift.scheduleName, isNotEmpty);
    expect(shift.plannedEnd, isNotNull);
    expect(shift.cashierName, 'كاشير الصباح');
    expect(
      c.read(authProvider).cashierName,
      'كاشير الصباح',
      reason: 'printed on receipts',
    );
    expect(find.textContaining('إنهاء '), findsOneWidget);
    await _io(tester, db.employeesDao.incrementShiftSales(shift.id, 5000));

    // Ending opens the full shift count.
    await tester.tap(find.textContaining('إنهاء '));
    await _settle(tester);
    expect(find.text('جرد الوردية'), findsOneWidget);
    expect(find.text('المتوقع في الدرج'), findsOneWidget);
    await tester.tap(find.text('طباعة الجرد وإنهاء الوردية'));
    await _settle(tester);
    await tester.tap(find.text('متابعة بنفس الحساب'));
    await _settle(tester);

    expect(find.text('فتح وردية'), findsOneWidget);
    expect(c.read(authProvider).employee, isNotNull, reason: 'still logged in');
    final saved = await _io(
      tester,
      (db.select(db.shifts)..where((t) => t.id.equals(shift.id))).getSingle(),
    );
    expect(saved.endedAt, isNotNull);
    expect(
      saved.totalSales,
      5000,
      reason: 'sales not overwritten when closing',
    );
    expect(
      saved.closingCash,
      10000,
      reason: 'no cash orders: drawer = opening cash',
    );
    await _dispose(tester, c, db);
  });

  testWidgets(
    'POS: deleting a digit of a registered phone clears its name and address',
    (tester) async {
      final (c, db) = await _pump(
        tester,
        const PosScreen(mode: PosMode.delivery),
      );
      await _io(tester, () async {
        final id = await db.customersDao.createCustomer('Ali');
        await db.customersDao.addPhone(id, '01099999999');
        await db.customersDao.addAddress(id, 'Home: 12 Nile St.');
        final id2 = await db.customersDao.createCustomer('Sara');
        await db.customersDao.addPhone(id2, '01188888888');
        await db.customersDao.addAddress(id2, 'Sara address');
      }());
      String text(String label) => tester
          .widget<TextField>(find.widgetWithText(TextField, label))
          .controller!
          .text;

      await tester.enterText(
        find.widgetWithText(TextField, 'رقم الهاتف'),
        '01099999999',
      );
      await _settle(tester);
      expect(text('اسم العميل'), 'Ali');
      expect(text('العنوان بالكامل'), 'Home: 12 Nile St.');

      await tester.enterText(
        find.widgetWithText(TextField, 'رقم الهاتف'),
        '0109999999',
      );
      await _settle(tester);
      expect(text('اسم العميل'), isEmpty);
      expect(text('العنوان بالكامل'), isEmpty);
      expect(find.textContaining('عميل مسجل'), findsNothing);

      // Switching straight to another registered number shows that customer.
      await tester.enterText(
        find.widgetWithText(TextField, 'رقم الهاتف'),
        '01099999999',
      );
      await _settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'رقم الهاتف'),
        '01188888888',
      );
      await _settle(tester);
      expect(text('اسم العميل'), 'Sara');
      expect(text('العنوان بالكامل'), 'Sara address');
      await _dispose(tester, c, db);
    },
  );
  testWidgets(
    'no open shift: the order screen is blocked until a shift is opened',
    (tester) async {
      final (c, db) = await _pump(
        tester,
        const PosScreen(mode: PosMode.takeaway),
        openShift: false,
      );
      await _io(tester, c.read(authProvider.notifier).loginWithPin('0000'));
      await _settle(tester);
      expect(find.text('لا توجد وردية مفتوحة'), findsOneWidget);
      expect(find.text('ابحث عن صنف...'), findsNothing);

      await tester.tap(find.text('فتح وردية'));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(find.text('لا توجد وردية مفتوحة'), findsNothing);
      expect(find.text('ابحث عن صنف...'), findsOneWidget);
      await _dispose(tester, c, db);
    },
  );

  testWidgets(
    'restart: an open shift is resumed with the employee who opened it',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final admin = await _io(tester, db.employeesDao.getByPin('0000'));
      await _io(
        tester,
        db.employeesDao.startShift(
          ShiftsCompanion.insert(
            id: 'open-shift',
            employeeId: admin!.id,
            startedAt: DateTime.now().toUtc(),
            openingCash: const Value(30000),
          ),
        ),
      );

      // "Restart": a fresh container runs the startup auto-login.
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      c.read(authProvider);
      for (var i = 0; i < 50 && c.read(authProvider).employee == null; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(c.read(authProvider).employee!.id, admin.id);
      expect(c.read(authProvider).shift!.id, 'open-shift');
      expect(c.read(authProvider).shift!.openingCash, 30000);

      // A colleague logging in joins the same shift.
      await _io(tester, c.read(authProvider.notifier).loginWithPin('1234'));
      expect(c.read(authProvider).shift!.id, 'open-shift');

      // No new shift was created automatically.
      final all = await _io(tester, db.select(db.shifts).get());
      expect(all.length, 1);
      c.dispose();
      await _io(tester, db.close());
    },
  );
  testWidgets(
    'scheduled shift: 15-min warning, forced count at end, snooze, handover to next cashier',
    (tester) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 9, 28, 15, 40);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
        ],
      );
      await _io(tester, c.read(authProvider.notifier).loginWithPin('0000'));
      await _settle(tester);
      await _io(tester, c.read(authProvider.notifier).loginWithPin('0000'));
      final schedules = await _io(tester, db.employeesDao.getSchedules());
      final morning = schedules.firstWhere((s) => s.startMinute == 8 * 60);
      await _io(
        tester,
        c.read(authProvider.notifier).startShift(50000, schedule: morning),
      );
      expect(
        c.read(authProvider).shift!.plannedEnd!.toLocal(),
        DateTime(2026, 9, 28, 16),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            navigatorKey: _navKey,
            builder: (context, child) => KeyboardNavigation(
              navigator: () => _navKey.currentState,
              child: ShiftWatcher(
                navigator: () => _navKey.currentState,
                interval: const Duration(seconds: 1),
                child: child!,
              ),
            ),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: PosScreen(mode: PosMode.takeaway),
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('ابحث عن صنف...'), findsOneWidget);

      // 14 minutes before the end → warning toast.
      now = DateTime(2026, 9, 28, 15, 46);
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.textContaining('تنتهي بعد 14 دقيقة'), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));

      // End time → the count screen opens by itself.
      now = DateTime(2026, 9, 28, 16, 0);
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.text('انتهى وقت الوردية — جرد الوردية'), findsOneWidget);
      expect(find.textContaining('مرحّلة للوردية التالية'), findsWidgets);

      // Snooze 5 minutes → back to the POS; after 5 minutes the count returns.
      await tester.tap(find.text('تذكير بعد 5 دقائق'));
      await _settle(tester);
      expect(find.text('ابحث عن صنف...'), findsOneWidget);
      now = DateTime(2026, 9, 28, 16, 6);
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.text('انتهى وقت الوردية — جرد الوردية'), findsOneWidget);

      // Close: prints, ends the shift, proposes the next one.
      await tester.tap(find.text('طباعة الجرد وإنهاء الوردية'));
      await _settle(tester);
      expect(find.text('تسليم الوردية'), findsOneWidget);
      expect(find.textContaining('الوردية المسائية'), findsWidgets);
      final closed = await _io(
        tester,
        (db.select(db.shifts)..where((t) => t.id.isNotNull())).get(),
      );
      expect(closed.single.endedAt, isNotNull);
      expect(closed.single.closingCash, 50000);
      final report = await _io(tester, db.select(db.printJobs).get());
      expect(report.single.ticketType, 'shift_report');

      await tester.tap(find.text('تسجيل دخول الكاشير التالي'));
      await _settle(tester);
      expect(
        c.read(authProvider).employee,
        isNull,
        reason: 'next cashier must use their PIN',
      );
      final evening = schedules.firstWhere((s) => s.startMinute == 16 * 60);
      expect(c.read(handoverProvider)!.scheduleId, evening.id);
      expect(c.read(handoverProvider)!.cash, 50000);

      // Next cashier logs in → asked to open the next shift, prefilled.
      await _io(tester, c.read(authProvider.notifier).loginWithPin('1234'));
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.text('فتح وردية'), findsWidgets);
      expect(
        find.textContaining('رصيد مُسلَّم من الوردية السابقة'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      final next = c.read(authProvider).shift!;
      expect(next.scheduleName, 'الوردية المسائية');
      expect(next.openingCash, 50000);
      expect(next.plannedEnd!.toLocal(), DateTime(2026, 9, 29, 0));

      await tester.pumpWidget(const SizedBox());
      c.dispose();
      await _io(tester, db.close());
    },
  );

  testWidgets('products screen: each category with its products', (
    tester,
  ) async {
    final (c, db) = await _pump(tester, const ProductsTab());
    expect(find.textContaining('مشروبات'), findsOneWidget);
    expect(find.text('5 منتج'), findsOneWidget);
    expect(find.text('4 منتج'), findsOneWidget);
    expect(find.text('3 منتج'), findsOneWidget);
    // Products sit under their category.
    final drinks = find.ancestor(
      of: find.textContaining('مشروبات'),
      matching: find.byType(ExpansionTile),
    );
    expect(
      find.descendant(of: drinks, matching: find.text('شاي')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: drinks, matching: find.text('برجر لحم')),
      findsNothing,
    );
    await _dispose(tester, c, db);
  });

  testWidgets('orders screen: no tabs, orders grouped under the shift', (
    tester,
  ) async {
    final (c, db) = await _pump(tester, const SizedBox());
    final shift = c.read(authProvider).shift!;
    await _io(
      tester,
      db.ordersDao.insertOrder(
        OrdersCompanion.insert(
          id: 'o1',
          employeeId: shift.employeeId,
          type: OrderType.takeaway,
          createdAt: DateTime.now().toUtc(),
          status: const Value(OrderStatus.paid),
          paidAt: Value(DateTime.now().toUtc()),
          totalAmount: const Value(4500),
          orderNumber: const Value(77),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: OrdersScreen(),
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('الطلبات حسب الورديات'), findsOneWidget);
    expect(find.textContaining('جارية'), findsOneWidget);
    expect(find.textContaining('1 طلب'), findsOneWidget);
    expect(find.text('#77'), findsOneWidget);
    await _dispose(tester, c, db);
  });
  testWidgets(
    'service workspace: rail switches tables/takeaway/delivery; table order opens inside',
    (tester) async {
      final (c, db) = await _pump(tester, const ServiceWorkspace(initial: 0));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('ابحث برقم الطاولة...'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('تيك أواي'),
        ),
      );
      await _settle(tester);
      expect(find.text('ابحث عن صنف...'), findsWidgets);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('الطاولات'),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('طاولة 1'));
      await _settle(tester);
      // The table's order screen opened inside the workspace; the rail stays.
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('ابحث عن صنف...'), findsWidgets);

      // Backspace (not typing) goes back one step inside the section.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.tap(find.byType(NavigationRail).first, warnIfMissed: false);
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await _settle(tester);
      expect(
        find.byType(NavigationRail),
        findsOneWidget,
        reason: 'still in the workspace',
      );
      expect(
        find.text('ابحث برقم الطاولة...'),
        findsOneWidget,
        reason: 'back on the tables',
      );
      await _dispose(tester, c, db);
    },
  );
}

class _ShiftBar extends StatelessWidget implements PreferredSizeWidget {
  const _ShiftBar();
  @override
  Size get preferredSize => const Size.fromHeight(56);
  @override
  Widget build(BuildContext context) => AppBar(actions: const [ShiftButton()]);
}
