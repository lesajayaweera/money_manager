import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/salary_plan_model.dart';
import '../providers/budget_provider.dart';
import '../providers/salary_plan_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../services/database_service.dart';
import '../widgets/salary_plan_widgets.dart';
import '../widgets/ui_kit.dart';
import 'create_monthly_plan_screen.dart';

/// Salary Planner: one card per month showing how the salary is split
/// (the salary strip) and, for expense amounts, how spending is going.
class MonthlyPlanScreen extends StatefulWidget {
  const MonthlyPlanScreen({super.key});

  @override
  State<MonthlyPlanScreen> createState() => _MonthlyPlanScreenState();
}

class _MonthlyPlanScreenState extends State<MonthlyPlanScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SalaryPlanProvider>().loadPlans();
    });
  }

  Future<void> _openCreate({SalaryPlan? existing}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateMonthlyPlanScreen(existing: existing),
      ),
    );
    // Expense amounts are written as budget limits; refresh Budgets.
    if (mounted) await context.read<BudgetProvider>().loadBudgets();
  }

  Future<void> _deletePlan(SalaryPlan plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppUi.card(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Delete this plan?',
            style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppUi.textPrimary(context))),
        content: Text(
          '"${plan.name}" for ${CurrencyFormatter.monthYear(plan.periodStart)} '
          'will be removed. Your transactions and budgets stay as they are.',
          style: GoogleFonts.inter(
              fontSize: 15, height: 1.4, color: AppUi.textSecondary(context)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text('Delete',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: PlanUi.errorText(context))),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<SalaryPlanProvider>().deletePlan(plan.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SalaryPlanProvider>();
    final plans = [...provider.plans]
      ..sort((a, b) => b.periodStart.compareTo(a.periodStart));

    Widget body;
    if (provider.isLoading && plans.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (plans.isEmpty) {
      body = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
          child: EmptyHero(
            emoji: '💰',
            title: 'Plan your salary',
            message: 'Give every rupee a job before the month starts. '
                'Expense amounts become your budget limits.',
            actionLabel: 'Create a Plan',
            onAction: () => _openCreate(),
            secondaryLabel: 'How it works',
            onSecondary: () => _showHowItWorks(context),
          ),
        ),
      );
    } else {
      body = _PlanList(
        plans: plans,
        onEdit: (p) => _openCreate(existing: p),
        onDelete: _deletePlan,
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: roundBackButton(context),
        title: Text(
          'Salary Planner',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        actions: [
          if (plans.isNotEmpty)
            IconButton(
              tooltip: 'How it works',
              icon: Icon(Icons.info_outline_rounded,
                  color: AppUi.textPrimary(context)),
              onPressed: () => _showHowItWorks(context),
            ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: plans.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'New plan',
              onPressed: () => _openCreate(),
              child: const Icon(Icons.add_rounded, size: 28),
            ),
      body: body,
    );
  }

  void _showHowItWorks(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _HowItWorksSheet(),
    );
  }
}

// ─── How it works ────────────────────────────────────────────────────────────

class _HowItWorksSheet extends StatelessWidget {
  const _HowItWorksSheet();

  @override
  Widget build(BuildContext context) {
    const steps = [
      (
        'Enter your salary',
        'Or whatever money you have for the month.'
      ),
      (
        'Give every rupee a job',
        'Split it into expenses, savings, loan and card payments until '
            'nothing is left to plan.'
      ),
      (
        'Expenses become budgets',
        'Each expense amount is set as that category\'s monthly limit '
            'on Budgets.'
      ),
      (
        'Watch the month',
        'As you spend, each plan shows what you have used and what is '
            'left.'
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: AppUi.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppUi.border(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('How it works',
                  style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppUi.textPrimary(context))),
              const SizedBox(height: 20),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppUi.raised(context),
                          shape: BoxShape.circle,
                        ),
                        child: Text('${i + 1}',
                            style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppUi.textPrimary(context))),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(steps[i].$1,
                                style: GoogleFonts.inter(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: AppUi.textPrimary(context))),
                            const SizedBox(height: 3),
                            Text(steps[i].$2,
                                style: GoogleFonts.inter(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: AppUi.textSecondary(context))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Plan list ───────────────────────────────────────────────────────────────

class _PlanList extends StatelessWidget {
  final List<SalaryPlan> plans;
  final void Function(SalaryPlan) onEdit;
  final void Function(SalaryPlan) onDelete;

  const _PlanList(
      {required this.plans, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final now = DateTime.now();
    bool isCurrent(SalaryPlan p) =>
        p.periodStart.year == now.year && p.periodStart.month == now.month;
    bool isUpcoming(SalaryPlan p) =>
        p.periodStart.isAfter(DateTime(now.year, now.month + 1, 0));

    final sections = <(String, List<SalaryPlan>)>[
      ('Upcoming', plans.where(isUpcoming).toList()),
      ('This month', plans.where(isCurrent).toList()),
      (
        'Earlier',
        plans.where((p) => !isCurrent(p) && !isUpcoming(p)).toList()
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
      children: [
        for (final s in sections)
          if (s.$2.isNotEmpty) ...[
            SectionHeader(s.$1,
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 12)),
            for (final p in s.$2)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _PlanCard(
                  key: ValueKey(p.id),
                  plan: p,
                  symbol: symbol,
                  onEdit: () => onEdit(p),
                  onDelete: () => onDelete(p),
                ),
              ),
          ],
      ],
    );
  }
}

// ─── Plan card ───────────────────────────────────────────────────────────────

class _PlanCard extends StatefulWidget {
  final SalaryPlan plan;
  final String symbol;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PlanCard({
    super.key,
    required this.plan,
    required this.symbol,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> {
  Map<String, double> _categoryActual = {};
  double _totalActualSpent = 0;
  bool _loaded = false;
  TransactionProvider? _txProvider;

  @override
  void initState() {
    super.initState();
    _loadActualSpending();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _txProvider = context.read<TransactionProvider>()
        ..addListener(_loadActualSpending);
    });
  }

  @override
  void didUpdateWidget(covariant _PlanCard old) {
    super.didUpdateWidget(old);
    if (old.plan.periodStart != widget.plan.periodStart) {
      _loadActualSpending();
    }
  }

  @override
  void dispose() {
    _txProvider?.removeListener(_loadActualSpending);
    super.dispose();
  }

  Future<void> _loadActualSpending() async {
    if (!mounted) return;
    try {
      final year = widget.plan.periodStart.year;
      final month = widget.plan.periodStart.month;
      final spending = await DatabaseService.instance
          .getBudgetCategorySpendingForMonth(year, month);
      final total =
          await DatabaseService.instance.getBudgetSpendingForMonth(year, month);
      if (mounted) {
        setState(() {
          _categoryActual = spending;
          _totalActualSpent = total;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final symbol = widget.symbol;
    final expenses = plan
        .byType(AllocationType.category)
        .where((a) => a.amount > 0)
        .toList();

    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        onTap: widget.onEdit,
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 8, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Month, name and options ─────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            CurrencyFormatter.monthYear(plan.periodStart),
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppUi.textSecondary(context)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            plan.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: AppUi.textPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Plan options',
                    icon: Icon(Icons.more_horiz_rounded,
                        color: AppUi.textSecondary(context)),
                    color: AppUi.raised(context),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    onSelected: (v) {
                      if (v == 'edit') widget.onEdit();
                      if (v == 'delete') widget.onDelete();
                    },
                    itemBuilder: (_) => [
                      _menuItem(context, 'edit', Icons.edit_outlined,
                          'Edit Plan', AppUi.textPrimary(context)),
                      _menuItem(context, 'delete', Icons.delete_outline_rounded,
                          'Delete Plan', PlanUi.errorText(context)),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 14),
                    // ── Salary and the strip ────────────────────────────
                    Text(
                      CurrencyFormatter.format(plan.monthlyIncome,
                          symbol: symbol),
                      style: GoogleFonts.inter(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                    Text('Salary',
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppUi.textSecondary(context))),
                    const SizedBox(height: 16),
                    SalaryStrip(
                      income: plan.monthlyIncome,
                      totals: PlanUi.totals(plan.allocations),
                      symbol: symbol,
                    ),
                    const SizedBox(height: 12),
                    SalaryLegend(
                      income: plan.monthlyIncome,
                      totals: PlanUi.totals(plan.allocations),
                      symbol: symbol,
                    ),
                    const SizedBox(height: 14),
                    PlanStatusLine(
                      income: plan.monthlyIncome,
                      unallocated: plan.unallocated,
                      symbol: symbol,
                    ),

                    // ── Spending against expense amounts ────────────────
                    if (expenses.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Divider(height: 1, color: AppUi.border(context)),
                      const SizedBox(height: 16),
                      _SpendingHeader(
                        spent: _totalActualSpent,
                        planned: plan.categoryTotal,
                        symbol: symbol,
                        loaded: _loaded,
                      ),
                      const SizedBox(height: 14),
                      for (final a in expenses)
                        _SpendingRow(
                          name: a.name,
                          spent: _categoryActual[a.name] ?? 0,
                          planned: a.amount,
                          symbol: symbol,
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(BuildContext context, String value,
      IconData icon, String label, Color color) {
    return PopupMenuItem(
      value: value,
      height: 48,
      child: Row(children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 15, fontWeight: FontWeight.w500, color: color)),
      ]),
    );
  }
}

class _SpendingHeader extends StatelessWidget {
  final double spent;
  final double planned;
  final String symbol;
  final bool loaded;

  const _SpendingHeader({
    required this.spent,
    required this.planned,
    required this.symbol,
    required this.loaded,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text('Spending',
              style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppUi.textPrimary(context))),
        ),
        if (loaded)
          Flexible(
            child: Text(
              '${CurrencyFormatter.formatCompact(spent, symbol: symbol)} of '
              '${CurrencyFormatter.formatCompact(planned, symbol: symbol)}',
              textAlign: TextAlign.end,
              style: GoogleFonts.inter(
                  fontSize: 13, color: AppUi.textSecondary(context)),
            ),
          ),
      ],
    );
  }
}

class _SpendingRow extends StatelessWidget {
  final String name;
  final double spent;
  final double planned;
  final String symbol;

  const _SpendingRow({
    required this.name,
    required this.spent,
    required this.planned,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final over = spent > planned;
    final pct = planned > 0 ? (spent / planned).clamp(0.0, 1.0) : 0.0;
    final remaining = planned - spent;
    final fmt = CurrencyFormatter.formatCompact;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Text(name,
                    style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppUi.textPrimary(context))),
              ),
              const SizedBox(width: 12),
              Flexible(
                flex: 2,
                child: Text(
                  '${fmt(spent, symbol: symbol)} of ${fmt(planned, symbol: symbol)}',
                  textAlign: TextAlign.end,
                  style: GoogleFonts.inter(
                      fontSize: 13, color: AppUi.textSecondary(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              backgroundColor: AppUi.raised(context),
              valueColor: AlwaysStoppedAnimation(
                  // Neutral while on track; the expense colour (same as the
                  // Expenses strip colour) is kept for going over.
                  over ? AppColors.expense : AppUi.textSecondary(context)),
              semanticsLabel: '$name spending',
              semanticsValue: '${fmt(spent, symbol: symbol)} of '
                  '${fmt(planned, symbol: symbol)}',
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              if (over) ...[
                Icon(Icons.error_rounded, size: 15, color: AppColors.expense),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  over
                      ? '${fmt(-remaining, symbol: symbol)} over plan'
                      : '${fmt(remaining, symbol: symbol)} left',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: over ? FontWeight.w600 : FontWeight.w400,
                    color: over
                        ? PlanUi.errorText(context)
                        : AppUi.textSecondary(context),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
