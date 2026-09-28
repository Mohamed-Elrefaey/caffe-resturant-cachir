import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/keyboard/keyboard_navigation.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/toast_theme.dart';
import 'features/shifts/presentation/shift_watcher.dart';
import 'routing/app_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  runApp(const ProviderScope(child: CafePosApp()));
}

class CafePosApp extends ConsumerWidget {
  const CafePosApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final language = ref.watch(settingsProvider).language;
    final isRtl = language == 'ar';

    return MaterialApp.router(
      title: 'Café POS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      locale: Locale(language),
      routerConfig: router,
      builder: (context, child) {
        return Theme(
          data: withCenteredToasts(
            Theme.of(context),
            MediaQuery.sizeOf(context),
          ),
          child: Directionality(
            textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.f1): () =>
                    router.go('/home/pos'),
                const SingleActivator(LogicalKeyboardKey.f2): () =>
                    router.go('/home/tables'),
                const SingleActivator(LogicalKeyboardKey.f3): () =>
                    router.go('/home/orders'),
                const SingleActivator(LogicalKeyboardKey.f4): () =>
                    router.go('/home/reports'),
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  final nav = router.routerDelegate.navigatorKey.currentState;
                  if (nav != null && nav.canPop()) nav.pop();
                },
              },
              child: KeyboardNavigation(
                navigator: () =>
                    router.routerDelegate.navigatorKey.currentState,
                child: ShiftWatcher(
                  navigator: () =>
                      router.routerDelegate.navigatorKey.currentState,
                  child: Focus(autofocus: true, child: child!),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
