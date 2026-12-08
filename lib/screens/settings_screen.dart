import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../models/transaction_model.dart';
import '../providers/sms_draft_provider.dart';
import '../services/notification_service.dart';
import '../services/sms_capture_service.dart';
import '../providers/budget_provider.dart';
import '../providers/goal_provider.dart';
import '../providers/investment_provider.dart';
import '../providers/lend_borrow_provider.dart';
import '../providers/otn_provider.dart';
import '../providers/salary_plan_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'notification_settings_screen.dart';
import 'onboarding_screen.dart';

/// App-wide choices: appearance, currency, the welcome tour, deleting data
/// and the app version. Quiet on purpose; the only colour is the theme
/// colour the user picked.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

/// Kept in step with `version:` in pubspec.yaml.
const _appVersion = '1.0.0';

class _Currency {
  final String symbol;
  final String code;
  final String name;
  const _Currency(this.symbol, this.code, this.name);
}

class _SettingsScreenState extends State<SettingsScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static const _currencies = [
    _Currency('Rs.', 'LKR', 'Sri Lankan rupee'),
    _Currency('₹', 'INR', 'Indian rupee'),
    _Currency('\$', 'USD', 'US dollar'),
    _Currency('€', 'EUR', 'Euro'),
    _Currency('£', 'GBP', 'British pound'),
    _Currency('¥', 'JPY', 'Japanese yen'),
    _Currency('AED', 'AED', 'UAE dirham'),
  ];

  static const _themeColors = <(Color, String)>[
    (Color(0xFF6C5CE7), 'Purple'),
    (Color(0xFF2196F3), 'Blue'),
    (Color(0xFF009688), 'Teal'),
    (Color(0xFF3F51B5), 'Indigo'),
    (Color(0xFFE91E63), 'Pink'),
    (Color(0xFFFF9800), 'Orange'),
    (Color(0xFFF44336), 'Red'),
    (Color(0xFF4CAF50), 'Green'),
  ];

  static _Currency _currencyFor(String symbol) => _currencies.firstWhere(
        (c) => c.symbol == symbol,
        orElse: () => _currencies.first,
      );

  static String _colorName(Color c) {
    for (final t in _themeColors) {
      if (t.$1.toARGB32() == c.toARGB32()) return t.$2;
    }
    return 'Custom';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final settings = context.watch<SettingsProvider>();
    final currency = _currencyFor(settings.currencySymbol);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        centerTitle: true,
        title: Text(
          'Settings',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 48),
        children: [
          const _GroupLabel('Appearance'),
          _Group(children: [
            _SwitchRow(
              icon: Icons.dark_mode_outlined,
              label: 'Dark Mode',
              value: settings.isDarkMode,
              onChanged: (_) => settings.toggleDarkMode(),
            ),
            _Row(
              icon: Icons.palette_outlined,
              label: 'Theme Color',
              value: _colorName(settings.themeColor),
              trailing: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: settings.themeColor,
                  shape: BoxShape.circle,
                ),
              ),
              onTap: () => _showThemeColorSheet(context, settings),
            ),
          ]),
          const _GroupLabel('General'),
          _Group(children: [
            _Row(
              icon: Icons.payments_outlined,
              label: 'Currency',
              value: '${currency.code} · ${currency.symbol}',
              onTap: () => _showCurrencySheet(context, settings),
            ),
            _Row(
              icon: Icons.notifications_none_rounded,
              label: 'Notifications',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationSettingsScreen(),
                ),
              ),
            ),
            _Row(
              icon: Icons.slideshow_outlined,
              label: 'Welcome Tour',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const OnboardingScreen(replay: true),
                ),
              ),
            ),
          ]),
          const _GroupLabel('Data'),
          _Group(children: [
            if (kDebugMode)
              _Row(
                icon: Icons.science_outlined,
                label: 'Add Demo Transactions',
                value: 'Debug builds only',
                onTap: () => _seedDemoData(context),
              ),
            _Row(
              icon: Icons.delete_outline_rounded,
              label: 'Delete All Data',
              danger: true,
              onTap: () => _showClearDataDialog(context),
            ),
          ]),
          const FormHintText(
            'Everything in Moneygrow is stored only on this phone',
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          ),
          const _GroupLabel('About'),
          _Group(children: [
            _Row(
              icon: Icons.info_outline_rounded,
              label: 'About Moneygrow',
              value: 'Version $_appVersion',
              onTap: () => _showAbout(context),
            ),
          ]),
        ],
      ),
    );
  }

  // ─── Sheets and dialogs ──────────────────────────────────────────────────

  Future<void> _showThemeColorSheet(
      BuildContext context, SettingsProvider settings) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => FormSheet(
        title: 'Theme Color',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final (color, name) in _themeColors)
                _Swatch(
                  color: color,
                  name: name,
                  selected:
                      settings.themeColor.toARGB32() == color.toARGB32(),
                  onTap: () async {
                    await settings.setThemeColor(color);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCurrencySheet(
      BuildContext context, SettingsProvider settings) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => FormSheet(
        title: 'Currency',
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final c in _currencies)
                _CurrencyOption(
                  currency: c,
                  selected: settings.currencySymbol == c.symbol,
                  onTap: () async {
                    await settings.setCurrencySymbol(c.symbol);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showClearDataDialog(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppUi.card(context),
        title: Text('Delete all your data?',
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppUi.textPrimary(context),
            )),
        content: Text(
          'This permanently deletes your transactions, accounts, budgets, '
          'goals, lends and borrows, salary plans, OT logs, investments and '
          "captured bank messages from this phone. It can't be undone.",
          style: GoogleFonts.inter(
            fontSize: 15,
            height: 1.4,
            color: AppUi.textSecondary(context),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(
                    fontSize: 15, color: AppUi.textPrimary(context))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete Everything',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.errorText(context))),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      await context.read<TransactionProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<LendBorrowProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<GoalProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<WalletProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<BudgetProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<SalaryPlanProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<OtnProvider>().clearAllData();
      if (!context.mounted) return;
      await context.read<InvestmentProvider>().clearAllData();
      if (!context.mounted) return;
      // Messages still queued by the receiver go too, then the drafts.
      await SmsCaptureService.clearPendingCaptures();
      if (!context.mounted) return;
      await context.read<SmsDraftProvider>().clearAllDrafts();
      await NotificationService.instance.replan();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('All data deleted',
                style: GoogleFonts.inter(fontSize: 14)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showAbout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppUi.card(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Moneygrow',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: AppUi.textPrimary(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Version $_appVersion',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: AppUi.textSecondary(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tracks your spending, accounts and pay. Your data stays on '
                'this phone.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  height: 1.4,
                  color: AppUi.textSecondary(context),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'Close',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _seedDemoData(BuildContext context) async {
    final provider = context.read<TransactionProvider>();
    final now = DateTime.now();

    // Helper to build a date relative to today
    DateTime d(int monthsBack, int day) {
      final m = now.month - monthsBack;
      final y = now.year + (m <= 0 ? -1 : 0);
      final month = m <= 0 ? 12 + m : m;
      final clamped = day.clamp(1, DateUtils.getDaysInMonth(y, month));
      return DateTime(y, month, clamped, 9, 0);
    }

    final seedTransactions = <TransactionModel>[
      // ── This month ──────────────────────────────────────────────────────
      TransactionModel(
          title: 'Monthly Salary',
          amount: 85000,
          type: TransactionType.income,
          category: 'Salary',
          date: d(0, 1),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Freelance Project',
          amount: 18000,
          type: TransactionType.income,
          category: 'Freelance',
          date: d(0, 5),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Grocery Shopping',
          amount: 3200,
          type: TransactionType.expense,
          category: 'Food',
          date: d(0, 3),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Electricity Bill',
          amount: 2800,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(0, 4),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Petrol',
          amount: 1500,
          type: TransactionType.expense,
          category: 'Transport',
          date: d(0, 6),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Lunch at Restaurant',
          amount: 850,
          type: TransactionType.expense,
          category: 'Food',
          date: d(0, 7),
          walletName: 'Cash'),
      TransactionModel(
          title: 'New Sneakers',
          amount: 4500,
          type: TransactionType.expense,
          category: 'Shopping',
          date: d(0, 9),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Mobile Bill',
          amount: 1200,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(0, 10),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Gym Membership',
          amount: 1800,
          type: TransactionType.expense,
          category: 'Health',
          date: d(0, 11),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Netflix',
          amount: 700,
          type: TransactionType.expense,
          category: 'Entertainment',
          date: d(0, 12),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Coffee & Snacks',
          amount: 320,
          type: TransactionType.expense,
          category: 'Food',
          date: d(0, 13),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Online Course',
          amount: 2500,
          type: TransactionType.expense,
          category: 'Education',
          date: d(0, 14),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Uber Rides',
          amount: 680,
          type: TransactionType.expense,
          category: 'Transport',
          date: d(0, 15),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Gift — Birthday',
          amount: 2000,
          type: TransactionType.income,
          category: 'Gift',
          date: d(0, 16),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Medical Checkup',
          amount: 1100,
          type: TransactionType.expense,
          category: 'Health',
          date: d(0, 17),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Dinner Out',
          amount: 1400,
          type: TransactionType.expense,
          category: 'Food',
          date: d(0, 19),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Laptop Accessories',
          amount: 3200,
          type: TransactionType.expense,
          category: 'Shopping',
          date: d(0, 20),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Internet Bill',
          amount: 1500,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(0, 21),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Savings Deposit',
          amount: 10000,
          type: TransactionType.income,
          category: 'Savings',
          date: d(0, 22),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Movie Tickets',
          amount: 900,
          type: TransactionType.expense,
          category: 'Entertainment',
          date: d(0, 23),
          walletName: 'Cash'),

      // ── Last month ──────────────────────────────────────────────────────
      TransactionModel(
          title: 'Monthly Salary',
          amount: 85000,
          type: TransactionType.income,
          category: 'Salary',
          date: d(1, 1),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Freelance — Logo Design',
          amount: 8500,
          type: TransactionType.income,
          category: 'Freelance',
          date: d(1, 8),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Supermarket Run',
          amount: 4100,
          type: TransactionType.expense,
          category: 'Food',
          date: d(1, 3),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Water Bill',
          amount: 450,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(1, 5),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Bus Pass',
          amount: 1200,
          type: TransactionType.expense,
          category: 'Transport',
          date: d(1, 6),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Pharmacy',
          amount: 760,
          type: TransactionType.expense,
          category: 'Health',
          date: d(1, 7),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Spotify Premium',
          amount: 550,
          type: TransactionType.expense,
          category: 'Entertainment',
          date: d(1, 9),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Clothing Purchase',
          amount: 5500,
          type: TransactionType.expense,
          category: 'Shopping',
          date: d(1, 11),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Lunch — Office',
          amount: 620,
          type: TransactionType.expense,
          category: 'Food',
          date: d(1, 13),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Book Purchase',
          amount: 980,
          type: TransactionType.expense,
          category: 'Education',
          date: d(1, 15),
          walletName: 'Cash'),
      TransactionModel(
          title: 'House Rent',
          amount: 25000,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(1, 2),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Investment Return',
          amount: 5200,
          type: TransactionType.income,
          category: 'Investment',
          date: d(1, 18),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Petrol Fill-up',
          amount: 2200,
          type: TransactionType.expense,
          category: 'Transport',
          date: d(1, 20),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Takeaway Dinner',
          amount: 1050,
          type: TransactionType.expense,
          category: 'Food',
          date: d(1, 22),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Apple Music',
          amount: 350,
          type: TransactionType.expense,
          category: 'Entertainment',
          date: d(1, 24),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Weekend Trip',
          amount: 8000,
          type: TransactionType.expense,
          category: 'Entertainment',
          date: d(1, 26),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Dental Visit',
          amount: 2200,
          type: TransactionType.expense,
          category: 'Health',
          date: d(1, 28),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Snacks & Coffee',
          amount: 410,
          type: TransactionType.expense,
          category: 'Food',
          date: d(1, 29),
          walletName: 'Cash'),

      // ── Two months ago ──────────────────────────────────────────────────
      TransactionModel(
          title: 'Monthly Salary',
          amount: 80000,
          type: TransactionType.income,
          category: 'Salary',
          date: d(2, 1),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Side Project Payment',
          amount: 12000,
          type: TransactionType.income,
          category: 'Freelance',
          date: d(2, 10),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Grocery — Bulk Buy',
          amount: 5500,
          type: TransactionType.expense,
          category: 'Food',
          date: d(2, 4),
          walletName: 'Cash'),
      TransactionModel(
          title: 'House Rent',
          amount: 25000,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(2, 2),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Electricity Bill',
          amount: 3100,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(2, 5),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Eye Doctor',
          amount: 1500,
          type: TransactionType.expense,
          category: 'Health',
          date: d(2, 7),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Cab Rides',
          amount: 890,
          type: TransactionType.expense,
          category: 'Transport',
          date: d(2, 9),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Udemy Course',
          amount: 1800,
          type: TransactionType.expense,
          category: 'Education',
          date: d(2, 12),
          walletName: 'Bank'),
      TransactionModel(
          title: 'New Headphones',
          amount: 6500,
          type: TransactionType.expense,
          category: 'Shopping',
          date: d(2, 14),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Restaurant — Date Night',
          amount: 3200,
          type: TransactionType.expense,
          category: 'Food',
          date: d(2, 16),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Mobile Bill',
          amount: 1200,
          type: TransactionType.expense,
          category: 'Bills',
          date: d(2, 18),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Gaming Purchase',
          amount: 2800,
          type: TransactionType.expense,
          category: 'Entertainment',
          date: d(2, 20),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Gift Received',
          amount: 3000,
          type: TransactionType.income,
          category: 'Gift',
          date: d(2, 21),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Petrol',
          amount: 1800,
          type: TransactionType.expense,
          category: 'Transport',
          date: d(2, 23),
          walletName: 'Cash'),
      TransactionModel(
          title: 'Savings Deposit',
          amount: 8000,
          type: TransactionType.income,
          category: 'Savings',
          date: d(2, 25),
          walletName: 'Bank'),
      TransactionModel(
          title: 'Stationery',
          amount: 480,
          type: TransactionType.expense,
          category: 'Shopping',
          date: d(2, 27),
          walletName: 'Cash'),
    ];

    // Show loading indicator
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2),
            ),
            const SizedBox(width: 14),
            Text('Adding demo transactions…',
                style: GoogleFonts.inter(fontSize: 14)),
          ],
        ),
        duration: const Duration(seconds: 10),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    try {
      for (final tx in seedTransactions) {
        await provider.addTransaction(tx);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Text(
                'Added ${seedTransactions.length} demo transactions',
                style: GoogleFonts.inter(fontSize: 14),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Couldn't add the demo transactions. $e",
              style: GoogleFonts.inter(fontSize: 14)),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }
}

// ─── Pieces ──────────────────────────────────────────────────────────────────

class _GroupLabel extends StatelessWidget {
  final String text;
  const _GroupLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppUi.textSecondary(context),
        ),
      ),
    );
  }
}

/// One card of rows separated by hairlines that start at the label column.
class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppUi.cardDecoration(context),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 56,
                color: AppUi.border(context),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _RowFrame extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Widget body;
  final Widget? end;

  const _RowFrame({
    required this.icon,
    required this.iconColor,
    required this.body,
    this.end,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          children: [
            SizedBox(width: 24, child: Icon(icon, size: 22, color: iconColor)),
            const SizedBox(width: 16),
            Expanded(child: body),
            if (end != null) end!,
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final Widget? trailing;
  final bool danger;
  final VoidCallback onTap;

  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
    this.trailing,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        danger ? AppUi.errorText(context) : AppUi.textPrimary(context);
    return Semantics(
      button: true,
      label: value == null ? label : '$label, $value',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: _RowFrame(
          icon: icon,
          iconColor: danger ? color : AppUi.textSecondary(context),
          body: Text(label,
              style: GoogleFonts.inter(fontSize: 16, color: color)),
          end: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
              if (value != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        fontSize: 15, color: AppUi.textSecondary(context)),
                  ),
                ),
              if (!danger) ...[
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded,
                    size: 20, color: AppUi.textHint(context)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: _RowFrame(
          icon: icon,
          iconColor: AppUi.textSecondary(context),
          body: Text(label,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context))),
          end: Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  const _Swatch({
    required this.color,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? AppUi.textPrimary(context)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Container(
                decoration:
                    BoxDecoration(color: color, shape: BoxShape.circle),
                child: selected
                    ? const Icon(Icons.check_rounded,
                        color: Colors.white, size: 22)
                    : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected
                    ? AppUi.textPrimary(context)
                    : AppUi.textSecondary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurrencyOption extends StatelessWidget {
  final _Currency currency;
  final bool selected;
  final VoidCallback onTap;

  const _CurrencyOption({
    required this.currency,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppUi.raised(context),
                  shape: BoxShape.circle,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(currency.symbol,
                        style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context))),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(currency.name,
                        style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppUi.textPrimary(context))),
                    const SizedBox(height: 2),
                    Text(currency.code,
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppUi.textSecondary(context))),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_rounded, color: AppUi.textPrimary(context)),
            ],
          ),
        ),
      ),
    );
  }
}
