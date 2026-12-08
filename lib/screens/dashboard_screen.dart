import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../main_scaffold.dart';
import '../models/category_model.dart';
import '../models/sms_draft_model.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../services/balance_rules.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/sms_draft_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/sms_message_card.dart';
import '../widgets/ui_kit.dart';
import 'budgets_screen.dart';
import 'budget_setup_screen.dart';
import 'sms_review_inbox_screen.dart';
import 'wallet_detail_screen.dart';
import 'wallets_screen.dart';

/// Home: one calm column of sections — greeting, today's spending, accounts,
/// this month, budget and recent transactions.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TransactionProvider>().loadAll();
      // Non-blocking: drain any SMS captured since the last session so the
      // dashboard shows up-to-date pending drafts immediately.
      final sms = context.read<SmsDraftProvider>();
      if (sms.enabled) sms.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Consumer<TransactionProvider>(
          builder: (context, provider, _) {
            if (provider.isLoading && provider.allTransactions.isEmpty) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }
            final summary = provider.summary;
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                await provider.loadAll();
                if (context.mounted) {
                  await context.read<WalletProvider>().loadWallets();
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  const _HomeHeader(),
                  const SizedBox(height: 16),
                  _TodayCard(summary: summary),
                  // Pending SMS drafts — only when there are some.
                  const _SmsDraftsBannerCard(),
                  const _AccountsSection(),
                  SectionHeader('This month'),
                  _MonthTiles(summary: summary),
                  const SectionHeader('Budget'),
                  _BudgetCard(summary: summary),
                  _RecentTransactionsSection(
                    transactions: provider.recentTransactions,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('EEEE, d MMMM').format(DateTime.now()),
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppUi.textSecondary(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _greeting(),
                style: GoogleFonts.inter(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: AppUi.textPrimary(context),
                ),
              ),
            ],
          ),
        ),
        // Hide / show amounts.
        _RoundIconButton(
          icon: settings.balanceVisible
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          onTap: () {
            HapticFeedback.selectionClick();
            context.read<SettingsProvider>().toggleBalanceVisibility();
          },
        ),
      ],
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppUi.card(context),
      shape: CircleBorder(side: BorderSide(color: AppUi.border(context))),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(icon, size: 21, color: AppUi.textPrimary(context)),
        ),
      ),
    );
  }
}

/// Formats an amount, or dots when the user has hidden amounts.
String _money(BuildContext context, double v, {bool sign = false}) {
  final s = context.watch<SettingsProvider>();
  if (!s.balanceVisible) return '${s.currencySymbol} ••••';
  return sign
      ? CurrencyFormatter.formatWithSign(v, symbol: s.currencySymbol)
      : CurrencyFormatter.format(v, symbol: s.currencySymbol);
}

// ─── Today card ───────────────────────────────────────────────────────────────

