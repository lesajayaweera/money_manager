import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/constants/preference_keys.dart';
import 'core/constants/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'main_scaffold.dart';
import 'providers/budget_provider.dart';
import 'providers/category_provider.dart';
import 'providers/goal_provider.dart';
import 'providers/investment_provider.dart';
import 'providers/lend_borrow_provider.dart';
import 'providers/notification_settings_provider.dart';
import 'providers/otn_provider.dart';
import 'providers/salary_plan_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sms_draft_provider.dart';
import 'providers/transaction_provider.dart';
import 'providers/wallet_provider.dart';
import 'screens/onboarding_screen.dart';
import 'services/budget_alert_service.dart';
import 'services/database_service.dart';
import 'services/notification_lifecycle_host.dart';
import 'services/notification_router.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await DatabaseService.instance.initialize();

  // Local reminders; a tapped one opens its screen.
  NotificationRouter.install();
  await NotificationService.instance.init();

  final prefs = await SharedPreferences.getInstance();

  final hasShownInitialSplash =
      prefs.getBool(PreferenceKeys.hasShownInitialSplash) ?? false;

  runApp(
    MoneyManagerApp(
      showInitialSplash: !hasShownInitialSplash,
    ),
  );
}

class MoneyManagerApp extends StatelessWidget {
  final bool showInitialSplash;

  const MoneyManagerApp({
    super.key,
    required this.showInitialSplash,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => SettingsProvider()..loadSettings(),
        ),
        ChangeNotifierProvider(
          create: (_) => TransactionProvider()..loadAll(),
        ),
        ChangeNotifierProvider(
          create: (_) => GoalProvider()..loadGoals(),
        ),
        ChangeNotifierProvider(
          create: (_) => LendBorrowProvider()..loadEntries(),
        ),
        ChangeNotifierProvider(
          create: (context) => CategoryProvider()
            // A renamed category also renames it on saved transactions
            // and budget lines; reload those so screens show the new name.
            ..onCategoryRenamed = (() {
              context.read<TransactionProvider>().loadAll();
              context.read<BudgetProvider>().loadBudgets();
            })
            ..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => WalletProvider()..loadWallets(),
        ),
        ChangeNotifierProvider(
          create: (_) => BudgetProvider()..loadBudgets(),
        ),
        ChangeNotifierProvider(
          create: (_) => SalaryPlanProvider()..loadPlans(),
        ),
        ChangeNotifierProvider(
          create: (_) => OtnProvider()..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => InvestmentProvider()..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => NotificationSettingsProvider()..load(),
        ),
        ChangeNotifierProvider(
          create: (context) => SmsDraftProvider()
            // New or updated bank accounts from SMS show up in Accounts.
            ..onAccountsChanged =
                (() => context.read<WalletProvider>().loadWallets())
            ..load(),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) {
          final isDark = settings.isDarkMode;

          // Sync the dynamic palette before building themes
          AppColors.setSeedColor(settings.themeColor);

          final overlayStyle = SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor:
                isDark ? const Color(0xFF1C1C2E) : Colors.white,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
          );

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              scaffoldMessengerKey: rootMessengerKey,
              // Keeps reminders planned as the app opens and closes.
              builder: (context, child) =>
                  NotificationLifecycleHost(child: child ?? const SizedBox()),
              title: 'Money Manager',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
              home: showInitialSplash
                  ? const OnboardingScreen()
                  : const MainScaffold(),
              routes: {
                '/main': (_) => const MainScaffold(),
              },
            ),
          );
        },
      ),
    );
  }
}
