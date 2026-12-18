import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/database/isar_manager.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Hibrit yöneticimizi oluşturup başlatıyoruz (Çökse bile RAM'e geçer)
  final isarManager = IsarManager();
  await isarManager.init();

  runApp(
    ProviderScope(
      overrides: [
        // 2. Uygulamanın her yerinden ulaşılabilmesi için sisteme veriyoruz
        isarProvider.overrideWithValue(isarManager),
      ],
      child: const EYSApp(),
    ),
  );
}

class EYSApp extends ConsumerWidget {
  const EYSApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'EduPulse',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
