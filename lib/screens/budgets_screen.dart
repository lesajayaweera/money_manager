import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/budget_model.dart';
import '../models/category_model.dart';
import '../providers/budget_provider.dart';
import '../providers/category_provider.dart';
import '../providers/salary_plan_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../widgets/ui_kit.dart';
import 'budget_category_detail_screen.dart';
import 'budget_setup_screen.dart';
import 'monthly_plan_screen.dart';

/// My Budgets: one month at a time. Empty months invite you to create a
/// budget; otherwise an overview and one card per category limit.
class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  late VoidCallback _txListener;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<BudgetProvider>().loadBudgets();
      // Keep spending figures current as transactions change.
      _txListener = () {
        if (mounted) context.read<BudgetProvider>().refreshSpending();
      };
      context.read<TransactionProvider>().addListener(_txListener);
      _listening = true;
    });
  }

  @override
  void dispose() {
    if (_listening) {
      try {
        context.read<TransactionProvider>().removeListener(_txListener);
      } catch (_) {}
    }
    super.dispose();
  }

  void _shiftMonth(int delta) {
    final bp = context.read<BudgetProvider>();
    final m = bp.selectedMonth;
    bp.setSelectedMonth(DateTime(m.year, m.month + delta, 1));
  }

  Future<void> _openSetup() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BudgetSetupScreen()),
    );
    if (mounted) await context.read<BudgetProvider>().loadBudgets();
  }

  void _openPlanner() => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MonthlyPlanScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final bp = context.watch<BudgetProvider>();
    final budget = bp.currentBudget;
    final month = bp.selectedMonth;
    final last = DateTime(month.year, month.month + 1, 0);
    final hasPlan = context
            .watch<SalaryPlanProvider>()
            .planForMonth(month.year, month.month) !=
        null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: Navigator.of(context).canPop()
            ? IconButton(
                style: AppUi.roundIconStyle(context),
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
        title: const Text('My Budgets'),
        actions: [
          if (budget != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                style: AppUi.roundIconStyle(context),
                icon: const Icon(Icons.edit_rounded, size: 20),
                tooltip: 'Edit budget',
                onPressed: _openSetup,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Month range with arrows.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _shiftMonth(-1),
                  icon: Icon(Icons.chevron_left_rounded,
                      color: AppUi.textPrimary(context)),
                ),
                Expanded(
                  child: Text(
                    '${DateFormat('d MMM').format(month)} – ${DateFormat('d MMM yyyy').format(last)}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _shiftMonth(1),
                  icon: Icon(Icons.chevron_right_rounded,
                      color: AppUi.textPrimary(context)),
                ),
              ],
            ),
          ),
          Expanded(
            child: bp.isLoading
                ? Center(
                    child: CircularProgressIndicator(color: AppColors.primary))
                : budget == null
                    ? _EmptyBudget(
                        onCreate: _openSetup,
                        onPlan: _openPlanner,
                        hasPlan: hasPlan,
                      )
                    : _BudgetOverview(
                        budget: budget,
                        provider: bp,
                        hasPlan: hasPlan,
                        onEdit: _openSetup,
                        onPlan: _openPlanner,
                      ),
          ),
        ],
      ),
    );
  }
}

// ─── Empty state ──────────────────────────────────────────────────────────────

class _EmptyBudget extends StatelessWidget {
  final VoidCallback onCreate;
  final VoidCallback onPlan;
  final bool hasPlan;
  const _EmptyBudget(
      {required this.onCreate, required this.onPlan, required this.hasPlan});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: EmptyHero(
          emoji: '🎯',
          title: 'Set your first budget',
          message: 'Choose a monthly limit and the categories to watch. '
              'It repeats every month and warns you before you overspend.',
          actionLabel: 'Create budget',
          onAction: onCreate,
          secondaryLabel:
              hasPlan ? 'View salary plan' : 'Or plan it from my salary',
          onSecondary: onPlan,
        ),
      ),
    );
  }
}

// ─── Overview ─────────────────────────────────────────────────────────────────

class _BudgetOverview extends StatelessWidget {
  final BudgetModel budget;
  final BudgetProvider provider;
  final bool hasPlan;
  final VoidCallback onEdit;
  final VoidCallback onPlan;

