import 'package:cafe_pos/core/database/database.dart';
import 'package:cafe_pos/core/database/database_provider.dart';
import 'package:cafe_pos/core/utils/money.dart';
import 'package:cafe_pos/core/keyboard/keyboard_navigation.dart';
import 'package:cafe_pos/features/auth/application/auth_provider.dart';
import 'package:cafe_pos/features/customers/presentation/customers_screen.dart';
import 'package:cafe_pos/features/orders/presentation/pos_screen.dart';
import 'package:cafe_pos/features/settings/presentation/settings_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _navKey = GlobalKey<NavigatorState>();

/// Drives the real screens against an in-memory database, logged in as the
/// seeded admin (PIN 0000).
Future<(ProviderContainer, AppDatabase)> _pump(WidgetTester tester, Widget screen) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final container = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
  await _io(tester, container.read(authProvider.notifier).loginWithPin('0000'));
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      navigatorKey: _navKey,
      builder: (context, child) => KeyboardNavigation(
        navigator: () => _navKey.currentState,
        child: child!,
      ),
      home: Directionality(textDirection: TextDirection.rtl, child: screen),
    ),
  ));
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

Future<void> _dispose(WidgetTester tester, ProviderContainer c, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  c.dispose();
  await _io(tester, db.close());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('admin panel: side drawer opens every section', (tester) async {
    final (c, db) = await _pump(tester, const SettingsScreen());
    const titles = [
      'الإعدادات العامة', 'الطابعات', 'القائمة والأصناف', 'التقارير', 'الموظفون',
      'العملاء', 'المصروفات', 'الطلبات', 'سجل الطباعة', 'سجل العمليات',
    ];
    for (final t in titles) {
      expect(find.widgetWithText(ListTile, t), findsOneWidget, reason: 'drawer item $t');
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

  testWidgets('customers: add a customer with phone + address, open details', (tester) async {
    final (c, db) = await _pump(tester, const CustomersScreen());
    expect(find.text('لا يوجد عملاء بعد'), findsOneWidget);
    await tester.tap(find.text('عميل جديد'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'الاسم'), 'محمد أحمد');
    await tester.enterText(find.widgetWithText(TextField, 'رقم التليفون'), '01012345678');
    await tester.enterText(
        find.widgetWithText(TextField, 'العنوان بالكامل (اختياري)'), 'شبين الكوم - شارع الجيش');
    await tester.tap(find.text('حفظ'));
    await _settle(tester);
    // Details page opened.
    expect(find.text('01012345678'), findsWidgets); // list row + details page
    expect(find.text('شبين الكوم - شارع الجيش'), findsOneWidget);
    expect(find.text('الطلبات'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester, c, db);
  });

  testWidgets('POS delivery: registered phone shows saved addresses; fee is added to total',
      (tester) async {
    final (c, db) = await _pump(tester, const PosScreen(mode: PosMode.delivery));
    await _io(tester, () async {
      final id = await db.customersDao.createCustomer('Ali');
      await db.customersDao.addPhone(id, '01099999999');
      await db.customersDao.addAddress(id, 'Home: 12 Nile St.');
      await db.customersDao.addAddress(id, 'Work: 5 Bahr St.');
    }());

    await tester.enterText(find.widgetWithText(TextField, 'رقم الهاتف'), '01099999999');
    await _settle(tester);
    expect(find.text('عميل مسجل: Ali'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Work: 5 Bahr St.'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Home: 12 Nile St.'), findsOneWidget);
    expect(find.text('عنوان جديد'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Home: 12 Nile St.'));
    await _settle(tester);
    expect(find.widgetWithText(TextField, 'العنوان بالكامل'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'العنوان بالكامل'))
            .controller!
            .text,
        'Home: 12 Nile St.');

    final feeRow = find.ancestor(of: find.text('سعر التوصيل'), matching: find.byType(Row)).first;
    await tester.enterText(find.descendant(of: feeRow, matching: find.byType(TextField)), '25');
    await _settle(tester);
    expect(find.text('+ ${formatMoney(2500)}'), findsOneWidget);
    expect(find.text(formatMoney(2500)), findsWidgets, reason: 'empty cart: total = fee');

    await tester.tap(find.text('عنوان جديد'));
    await _settle(tester);
    expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'العنوان بالكامل'))
            .controller!
            .text,
        isEmpty);
    expect(tester.takeException(), isNull);
    await _dispose(tester, c, db);
  });

  testWidgets('keyboard: Backspace deletes while typing, goes back otherwise', (tester) async {
    final (c, db) = await _pump(tester, const CustomersScreen());
    await tester.tap(find.text('عميل جديد'));
    await _settle(tester);
    final nameField = find.widgetWithText(TextField, 'الاسم');
    await tester.enterText(nameField, 'Ali');
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await _settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget, reason: 'typing: dialog stays open');

    FocusManager.instance.primaryFocus?.unfocus();
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await _settle(tester);
    expect(find.byType(AlertDialog), findsNothing, reason: 'not typing: Backspace closes dialog');
    await _dispose(tester, c, db);
  });

  testWidgets('keyboard: Enter in a dialog field saves; Enter in a multi-line field does not',
      (tester) async {
    final (c, db) = await _pump(tester, const CustomersScreen());
    await tester.tap(find.text('عميل جديد'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'العنوان بالكامل (اختياري)'), 'Nile St.');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget, reason: 'multi-line field keeps Enter');

    await tester.enterText(find.widgetWithText(TextField, 'الاسم'), 'Enter Customer');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Enter Customer'), findsWidgets, reason: 'customer saved by Enter');
    await _dispose(tester, c, db);
  });

  testWidgets('keyboard: Enter in general settings presses Save', (tester) async {
    final (c, db) = await _pump(tester, const SettingsScreen());
    await tester.enterText(find.widgetWithText(TextField, 'اسم المحل / الكافيه'), 'My Cafe');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('تم حفظ الإعدادات'), findsOneWidget);
    await _dispose(tester, c, db);
  });

  testWidgets('keyboard: Enter in POS search adds the first matching product', (tester) async {
    final (c, db) = await _pump(tester, const PosScreen(mode: PosMode.takeaway));
    expect(find.text('لا توجد أصناف في السلة'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'ابحث عن صنف...'), 'شاي');
    // On desktop, Enter in a text field fires its text-input 'done' action.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(find.text('لا توجد أصناف في السلة'), findsNothing, reason: 'product added to cart');
    await _dispose(tester, c, db);
  });
}