class _TodayCard extends StatelessWidget {
  final DashboardSummary summary;
  const _TodayCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(AppColors.cardRadius + 4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Spent today',
            style: GoogleFonts.inter(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _money(context, summary.todaySpending),
              style: GoogleFonts.inter(
                fontSize: 38,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined,
                  size: 18, color: Colors.white.withValues(alpha: 0.7)),
              const SizedBox(width: 8),
              Text(
                'Total balance',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              Text(
                // What the accounts hold, the same total as Accounts.
                _money(context, context.watch<WalletProvider>().totalBalance),
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Accounts carousel ────────────────────────────────────────────────────────

class _AccountsSection extends StatelessWidget {
  const _AccountsSection();

  @override
  Widget build(BuildContext context) {
    final wallets = context
        .watch<WalletProvider>()
        .wallets
        .where((w) => w.includeInTotal)
        .toList();
    if (wallets.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Accounts',
          trailing: _SeeAll(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WalletsScreen()),
            ),
          ),
        ),
        SizedBox(
          // Tall enough for the name row and balance at larger font sizes.
          height: 150 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: wallets.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _AccountCard(
              wallet: wallets[i],
              // Show most of one card and a hint of the next.
              width: wallets.length == 1
                  ? MediaQuery.of(context).size.width - 40
                  : MediaQuery.of(context).size.width * 0.72,
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  final WalletModel wallet;
  final double width;
  const _AccountCard({required this.wallet, required this.width});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
              builder: (_) => WalletDetailScreen(wallet: wallet)),
        ),
        child: Container(
          width: width,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  IconTile(icon: wallet.icon, color: wallet.color, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          wallet.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context),
                          ),
                        ),
                        Text(
                          wallet.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: AppUi.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: AppUi.textHint(context)),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _money(context, wallet.balance),
                  style: GoogleFonts.inter(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: AppUi.textPrimary(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeeAll extends StatelessWidget {
  final VoidCallback onTap;
  const _SeeAll({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        'See all',
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

// ─── This month ───────────────────────────────────────────────────────────────

class _MonthTiles extends StatelessWidget {
  final DashboardSummary summary;
  const _MonthTiles({required this.summary});

  @override
  Widget build(BuildContext context) {
    Widget tile(String label, double v, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: AppUi.cardDecoration(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: AppUi.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _money(context, v),
                    style: GoogleFonts.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile('Income', summary.monthlyIncome, AppColors.income),
        const SizedBox(width: 12),
        tile('Expenses', summary.monthlyExpenses, AppColors.expense),
      ],
    );
  }
}

// ─── Budget card ──────────────────────────────────────────────────────────────

class _BudgetCard extends StatelessWidget {
  final DashboardSummary summary;
  const _BudgetCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen));

    if (!summary.hasBudget) {
      // Empty state: invite the user to set one up.
      return Material(
        color: AppUi.card(context),
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppColors.cardRadius),
          onTap: () => open(const BudgetSetupScreen()),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppColors.cardRadius),
              border: Border.all(color: AppUi.border(context)),
            ),
            child: Row(
              children: [
                IconTile(
                    icon: Icons.savings_rounded,
                    color: AppColors.spending,
                    size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Set up a budget',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Track your spending and stay on top.',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: AppUi.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    color: AppUi.textHint(context)),
              ],
            ),
          ),
        ),
      );
    }

    final pct = (summary.budgetSpent / summary.budgetLimit).clamp(0.0, 1.0);
    final over = summary.budgetSpent > summary.budgetLimit;
    final barColor = over
        ? AppColors.expense
        : pct >= 0.8
            ? AppColors.spending
            : AppColors.primary;

    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: () => open(const BudgetsScreen()),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      over
                          ? '${_money(context, summary.budgetSpent - summary.budgetLimit)} over budget'
                          : '${_money(context, summary.budgetLimit - summary.budgetSpent)} left',
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: over
                            ? AppColors.expense
                            : AppUi.textPrimary(context),
                      ),
                    ),
                  ),
                  Text(
                    '${(summary.budgetSpent / summary.budgetLimit * 100).floor()}%',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textSecondary(context),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: AppUi.textHint(context)),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 8,
                  backgroundColor: AppUi.raised(context),
                  valueColor: AlwaysStoppedAnimation(barColor),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${_money(context, summary.budgetSpent)} of ${_money(context, summary.budgetLimit)} spent this month',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppUi.textSecondary(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Recent Transactions ──────────────────────────────────────────────────────

