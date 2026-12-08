import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_colors.dart';
import 'models/transaction_model.dart';
import 'providers/sms_draft_provider.dart';
import 'providers/transaction_provider.dart';
import 'providers/wallet_provider.dart';
import 'screens/dashboard_screen.dart';
import 'screens/more_screen.dart';
import 'screens/quick_add_transaction_sheet.dart';
import 'screens/reports_screen.dart';
import 'screens/sms_capture_screen.dart';
import 'screens/sms_review_inbox_screen.dart';
import 'screens/transaction_history_screen.dart';
import 'screens/transfer_money_screen.dart';
import 'services/notification_permission_prompt.dart';
import 'services/notification_service.dart';
import 'widgets/ui_kit.dart';

final GlobalKey<ScaffoldState> mainScaffoldKey = GlobalKey<ScaffoldState>();

/// App shell: four tabs in a floating rounded bar, plus a separate round
/// "+" button that opens a short menu of ways to add money in or out.
class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => MainScaffoldState();
}

class MainScaffoldState extends State<MainScaffold> {
  /// Tab indices.
  static const int homeTab = 0;
  static const int insightsTab = 1;
  static const int timelineTab = 2;
  static const int moreTab = 3;

  /// The shown main screen, so a tapped notification can switch its tab.
  static MainScaffoldState? current;

  int _currentIndex = homeTab;

  @override
  void initState() {
    super.initState();
    current = this;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NotificationService.instance.openPending();
      NotificationPermissionPrompt.maybeAsk();
    });
  }

  @override
  void dispose() {
    if (current == this) current = null;
    super.dispose();
  }

  static final List<Widget> _screens = [
    const DashboardScreen(),
    const ReportsScreen(),
    const TransactionHistoryScreen(),
    const MoreScreen(),
  ];

  static const List<_NavItem> _navItems = [
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _NavItem(Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded,
        'Insights'),
    _NavItem(Icons.receipt_long_outlined, Icons.receipt_long_rounded,
        'Timeline'),
    _NavItem(Icons.more_horiz_rounded, Icons.more_horiz_rounded, 'More'),
  ];

  void setTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: mainScaffoldKey,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: _buildBottomBar(context),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final isDark = AppUi.isDark(context);
    final barColor = isDark ? AppColors.darkSurface : AppColors.surface;

    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(
            children: [
              // Floating pill with the four tabs.
              Expanded(
                child: Container(
                  height: 68,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(color: AppUi.border(context)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.35 : 0.08),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: List.generate(_navItems.length, (i) {
                      final item = _navItems[i];
                      final active = i == _currentIndex;
                      final color = active
                          ? (isDark ? Colors.white : AppColors.primary)
                          : AppUi.textHint(context);
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _currentIndex = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.primary
                                      .withValues(alpha: isDark ? 0.24 : 0.12)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(34),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(active ? item.activeIcon : item.icon,
                                    size: 22, color: color),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: color,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Separate round add button.
              _AddButton(onTap: () => _openAddMenu(context)),
            ],
          ),
        ),
      ),
    );
  }

  /// Short menu of ways to record money, shown over a blurred screen.
  Future<void> _openAddMenu(BuildContext context) async {
    final choice = await showGeneralDialog<_AddChoice>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, __) => const _AddMenu(),
      transitionBuilder: (ctx, anim, _, child) =>
          FadeTransition(opacity: anim, child: child),
    );
    if (choice == null || !context.mounted) return;

    final txProvider = context.read<TransactionProvider>();
    final walletProvider = context.read<WalletProvider>();
    switch (choice) {
      case _AddChoice.expense:
        await showQuickAddSheet(context, TransactionType.expense);
      case _AddChoice.income:
        await showQuickAddSheet(context, TransactionType.income);
      case _AddChoice.transfer:
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TransferMoneyScreen()),
        );
      case _AddChoice.sms:
        final pending = context.read<SmsDraftProvider>().pendingCount;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => pending > 0
                ? const SmsReviewInboxScreen()
                : const SmsCaptureScreen(),
          ),
        );
    }
    await txProvider.loadAll();
    await walletProvider.loadWallets();
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}

class _AddButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool open;
  const _AddButton({required this.onTap, this.open = false});

  @override
  Widget build(BuildContext context) {
    final isDark = AppUi.isDark(context);
    return Material(
      color: isDark ? Colors.white : AppColors.textPrimary,
      shape: const CircleBorder(),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.4),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 68,
          height: 68,
          child: Icon(
            open ? Icons.close_rounded : Icons.add_rounded,
            size: 32,
            color: isDark ? AppColors.textPrimary : Colors.white,
          ),
        ),
      ),
    );
  }
}

enum _AddChoice { expense, income, transfer, sms }

class _AddMenu extends StatelessWidget {
  const _AddMenu();

  @override
  Widget build(BuildContext context) {
    final pending = context.watch<SmsDraftProvider>().pendingCount;
    final options = <(_AddChoice, IconData, String, Color)>[
      (
        _AddChoice.sms,
        Icons.sms_rounded,
        pending > 0 ? 'From SMS ($pending)' : 'From SMS',
        AppColors.primary,
      ),
      (
        _AddChoice.transfer,
        Icons.swap_horiz_rounded,
        'Transfer',
        AppUi.textPrimary(context),
      ),
      (_AddChoice.income, Icons.south_west_rounded, 'Income', AppColors.income),
      (
        _AddChoice.expense,
        Icons.north_east_rounded,
        'Expense',
        AppColors.expense,
      ),
    ];

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final o in options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14, right: 6),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).pop(o.$1),
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            o.$3,
                            style: GoogleFonts.inter(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              shadows: const [
                                Shadow(color: Colors.black54, blurRadius: 8),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppUi.card(context),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppUi.border(context)),
                            ),
                            child: Icon(o.$2, color: o.$4, size: 26),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                // Same spot as the + button, now a close button.
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _AddButton(
                    open: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
