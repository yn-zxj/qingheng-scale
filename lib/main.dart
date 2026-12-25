import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'screens/home_shell.dart';
import 'services/app_controller.dart';
import 'services/ble_scale_service.dart';
import 'services/database_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController(
    db: DatabaseService(),
    ble: BleScaleService(),
  );
  await controller.init(startBle: true);
  runApp(QingHengApp(controller: controller));
}

class QingHengApp extends StatelessWidget {
  const QingHengApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: '轻衡',
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          themeMode: controller.themeMode,
          theme: AppTheme.build(controller.accentPreset, isDark: false),
          darkTheme: AppTheme.build(controller.accentPreset, isDark: true),
          home: HomeShell(controller: controller),
        );
      },
    );
  }
}
