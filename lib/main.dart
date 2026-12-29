import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api/api_client.dart';
import 'data/auth_repository.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'screens/setup_screen.dart';
import 'theme/app_colors.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Status bar transparan dengan ikon gelap + navigation bar krem di semua
  // layar, senada dengan latar khas FinFamily.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  final api = ApiClient.instance;
  await api.init();
  api.onUnauthorized = () async {
    await AuthRepository.instance.clearSession();
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  };
  final user = await AuthRepository.instance.restoreSession();
  runApp(FinFamilyApp(
    home: user == null
        ? const LoginScreen()
        : user.setupDone
            ? const MainShell()
            : const SetupScreen(),
  ));
}

class FinFamilyApp extends StatelessWidget {
  const FinFamilyApp({super.key, this.home = const LoginScreen()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FinFamily',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'PlusJakartaSans',
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary)
            .copyWith(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              surface: AppColors.card,
            ),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: AppColors.primary,
          selectionColor: AppColors.primary.withValues(alpha: 0.20),
          selectionHandleColor: AppColors.primary,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: AppColors.ink,
          behavior: SnackBarBehavior.floating,
          contentTextStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 13,
            color: Colors.white,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      navigatorKey: navigatorKey,
      home: home,
    );
  }
}