class _RecentTransactionsSection extends StatelessWidget {
  final List<TransactionModel> transactions;
  const _RecentTransactionsSection({required this.transactions});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Recent transactions',
          trailing: _SeeAll(
            onTap: () => context
                .findAncestorStateOfType<MainScaffoldState>()
                ?.setTab(MainScaffoldState.timelineTab),
          ),
        ),
        if (transactions.isEmpty)
          const _EmptyTransactions()
        else
          Container(
            decoration: AppUi.cardDecoration(context),
            child: Column(
              children: [
                for (var i = 0; i < transactions.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 74,
                      endIndent: 18,
                      color: AppUi.border(context),
                    ),
                  _TransactionTile(transaction: transactions[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        children: [
          Icon(Icons.receipt_long_outlined,
              size: 40, color: AppUi.textHint(context)),
          const SizedBox(height: 12),
          Text(
            'No transactions yet',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppUi.textPrimary(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap + to add your first income or expense.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppUi.textSecondary(context),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  const _TransactionTile({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final categoryProvider = context.watch<CategoryProvider>();
    final type =
        transaction.isIncome ? CategoryType.income : CategoryType.expense;
    final category = categoryProvider.findByName(transaction.category, type) ??
        (type == CategoryType.income
            ? AppCategory.defaultIncomeCategories.last
            : AppCategory.defaultExpenseCategories.last);
    final isIncome = transaction.isIncome;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          IconTile(icon: category.icon, color: category.color, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  transaction.walletName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppUi.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _money(context, transaction.amount),
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isIncome ? AppColors.income : AppColors.expense,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  CurrencyFormatter.relativeDate(transaction.date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppUi.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── SMS Drafts Banner Card ────────────────────────────────────────────────────
//
// Shows on the dashboard whenever there are pending SMS-captured drafts.
// Expands inline to show up to 3 mini tiles; tapping a tile opens the full
// edit sheet without leaving the dashboard. "View All" navigates to the
// full SmsReviewInboxScreen.

class _SmsDraftsBannerCard extends StatefulWidget {
  const _SmsDraftsBannerCard();

  @override
  State<_SmsDraftsBannerCard> createState() => _SmsDraftsBannerCardState();
}

class _SmsDraftsBannerCardState extends State<_SmsDraftsBannerCard> {
  bool _expanded = true;

  void _toggleExpand() => setState(() => _expanded = !_expanded);

  void _openEditSheet(BuildContext context, SmsDraftModel draft) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _DashboardDraftEditSheet(draft: draft),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final smsProvider = context.watch<SmsDraftProvider>();
    final pending = smsProvider.pendingDrafts;

    // Banner visible whenever there are pending drafts (even if capture was
    // just toggled off — drafts already captured should still be reviewable).
    if (pending.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkSurface : Colors.white;
    final borderColor = isDark ? AppColors.darkDivider : Colors.grey.shade200;
    // Real payments first; possible promotions wait in the inbox.
    final previewDrafts = [
      ...pending.where((d) => SmsDraftProvider.doubtOf(d) == null),
      ...pending.where((d) => SmsDraftProvider.doubtOf(d) != null),
    ].take(3).toList();

    return Column(
      children: [
        const SizedBox(height: 16),
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Header row ────────────────────────────────────────────────
                  InkWell(
                    onTap: _toggleExpand,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                      bottom: Radius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          // Badge icon with count overlay
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(Icons.sms_rounded,
                                    color: AppColors.primary, size: 20),
                              ),
                              Positioned(
                                right: -4,
                                top: -4,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: AppColors.expense,
                                    shape: BoxShape.circle,
                                    border:
                                        Border.all(color: cardColor, width: 2),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${pending.length > 9 ? '9+' : pending.length}',
                                    style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${pending.length} Pending Transaction${pending.length == 1 ? '' : 's'}',
                                  style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.color),
                                ),
                                Text(
                                  'Tap to review & save',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedRotation(
                            turns: _expanded ? 0.5 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Icon(Icons.keyboard_arrow_down_rounded,
                                size: 22,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.color),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── Expandable draft list ─────────────────────────────────────
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 250),
                    firstCurve: Curves.easeOut,
                    secondCurve: Curves.easeIn,
                    crossFadeState: _expanded
                        ? CrossFadeState.showFirst
                        : CrossFadeState.showSecond,
                    firstChild: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Divider(height: 1, thickness: 1, color: borderColor),
                        ...previewDrafts.map((draft) => _MiniDraftTile(
                              draft: draft,
                              onTap: () => _openEditSheet(context, draft),
                            )),
                        if (pending.length > 3)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                            child: Text(
                              '+ ${pending.length - 3} more drafts',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.color,
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          child: SizedBox(
                            width: double.infinity,
                            height: 42,
                            child: ElevatedButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const SmsReviewInboxScreen(),
                                ),
                              ),
                              icon: const Icon(Icons.inbox_rounded, size: 18),
                              label: Text('View All ${pending.length} Drafts',
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                // The theme's tall padding would clip the
                                // label inside this 42-high button.
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(21)),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    secondChild: const SizedBox.shrink(),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(width: 4, color: AppColors.primary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Mini Draft Tile ──────────────────────────────────────────────────────────

class _MiniDraftTile extends StatelessWidget {
  final SmsDraftModel draft;
  final VoidCallback onTap;
  const _MiniDraftTile({required this.draft, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isIncome = draft.txType == TransactionType.income;
    final isWithdrawal = draft.isWithdrawal;
    final accent = isIncome
        ? AppColors.income
        : isWithdrawal
            ? AppColors.primary
            : AppColors.expense;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkDivider : Colors.grey.shade100;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: borderColor, width: 1)),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                isWithdrawal
                    ? Icons.swap_horiz_rounded
                    : isIncome
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                color: accent,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    draft.title.isEmpty ? draft.bank : draft.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${draft.bank} · ${draft.category}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      isWithdrawal
                          ? CurrencyFormatter.format(draft.amount,
                              symbol: symbol)
                          : CurrencyFormatter.formatWithSign(
                              isIncome ? draft.amount : -draft.amount,
                              symbol: symbol,
                            ),
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: accent),
                    ),
                  ),
                  Text(
                    draft.transactionDate == null
                        ? 'Unknown date'
                        : CurrencyFormatter.shortDate(draft.transactionDate!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }
}

// ─── Dashboard Inline Draft Edit Sheet ───────────────────────────────────────

class _DashboardDraftEditSheet extends StatefulWidget {
  final SmsDraftModel draft;
  const _DashboardDraftEditSheet({required this.draft});

  @override
  State<_DashboardDraftEditSheet> createState() =>
      _DashboardDraftEditSheetState();
}

class _DashboardDraftEditSheetState extends State<_DashboardDraftEditSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late TransactionType _type;
  late DraftKind _kind;
  late String _category;
  late String _wallet;
  late DateTime? _date;
  int? _fromWalletId;
  int? _toWalletId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.draft.title);
    _amountCtrl =
        TextEditingController(text: widget.draft.amount.toStringAsFixed(2));
    _type = widget.draft.txType;
    _kind = widget.draft.kind;
    _category = widget.draft.category;
    _wallet = widget.draft.walletName;
    _date = widget.draft.transactionDate;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  List<String> _categoryOptions() {
    const incomeNames = ['Salary', 'Freelance', 'Investment', 'Gift', 'Other'];
    const expenseNames = [
      'Food',
      'Transport',
      'Bills',
      'Health',
      'Education',
      'Entertainment',
      'Shopping',
      'Other',
    ];
    final names = _type == TransactionType.income
        ? List<String>.from(incomeNames)
        : List<String>.from(expenseNames);
    if (!names.contains(_category)) names.add(_category);
    return names;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (picked != null) setState(() => _date = picked);
  }

  WalletModel? _walletById(List<WalletModel> wallets, int? id) {
    if (id == null) return null;
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Enter a valid amount.',
            style: GoogleFonts.inter(fontSize: 13)),
        backgroundColor: AppColors.expense,
      ));
      return;
    }
    setState(() => _saving = true);

    final smsProvider = context.read<SmsDraftProvider>();
    final txProvider = context.read<TransactionProvider>();
    final walletProvider = context.read<WalletProvider>();
    final updated = widget.draft.copyWith(
      title: _titleCtrl.text.trim().isEmpty
          ? widget.draft.bank
          : _titleCtrl.text.trim(),
      amount: amount,
      txType: _type,
      kind: _kind,
      category: _category,
      walletName: _kind == DraftKind.withdrawal ? null : _wallet,
      transactionDate: _date,
    );

    if (_kind == DraftKind.withdrawal) {
      final wallets = walletProvider.wallets;
      final from = _walletById(wallets, _fromWalletId) ??
          SmsDraftProvider.bestBankWallet(wallets, widget.draft.bank,
              last4: widget.draft.accountLast4);
      final to = _walletById(wallets, _toWalletId) ??
          SmsDraftProvider.bestCashWallet(wallets);
      if (from == null || to == null || from.id == to.id) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(from == null || to == null
              ? 'Add the bank and cash wallets first.'
              : 'Choose two different wallets.'),
          backgroundColor: AppColors.expense,
        ));
        return;
      }
      await walletProvider.transferBetweenWallets(
        fromId: from.id!,
        toId: to.id!,
        adjustFrom:
            !BalanceRules.alreadyCounted(from, _date ?? DateTime.now()),
        amount: amount,
        date: _date ?? DateTime.now(),
        note: SmsDraftProvider.describe(updated),
        smsBody: SmsDraftProvider.messageText(updated),
      );
      await smsProvider.markSaved(widget.draft.id!);
    } else {
      await txProvider.addTransaction(smsProvider.toTransaction(updated));
      await smsProvider.markSaved(widget.draft.id!);
    }
    // Refresh the transactions list so the Recent Transactions section updates.
    if (mounted) txProvider.loadAll();
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _dismiss() async {
    await context.read<SmsDraftProvider>().dismissDraft(widget.draft.id!);
    if (mounted) Navigator.pop(context);
  }

  InputDecoration _inputDec(String hint, Color borderColor, bool isDark) =>
      InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(fontSize: 13),
        isDense: true,
        filled: true,
        fillColor: isDark ? AppColors.darkSurface : Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final borderColor = isDark ? AppColors.darkDivider : Colors.grey.shade200;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final wallets = context.watch<WalletProvider>().wallets;
    final walletNamesRaw = wallets.map((w) => w.name).toList();
    if (!walletNamesRaw.contains(_wallet)) walletNamesRaw.add(_wallet);
    final walletNames = walletNamesRaw.toSet().toList(); // deduplicate
    final isWithdrawal = _kind == DraftKind.withdrawal;
    final fromWallet = _walletById(wallets, _fromWalletId) ??
        SmsDraftProvider.bestBankWallet(wallets, widget.draft.bank,
              last4: widget.draft.accountLast4);
    final toWallet = _walletById(wallets, _toWalletId) ??
        SmsDraftProvider.bestCashWallet(wallets);

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),

                // Header
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Review SMS Draft',
                              style: GoogleFonts.inter(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.textPrimary,
                              )),
                          Text(
                            'From ${widget.draft.bank} · ${widget.draft.transactionDate == null ? 'Unknown date' : CurrencyFormatter.shortDate(widget.draft.transactionDate!)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color:
                                  Theme.of(context).textTheme.bodySmall?.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),

                // Captured bank SMS (original content)
                const SizedBox(height: 10),
                SmsMessageCard(draft: widget.draft),
                const SizedBox(height: 14),

                // Amount display
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${isWithdrawal ? '' : _type == TransactionType.income ? '+' : '-'}'
                      '${CurrencyFormatter.format(double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? widget.draft.amount, symbol: symbol)}',
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: _kind == DraftKind.income
                            ? AppColors.income
                            : _kind == DraftKind.withdrawal
                                ? AppColors.primary
                                : AppColors.expense,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),

                // Kind selector
                _DashboardKindSelector(
                  kind: _kind,
                  onChange: (k) => setState(() {
                    _kind = k;
                    _type = k == DraftKind.income
                        ? TransactionType.income
                        : TransactionType.expense;
                    if (k == DraftKind.withdrawal) {
                      _category = 'Other';
                    } else if (!_categoryOptions().contains(_category)) {
                      _category = 'Other';
                    }
                  }),
                ),
                const SizedBox(height: 14),

                // Title
                Text('Title',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: _titleCtrl,
                  style: GoogleFonts.inter(fontSize: 14),
                  decoration:
                      _inputDec('Merchant / description', borderColor, isDark),
                ),
                const SizedBox(height: 14),

                // Amount (editable)
                Text('Amount',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))
                  ],
                  style: GoogleFonts.inter(fontSize: 14),
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDec('$symbol 0.00', borderColor, isDark)
                      .copyWith(prefixText: '$symbol  '),
                ),
                const SizedBox(height: 14),

                // Category chips
                if (!isWithdrawal) ...[
                  Text('Category',
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _categoryOptions()
                        .map((c) => GestureDetector(
                              onTap: () => setState(() => _category = c),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: c == _category
                                      ? AppColors.primary
                                          .withValues(alpha: 0.12)
                                      : isDark
                                          ? AppColors.darkSurface2
                                          : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: c == _category
                                        ? AppColors.primary
                                            .withValues(alpha: 0.5)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  c,
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: c == _category
                                        ? AppColors.primary
                                        : Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.color,
                                  ),
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                ],

                // Wallet / transfer pickers
                if (isWithdrawal) ...[
                  Text('From wallet (${widget.draft.bank})',
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    value: fromWallet?.id,
                    isExpanded: true,
                    decoration: _inputDec('Bank wallet', borderColor, isDark),
                    style: GoogleFonts.inter(fontSize: 14),
                    items: wallets
                        .map((w) =>
                            DropdownMenuItem(value: w.id, child: Text(w.name)))
                        .toList(),
                    onChanged: (v) => setState(() => _fromWalletId = v),
                  ),
                  const SizedBox(height: 14),
                  Text('To wallet (Cash)',
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    value: toWallet?.id,
                    isExpanded: true,
                    decoration: _inputDec('Cash wallet', borderColor, isDark),
                    style: GoogleFonts.inter(fontSize: 14),
                    items: wallets
                        .map((w) =>
                            DropdownMenuItem(value: w.id, child: Text(w.name)))
                        .toList(),
                    onChanged: (v) => setState(() => _toWalletId = v),
                  ),
                  const SizedBox(height: 14),
                ] else ...[
                  Text('Wallet',
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: walletNames.contains(_wallet)
                        ? _wallet
                        : walletNames.firstOrNull,
                    isExpanded: true,
                    decoration: _inputDec('Wallet', borderColor, isDark),
                    style: GoogleFonts.inter(fontSize: 14),
                    items: walletNames
                        .map((w) => DropdownMenuItem(value: w, child: Text(w)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _wallet = v);
                    },
                  ),
                  const SizedBox(height: 14),
                ],

                // Date picker
                Text('Date',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded,
                            size: 16, color: AppColors.textSecondary),
                        const SizedBox(width: 10),
                        Text(
                          _date == null
                              ? 'Now'
                              : CurrencyFormatter.shortDate(_date!),
                          style: GoogleFonts.inter(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Save / Dismiss
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton(
                          onPressed: _saving ? null : _dismiss,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.expense,
                            side: const BorderSide(color: AppColors.expense),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Dismiss',
                                maxLines: 1,
                                softWrap: false,
                                style: GoogleFonts.inter(
                                    fontSize: 15, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2))
                              : FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Save Transaction',
                                      maxLines: 1,
                                      softWrap: false,
                                      style: GoogleFonts.inter(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600)),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Dashboard Kind Selector ──────────────────────────────────────────────────

class _DashboardKindSelector extends StatelessWidget {
  final DraftKind kind;
  final ValueChanged<DraftKind> onChange;
  const _DashboardKindSelector({required this.kind, required this.onChange});

  @override
  Widget build(BuildContext context) {
    Widget option(DraftKind k, String label, IconData icon, Color color) {
      final selected = kind == k;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChange(k),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color:
                  selected ? color.withValues(alpha: 0.14) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? color.withValues(alpha: 0.5)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? color
                              : Theme.of(context).textTheme.bodySmall?.color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          option(DraftKind.expense, 'Expense', Icons.arrow_upward_rounded,
              AppColors.expense),
          const SizedBox(width: 4),
          option(DraftKind.withdrawal, 'Withdraw', Icons.swap_horiz_rounded,
              AppColors.primary),
          const SizedBox(width: 4),
          option(DraftKind.income, 'Income', Icons.arrow_downward_rounded,
              AppColors.income),
        ],
      ),
    );
  }
}
