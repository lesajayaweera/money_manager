import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Create / edit budget in one simple screen: an overall monthly limit at
/// the top, then every expense category with what was spent on it last
/// month. Tapping a row opens a sheet with a single amount field.
class BudgetSetupScreen extends StatefulWidget {
  const BudgetSetupScreen({super.key});

  @override
  State<BudgetSetupScreen> createState() => _BudgetSetupScreenState();
}

class _BudgetSetupScreenState extends State<BudgetSetupScreen> {
  final _search = TextEditingController();
  Map<String, double> _lastMonth = const {};
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final spending = await context.read<BudgetProvider>().lastMonthSpending();
      if (mounted) setState(() => _lastMonth = spending);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Keeps the salary plan and Home in step after a budget change.
  Future<void> _afterSave(BudgetModel? saved) async {
    _changed = true;
    if (!mounted) return;
    if (saved != null) {
      try {
        await context.read<SalaryPlanProvider>().updatePlanFromBudget(saved);
      } catch (_) {}
    }
    if (!mounted) return;
    await context.read<TransactionProvider>().refreshSummary();
  }

  Future<void> _editCategory(AppCategory cat, double current) async {
    final result = await showLimitSheet(
      context,
      icon: cat.icon,
      color: cat.color,
      title: cat.name,
      hint: _lastMonthLabel(cat.name),
      initial: current,
      allowRemove: current > 0,
    );
    if (result == null || !mounted) return;
    final saved = await context
        .read<BudgetProvider>()
        .setCategoryLimit(cat.name, result.amount);
    await _afterSave(saved);
  }

  Future<void> _editOverall(BudgetModel? budget) async {
    final result = await showLimitSheet(
      context,
      icon: Icons.account_balance_wallet_rounded,
      color: AppColors.primary,
      title: 'Monthly limit',
      hint: 'Everything you spend in a month',
      initial: budget?.totalAmount ?? 0,
      alertPercent: budget?.alertPercent ?? BudgetModel.defaultAlertPercent,
      showAlert: true,
      // Removing the overall limit deletes this month's budget, so offer it
      // only once no category limits are left and the budget is this
      // month's own (not repeated from an earlier month).
      allowRemove: budget != null &&
          budget.totalAmount > 0 &&
          budget.categories.isEmpty &&
          !context.read<BudgetProvider>().isRepeatedBudget,
    );
    if (result == null || !mounted) return;
    final saved = await context
        .read<BudgetProvider>()
        .setOverallLimit(result.amount, alertPercent: result.alertPercent);
    await _afterSave(saved);
  }

  String _lastMonthLabel(String category) {
    final symbol = context.read<SettingsProvider>().currencySymbol;
    final v = _lastMonth[category] ?? 0;
    return v > 0
        ? '${CurrencyFormatter.format(v, symbol: symbol)} last month'
        : 'No spend last month';
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.watch<BudgetProvider>();
    final budget = bp.currentBudget;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final query = _search.text.trim().toLowerCase();
    final categories = context
        .watch<CategoryProvider>()
        .expenseCategories
        .where((c) => query.isEmpty || c.name.toLowerCase().contains(query))
        .toList();
    final limits = {
      for (final c in budget?.categories ?? const <BudgetCategoryAllocation>[])
        c.categoryName: c.allocatedAmount,
    };
    // Categories that already have a limit come first.
    categories.sort((a, b) {
      final la = limits[a.name] ?? 0, lb = limits[b.name] ?? 0;
      if ((la > 0) != (lb > 0)) return la > 0 ? -1 : 1;
      return 0;
    });

    return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          leading: IconButton(
            style: AppUi.roundIconStyle(context),
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
          title: Text(budget == null ? 'Create budget' : 'Edit budget'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Text(
              'Set a monthly limit, then add limits for the categories you '
              'want to watch. Budgets repeat every month for '
              '${DateFormat('MMMM').format(bp.selectedMonth)} onwards.',
              style: GoogleFonts.inter(
                fontSize: 14,
                height: 1.45,
                color: AppUi.textSecondary(context),
              ),
            ),
            const SectionHeader('Monthly limit'),
            _LimitRow(
              icon: Icons.account_balance_wallet_rounded,
              color: AppColors.primary,
              title: 'All spending',
              subtitle: budget == null || budget.totalAmount <= 0
                  ? 'Not set'
                  : '${CurrencyFormatter.format(budget.totalAmount, symbol: symbol)}'
                      ' · warn at ${budget.alertPercent}%',
              isSet: budget != null && budget.totalAmount > 0,
              onTap: () => _editOverall(budget),
            ),
            const SizedBox(height: 18),
            // Search
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: GoogleFonts.inter(fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Search categories',
                prefixIcon: Icon(Icons.search_rounded,
                    color: AppUi.textSecondary(context)),
                filled: true,
                fillColor: Colors.transparent,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: AppUi.border(context)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: AppUi.textSecondary(context)),
                ),
              ),
            ),
            const SectionHeader('Category limits'),
            for (final cat in categories) ...[
              _LimitRow(
                icon: cat.icon,
                color: cat.color,
                title: cat.name,
                subtitle: (limits[cat.name] ?? 0) > 0
                    ? 'Limit ${CurrencyFormatter.format(limits[cat.name]!, symbol: symbol)}'
                        ' · ${_lastMonthLabel(cat.name)}'
                    : _lastMonthLabel(cat.name),
                isSet: (limits[cat.name] ?? 0) > 0,
                onTap: () => _editCategory(cat, limits[cat.name] ?? 0),
              ),
              const SizedBox(height: 10),
            ],
            if (categories.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Center(
                  child: Text('No categories match "${_search.text}"',
                      style: GoogleFonts.inter(
                          color: AppUi.textSecondary(context))),
                ),
              ),
          ],
        ),
    );
  }
}

