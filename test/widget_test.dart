import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cafe_pos/main.dart';

void main() {
  testWidgets('App boots and shows login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: CafePosApp()));
    await tester.pump();
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