  const _BudgetOverview({
    required this.budget,
    required this.provider,
    required this.hasPlan,
    required this.onEdit,
    required this.onPlan,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    final spent = provider.spentAmount;
    final total = budget.totalAmount;
    final pct = total <= 0 ? 0.0 : (spent / total).clamp(0.0, 1.0);
    final over = provider.isOverBudget;
    final near = provider.isNearLimit;
    final barColor = over
        ? AppColors.expense
        : near
            ? AppColors.spending
            : AppColors.primary;
    final cats = budget.categories.where((c) => c.allocatedAmount > 0).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (provider.isRepeatedBudget)
          _Note(
            icon: Icons.repeat_rounded,
            text:
                'Repeating your ${DateFormat('MMMM').format(budget.startDate)} budget. Tap to change it from this month on.',
            onTap: onEdit,
          ),
        if (hasPlan)
          _Note(
            icon: Icons.payments_rounded,
            text: 'Limits come from your salary plan · View plan',
            onTap: onPlan,
          ),

        // Big "left to spend" number.
        Text(
          over ? 'Over budget by' : 'Left to spend',
          style: GoogleFonts.inter(
              fontSize: 14, color: AppUi.textSecondary(context)),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            money((total - spent).abs()),
            style: GoogleFonts.inter(
              fontSize: 36,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: over ? AppColors.expense : AppUi.textPrimary(context),
            ),
          ),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 10,
            backgroundColor: AppUi.raised(context),
            valueColor: AlwaysStoppedAnimation(barColor),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'Spent',
                value: money(spent),
                color: AppColors.expense,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatTile(
                label: 'Monthly limit',
                value: money(total),
                color: AppUi.textPrimary(context),
              ),
            ),
          ],
        ),
        if (over || near) ...[
          const SizedBox(height: 12),
          _Note(
            icon: over
                ? Icons.error_outline_rounded
                : Icons.notifications_active_rounded,
            color: over ? AppColors.expense : AppColors.spending,
            text: over
                ? "You've spent more than your monthly limit."
                : "You've used ${(pct * 100).floor()}% of your budget (warning at ${budget.alertPercent}%).",
          ),
        ],

        SectionHeader(
          'Category limits',
          trailing: GestureDetector(
            onTap: onEdit,
            child: Text(
              cats.isEmpty ? 'Add' : 'Edit',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        if (cats.isEmpty)
          _AddRow(onTap: onEdit)
        else
          for (final c in cats) ...[
            _CategoryCard(
              budget: budget,
              allocation: c,
              spent: provider.categorySpending[c.categoryName] ?? 0,
              alertPercent: budget.alertPercent,
              money: money,
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final BudgetModel budget;
  final BudgetCategoryAllocation allocation;
  final double spent;
  final int alertPercent;
  final String Function(double) money;

  const _CategoryCard({
    required this.budget,
    required this.allocation,
    required this.spent,
    required this.alertPercent,
    required this.money,
  });

  @override
  Widget build(BuildContext context) {
    final cat = context
        .watch<CategoryProvider>()
        .findByName(allocation.categoryName, CategoryType.expense);
    final meta = cat != null
        ? BudgetCategoryMeta.fromAppCategory(cat)
        : BudgetCategoryMeta.findByName(allocation.categoryName);
    final limit = allocation.allocatedAmount;
    final pct = limit <= 0 ? 0.0 : (spent / limit).clamp(0.0, 1.0);
    final over = spent > limit;
    final near = !over && spent >= limit * alertPercent / 100;
    final barColor = over
        ? AppColors.expense
        : near
            ? AppColors.spending
            : (meta?.color ?? AppColors.primary);

    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BudgetCategoryDetailScreen(
              budget: budget,
              category: allocation,
              spentAmount: spent,
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  IconTile(
                    icon: meta?.icon ?? Icons.more_horiz_rounded,
                    color: meta?.color ?? AppColors.primary,
                    size: 44,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          allocation.categoryName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    over
                        ? '${money(spent - limit)} over'
                        : '${money(limit - spent)} left',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: over
                          ? AppColors.expense
                          : near
                              ? AppColors.spending
                              : AppUi.textPrimary(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 6,
                  backgroundColor: AppUi.raised(context),
                  valueColor: AlwaysStoppedAnimation(barColor),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${money(spent)} of ${money(limit)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: AppUi.textSecondary(context),
                      ),
                    ),
                  ),
                  Text(
                    '${(limit <= 0 ? 0 : spent / limit * 100).round()}%',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      color: AppUi.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  final VoidCallback onTap;
  const _AddRow({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          child: Row(
            children: [
              IconTile(
                  icon: Icons.add_rounded,
                  color: AppUi.textPrimary(context),
                  size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Add a limit for a category',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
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
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  final VoidCallback? onTap;
  const _Note({required this.icon, required this.text, this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppUi.textSecondary(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: color == null
                ? AppUi.card(context)
                : color!.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color == null
                  ? AppUi.border(context)
                  : color!.withValues(alpha: 0.30),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: c),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: color ?? AppUi.textPrimary(context),
                  ),
                ),
              ),
              if (onTap != null)
                Icon(Icons.chevron_right_rounded, size: 18, color: c),
            ],
          ),
        ),
      ),
    );
  }
}
