import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'add_edit_category_screen.dart';
import 'category_detail_screen.dart';

/// All expense or income categories, each with what was spent (or earned)
/// in it last month, busiest first, so the list doubles as a quick picture
/// of where money goes.
class CategoriesScreen extends StatefulWidget {
  final CategoryType initialType;

  const CategoriesScreen({
    super.key,
    this.initialType = CategoryType.expense,
  });

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late CategoryType _type;
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _isExpense => _type == CategoryType.expense;

  /// Totals per category name for the previous calendar month.
  Map<String, double> _lastMonthTotals(List<TransactionModel> txs) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month - 1, 1);
    final end = DateTime(now.year, now.month, 1);
    final want = _isExpense ? TransactionType.expense : TransactionType.income;
    final totals = <String, double>{};
    for (final t in txs) {
      if (t.type != want) continue;
      if (t.date.isBefore(start) || !t.date.isBefore(end)) continue;
      totals[t.category] = (totals[t.category] ?? 0) + t.amount;
    }
    return totals;
  }

  Future<void> _openNew({String? name}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddEditCategoryScreen(initialType: _type, initialName: name),
      ),
    );
  }

  Future<void> _openDetail(AppCategory cat) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CategoryDetailScreen(category: cat)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CategoryProvider>();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final totals =
        _lastMonthTotals(context.watch<TransactionProvider>().allTransactions);

    final all =
        _isExpense ? provider.expenseCategories : provider.incomeCategories;
    final q = _search.trim().toLowerCase();
    final shown = all
        .where((c) => q.isEmpty || c.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        final byAmount = (totals[b.name] ?? 0).compareTo(totals[a.name] ?? 0);
        return byAmount != 0
            ? byAmount
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final exact = all.any((c) => c.name.toLowerCase() == q);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IconButton(
            tooltip: 'Back',
            style: AppUi.roundIconStyle(context),
            icon: const Icon(Icons.chevron_left_rounded, size: 22),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: Text(
          'Categories',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          FormSegmented<CategoryType>(
            options: const [
              (CategoryType.expense, 'Expense'),
              (CategoryType.income, 'Income'),
            ],
            selected: _type,
            onChanged: (t) => setState(() => _type = t),
          ),
          const SizedBox(height: 16),
          _SearchField(
            controller: _searchCtrl,
            hint: _isExpense
                ? 'Search expense categories'
                : 'Search income categories',
            onChanged: (v) => setState(() => _search = v),
          ),
          SectionHeader(
            q.isEmpty ? 'All categories' : 'Results',
            padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
            trailing: Text(
              '${shown.length}',
              style: GoogleFonts.inter(
                  fontSize: 14, color: AppUi.textSecondary(context)),
            ),
          ),
          if (shown.isEmpty)
            _NoMatch(query: _search.trim())
          else
            Container(
              decoration: AppUi.cardDecoration(context),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 80,
                        color: AppUi.border(context),
                      ),
                    _CategoryRow(
                      category: shown[i],
                      lastMonth: totals[shown[i].name] ?? 0,
                      isExpense: _isExpense,
                      symbol: symbol,
                      onTap: () => _openDetail(shown[i]),
                    ),
                  ],
                ],
              ),
            ),
          if (q.isNotEmpty && !exact) ...[
            const SizedBox(height: 12),
            _CreateFromSearch(
              name: _search.trim(),
              onTap: () => _openNew(name: _search.trim()),
            ),
          ],
          if (q.isEmpty)
            FormHintText(
              _isExpense
                  ? 'Sorted by what you spent in each category last month.'
                  : 'Sorted by what you earned in each category last month.',
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            ),
        ],
      ),
      bottomNavigationBar: FormSaveButton(
        label: 'New Category',
        enabled: true,
        busy: false,
        onPressed: () => _openNew(),
      ),
    );
  }
}

// ── Pieces ──────────────────────────────────────────────────────────────────

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded,
              size: 22, color: AppUi.textSecondary(context)),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context)),
              decoration: bareInput(
                hintText: hint,
                hintStyle: GoogleFonts.inter(
                    fontSize: 16, color: AppUi.textSecondary(context)),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              icon: Icon(Icons.cancel_rounded,
                  size: 20, color: AppUi.textSecondary(context)),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final AppCategory category;
  final double lastMonth;
  final bool isExpense;
  final String symbol;
  final VoidCallback onTap;

  const _CategoryRow({
    required this.category,
    required this.lastMonth,
    required this.isExpense,
    required this.symbol,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = lastMonth > 0
        ? '${CurrencyFormatter.format(lastMonth, symbol: symbol)} last month'
        : (isExpense ? 'No spending last month' : 'Nothing earned last month');

    return Semantics(
      button: true,
      label: '${category.name}, $subtitle',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              CategoryBadge(icon: category.icon, color: category.color),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                        fontSize: 14,
                        color: AppUi.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded,
                  color: AppUi.textSecondary(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The category's icon on a soft tile of its own colour.
class CategoryBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const CategoryBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: AppUi.isDark(context) ? 0.22 : 0.16),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      ),
    );
  }
}

class _NoMatch extends StatelessWidget {
  final String query;
  const _NoMatch({required this.query});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppUi.cardDecoration(context),
      child: Row(
        children: [
          Icon(Icons.search_off_rounded, color: AppUi.textSecondary(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'No category called "$query".',
              style: GoogleFonts.inter(
                  fontSize: 15, color: AppUi.textSecondary(context)),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateFromSearch extends StatelessWidget {
  final String name;
  final VoidCallback onTap;
  const _CreateFromSearch({required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppUi.border(context), width: 1.5),
          ),
          child: Row(
            children: [
              const FormRowIcon(Icons.add_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Create "$name"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
