import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/goal_model.dart';
import '../providers/goal_provider.dart';
import '../providers/settings_provider.dart';
import 'add_edit_goal_screen.dart';
import 'goal_detail_screen.dart';
import '../widgets/ui_kit.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<GoalProvider>().loadGoals();
    });
  }

  Future<void> _openAddGoal() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AddEditGoalScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GoalProvider>();
    final hasGoals = provider.goals.isNotEmpty;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: roundBackButton(context),
        title: const Text('Goals'),
        actions: [
          if (hasGoals)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                style: AppUi.roundIconStyle(context),
                icon: const Icon(Icons.add_rounded),
                tooltip: 'Add goal',
                onPressed: _openAddGoal,
              ),
            ),
        ],
      ),
      body: provider.isLoading && !hasGoals
          ? const Center(child: CircularProgressIndicator())
          : !hasGoals
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: EmptyHero(
                      emoji: '🏝️',
                      title: 'Save for something',
                      message:
                          'A trip, a phone, a rainy-day fund. Set a target '
                          'and a date, then add to it as you save.',
                      actionLabel: 'Add a goal',
                      onAction: _openAddGoal,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: provider.loadGoals,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                    children: [
                      _GoalsOverview(provider: provider),
                      const SectionHeader('Your goals'),
                      for (final goal in provider.goals)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _GoalCard(goal: goal),
                        ),
                    ],
                  ),
                ),
    );
  }
}

// ─── Overview ─────────────────────────────────────────────────────────────────

class _GoalsOverview extends StatelessWidget {
  final GoalProvider provider;
  const _GoalsOverview({required this.provider});

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);

    final saved = provider.totalSaved;
    final target =
        provider.goals.fold<double>(0, (s, g) => s + g.targetAmount);
    final pct = target <= 0 ? 0.0 : (saved / target).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Saved so far',
            style: GoogleFonts.inter(
                fontSize: 15, color: AppUi.textSecondary(context))),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            money(saved),
            style: GoogleFonts.inter(
              fontSize: 40,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: AppUi.textPrimary(context),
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
            valueColor: const AlwaysStoppedAnimation(AppColors.income),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
                child: StatTile(label: 'All targets', value: money(target))),
            const SizedBox(width: 12),
            Expanded(
              child: StatTile(
                label: 'Active goals',
                value: '${provider.activeGoalCount}',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Goal card ────────────────────────────────────────────────────────────────

class _GoalCard extends StatelessWidget {
  final GoalModel goal;
  const _GoalCard({required this.goal});

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    final cat = goal.category;
    final pct = goal.progressPercent.clamp(0.0, 1.0);
    final done = goal.isCompleted;
    final daysLeft = goal.targetDate.difference(DateTime.now()).inDays;

    final String when;
    if (done) {
      when = 'Reached';
    } else if (daysLeft < 0) {
      when = 'Was due ${CurrencyFormatter.shortDate(goal.targetDate)}';
    } else {
      when = 'By ${CurrencyFormatter.shortDate(goal.targetDate)}';
    }

    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GoalDetailScreen(goal: goal)),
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
                  IconTile(icon: cat.icon, color: cat.color, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goal.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          when,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: !done && daysLeft < 0
                                ? AppColors.expense
                                : AppUi.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    done
                        ? '🎉'
                        : '${money(goal.remainingAmount)} to go',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context),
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
                  valueColor: AlwaysStoppedAnimation(
                      done ? AppColors.income : cat.color),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${money(goal.savedAmount)} of ${money(goal.targetAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: AppUi.textSecondary(context),
                      ),
                    ),
                  ),
                  Text(
                    '${(pct * 100).round()}%',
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
