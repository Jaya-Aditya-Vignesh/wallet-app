import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants.dart';
import 'core/theme.dart';
import 'providers/app_providers.dart';
import 'ui/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await initializeAppServices();

  runApp(
    ProviderScope(
      overrides: [
        appServicesProvider.overrideWithValue(services),
      ],
      child: const WalletCloneApp(),
    ),
  );
}

class WalletCloneApp extends ConsumerWidget {
  const WalletCloneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeSettings = ref.watch(themeSettingsProvider);

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(palette: themeSettings.palette),
      darkTheme: AppTheme.dark(palette: themeSettings.palette),
      themeMode: themeSettings.mode,
      home: const AppShell(),
    );
  }
}