class _LimitRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isSet;
  final VoidCallback onTap;

  const _LimitRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isSet,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(
              color: isSet
                  ? AppColors.primary.withValues(alpha: 0.5)
                  : AppUi.border(context),
            ),
          ),
          child: Row(
            children: [
              IconTile(icon: icon, color: color, size: 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: AppUi.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSet ? Icons.edit_rounded : Icons.chevron_right_rounded,
                size: isSet ? 18 : 24,
                color: AppUi.textHint(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Limit sheet ──────────────────────────────────────────────────────────────

class LimitSheetResult {
  final double amount;
  final int alertPercent;
  const LimitSheetResult(this.amount, this.alertPercent);
}

/// Bottom sheet with one amount field (and optional alert chips).
/// Returns null when closed without saving; amount 0 means "remove".
Future<LimitSheetResult?> showLimitSheet(
  BuildContext context, {
  required IconData icon,
  required Color color,
  required String title,
  required String hint,
  required double initial,
  int alertPercent = BudgetModel.defaultAlertPercent,
  bool showAlert = false,
  bool allowRemove = false,
}) {
  return showModalBottomSheet<LimitSheetResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _LimitSheet(
      icon: icon,
      color: color,
      title: title,
      hint: hint,
      initial: initial,
      alertPercent: alertPercent,
      showAlert: showAlert,
      allowRemove: allowRemove,
    ),
  );
}

class _LimitSheet extends StatefulWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String hint;
  final double initial;
  final int alertPercent;
  final bool showAlert;
  final bool allowRemove;

  const _LimitSheet({
    required this.icon,
    required this.color,
    required this.title,
    required this.hint,
    required this.initial,
    required this.alertPercent,
    required this.showAlert,
    required this.allowRemove,
  });

  @override
  State<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<_LimitSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.initial > 0 ? widget.initial.toStringAsFixed(0) : '',
  );
  late int _alert = widget.alertPercent;

  double get _value => double.tryParse(_amount.text.replaceAll(',', '')) ?? 0;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final canSave = _value > 0;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: AppUi.card(context),
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppUi.border(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.close_rounded,
                          color: AppUi.textPrimary(context)),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    if (widget.allowRemove)
                      TextButton(
                        onPressed: () => Navigator.of(context)
                            .pop(LimitSheetResult(0, _alert)),
                        child: Text(
                          'Remove',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            color: AppColors.expense,
                          ),
                        ),
                      ),
                  ],
                ),
                IconTile(icon: widget.icon, color: widget.color, size: 72),
                const SizedBox(height: 14),
                Text(
                  widget.title,
                  style: GoogleFonts.inter(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppUi.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.hint,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppUi.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _amount,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  style: GoogleFonts.inter(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 20, right: 10),
                      child: Text(
                        symbol,
                        style: GoogleFonts.inter(
                          fontSize: 22,
                          color: AppUi.textSecondary(context),
                        ),
                      ),
                    ),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 0, minHeight: 0),
                    filled: true,
                    fillColor: Colors.transparent,
                    contentPadding: const EdgeInsets.symmetric(vertical: 20),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(color: AppUi.border(context)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide:
                          BorderSide(color: AppUi.textSecondary(context)),
                    ),
                  ),
                ),
                if (widget.showAlert) ...[
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Warn me when I’ve spent',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: AppUi.textSecondary(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final p in const [70, 80, 90, 100])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () => setState(() => _alert = p),
                              child: Container(
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _alert == p
                                      ? AppUi.textPrimary(context)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: _alert == p
                                          ? AppUi.textPrimary(context)
                                          : AppUi.border(context)),
                                ),
                                child: Text(
                                  '$p%',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600,
                                    color: _alert == p
                                        ? AppUi.card(context)
                                        : AppUi.textSecondary(context),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: canSave
                        ? () => Navigator.of(context)
                            .pop(LimitSheetResult(_value, _alert))
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppUi.textPrimary(context),
                      foregroundColor: AppUi.card(context),
                      disabledBackgroundColor:
                          AppUi.textHint(context).withValues(alpha: 0.4),
                      disabledForegroundColor: AppUi.card(context),
                      padding: EdgeInsets.zero,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28)),
                    ),
                    child: Text(
                      widget.initial > 0 ? 'Save' : 'Set limit',
                      style: GoogleFonts.inter(
                          fontSize: 17, fontWeight: FontWeight.w600),
                    ),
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
