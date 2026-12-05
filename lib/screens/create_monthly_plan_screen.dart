import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/salary_plan_model.dart';
import '../providers/category_provider.dart';
import '../providers/salary_plan_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/salary_plan_widgets.dart';
import '../widgets/ui_kit.dart';

/// Create or edit a salary plan: pick the month, type the salary in the big
/// hero, then give the money jobs. The salary strip updates as you go.
class CreateMonthlyPlanScreen extends StatefulWidget {
  final SalaryPlan? existing;
  const CreateMonthlyPlanScreen({super.key, this.existing});

  @override
  State<CreateMonthlyPlanScreen> createState() =>
      _CreateMonthlyPlanScreenState();
}

class _CreateMonthlyPlanScreenState extends State<CreateMonthlyPlanScreen> {
  static const _defaultName = 'Salary plan';
  static final _firstMonth = DateTime(2020, 1);
  static final _lastMonth = DateTime(2030, 12);

  final _nameController = TextEditingController();
  final _incomeController = TextEditingController();
  final _incomeFocus = FocusNode();

  DateTime _periodStart =
      DateTime(DateTime.now().year, DateTime.now().month, 1);
  List<SalaryAllocation> _allocations = [];
  bool _isSaving = false;

  // "Copy last plan" with undo.
  SalaryPlan? _copiedFrom;
  String _incomeBeforeCopy = '';
  List<SalaryAllocation> _allocationsBeforeCopy = const [];

  bool get _isEdit => widget.existing != null;

  double get _income =>
      double.tryParse(_incomeController.text.replaceAll(',', '')) ?? 0;
  double get _totalAllocated => _allocations.fold(0, (s, a) => s + a.amount);
  double get _unallocated => _income - _totalAllocated;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameController.text = e.name;
      _incomeController.text = _plain(e.monthlyIncome);
      _periodStart = e.periodStart;
      _allocations = List.from(e.allocations);
    }
    _incomeController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _incomeController.dispose();
    _incomeFocus.dispose();
    super.dispose();
  }

  static String _plain(double v) =>
      v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  // ── Month ─────────────────────────────────────────────────────────────────

  void _shiftMonth(int by) {
    final next = DateTime(_periodStart.year, _periodStart.month + by, 1);
    if (next.isBefore(_firstMonth) || next.isAfter(_lastMonth)) return;
    setState(() => _periodStart = next);
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_income <= 0 || _isSaving) return;
    final name = _nameController.text.trim();
    setState(() => _isSaving = true);
    final plan = SalaryPlan(
      id: widget.existing?.id ?? const Uuid().v4(),
      name: name.isEmpty ? _defaultName : name,
      monthlyIncome: _income,
      periodStart: _periodStart,
      allocations: _allocations,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );
    try {
      final provider = context.read<SalaryPlanProvider>();
      if (_isEdit) {
        await provider.updatePlan(plan);
      } else {
        await provider.createPlan(plan);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _toast('Couldn\'t save the plan. Try again.');
    }
  }

  void _toast(String msg, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.inter(fontSize: 14)),
        behavior: SnackBarBehavior.floating,
        action: action,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ));
  }

  // ── Copy last plan ────────────────────────────────────────────────────────

  void _copyFrom(SalaryPlan prev) {
    setState(() {
      _incomeBeforeCopy = _incomeController.text;
      _allocationsBeforeCopy = List.of(_allocations);
      _copiedFrom = prev;
      _incomeController.text = _plain(prev.monthlyIncome);
      _allocations = prev.allocations
          .map((a) => a.copyWith(id: const Uuid().v4()))
          .toList();
    });
  }

  void _undoCopy() {
    setState(() {
      _incomeController.text = _incomeBeforeCopy;
      _allocations = List.of(_allocationsBeforeCopy);
      _copiedFrom = null;
    });
  }

  // ── Allocations ───────────────────────────────────────────────────────────

  Future<void> _openItem({SalaryAllocation? editing}) async {
    final symbol = context.read<SettingsProvider>().currencySymbol;
    final result = await showModalBottomSheet<_ItemResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PlanItemSheet(
        existing: editing,
        remaining: _unallocated + (editing?.amount ?? 0),
        symbol: symbol,
      ),
    );
    if (result == null || !mounted) return;
    if (result.remove && editing != null) {
      _remove(editing);
      return;
    }
    final item = result.item!;
    setState(() {
      final idx =
          editing == null ? -1 : _allocations.indexWhere((a) => a.id == editing.id);
      if (idx == -1) {
        _allocations.add(item);
      } else {
        _allocations[idx] = item;
      }
    });
  }

  void _remove(SalaryAllocation a) {
    final idx = _allocations.indexWhere((x) => x.id == a.id);
    if (idx == -1) return;
    setState(() => _allocations.removeAt(idx));
    _toast(
      'Removed ${a.name}',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () {
          if (!mounted) return;
          setState(() =>
              _allocations.insert(idx.clamp(0, _allocations.length), a));
        },
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final prev = _isEdit
        ? null
        : context
            .watch<SalaryPlanProvider>()
            .previousPlan(_periodStart.year, _periodStart.month);
    final totals = PlanUi.totals(_allocations);
    final hasIncome = _income > 0;
    final monthName = DateFormat('MMMM').format(_periodStart);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: roundBackButton(context),
        title: Text(
          _isEdit ? 'Edit Plan' : 'New Plan',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          _MonthStepper(
            month: _periodStart,
            canGoBack: _periodStart.isAfter(_firstMonth),
            canGoForward: _periodStart.isBefore(_lastMonth),
            onShift: _shiftMonth,
          ),
          _SalaryHero(
            controller: _incomeController,
            focusNode: _incomeFocus,
            symbol: symbol,
            autofocus: !_isEdit,
            caption: 'Salary for $monthName',
          ),

          if (_copiedFrom != null)
            _CopiedNote(
              from: _copiedFrom!.periodStart,
              onUndo: _undoCopy,
            )
          else if (prev != null && _allocations.isEmpty)
            _CopyRow(plan: prev, symbol: symbol, onTap: () => _copyFrom(prev)),

          // ── Where the plan stands ───────────────────────────────────────
          if (hasIncome || _allocations.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: AppUi.cardDecoration(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PlanStatusLine(
                    income: _income,
                    unallocated: _unallocated,
                    symbol: symbol,
                    fontSize: 17,
                  ),
                  const SizedBox(height: 16),
                  SalaryStrip(income: _income, totals: totals, symbol: symbol),
                  const SizedBox(height: 12),
                  SalaryLegend(income: _income, totals: totals, symbol: symbol),
                ],
              ),
            ),
          ],

          // ── Items ───────────────────────────────────────────────────────
          SectionHeader(
            'Where it goes',
            trailing: _allocations.isEmpty
                ? null
                : TextButton.icon(
                    onPressed: hasIncome ? () => _openItem() : null,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text('Add',
                        style: GoogleFonts.inter(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    style: TextButton.styleFrom(
                      foregroundColor: AppUi.textPrimary(context),
                      minimumSize: const Size(44, 44),
                    ),
                  ),
          ),
          if (_allocations.isEmpty)
            _EmptyItems(
              hasIncome: hasIncome,
              onAdd: () => _openItem(),
              onEnterSalary: _incomeFocus.requestFocus,
            )
          else
            for (final t in AllocationType.values)
              if (_allocations.any((a) => a.type == t))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ItemGroup(
                    type: t,
                    items: _allocations.where((a) => a.type == t).toList(),
                    income: _income,
                    symbol: symbol,
                    onTap: (a) => _openItem(editing: a),
                    onRemove: _remove,
                  ),
                ),

          // ── Name ────────────────────────────────────────────────────────
          const SectionHeader('Name'),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: AppUi.cardDecoration(context),
            child: TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context)),
              decoration: _bare(
                hintText: _defaultName,
                hintStyle: GoogleFonts.inter(
                    fontSize: 16, color: AppUi.textHint(context)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'Optional. Expense amounts are saved as $monthName\'s '
              'budget limits.',
              style: GoogleFonts.inter(
                  fontSize: 13,
                  height: 1.4,
                  color: AppUi.textSecondary(context)),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: hasIncome && !_isSaving ? _save : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppUi.raised(context),
              disabledForegroundColor: AppUi.textHint(context),
              shape: const StadiumBorder(),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : Text(
                    _isEdit ? 'Save Changes' : 'Create Plan',
                    style: GoogleFonts.inter(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ),
    );
  }
}

// ─── Month stepper ───────────────────────────────────────────────────────────

class _MonthStepper extends StatelessWidget {
  final DateTime month;
  final bool canGoBack;
  final bool canGoForward;
  final void Function(int) onShift;

  const _MonthStepper({
    required this.month,
    required this.canGoBack,
    required this.canGoForward,
    required this.onShift,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            style: AppUi.roundIconStyle(context),
            onPressed: canGoBack ? () => onShift(-1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              CurrencyFormatter.monthYear(month),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            style: AppUi.roundIconStyle(context),
            onPressed: canGoForward ? () => onShift(1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

// ─── Salary hero ─────────────────────────────────────────────────────────────

class _SalaryHero extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String symbol;
  final bool autofocus;
  final String caption;

  const _SalaryHero({
    required this.controller,
    required this.focusNode,
    required this.symbol,
    required this.autofocus,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final big = GoogleFonts.inter(
      fontSize: 48,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.2,
      color: AppUi.textPrimary(context),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 28, 4, 24),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(symbol, style: big.copyWith(color: AppUi.textHint(context))),
                const SizedBox(width: 10),
                Flexible(
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      autofocus: autofocus,
                      style: big,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}')),
                        LengthLimitingTextInputFormatter(12),
                      ],
                      decoration: _bare(hintText: '0', hintStyle: big),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(caption,
                style: GoogleFonts.inter(
                    fontSize: 14, color: AppUi.textSecondary(context))),
          ],
        ),
      ),
    );
  }
}

// ─── Copy last plan ──────────────────────────────────────────────────────────

class _CopyRow extends StatelessWidget {
  final SalaryPlan plan;
  final String symbol;
  final VoidCallback onTap;

  const _CopyRow(
      {required this.plan, required this.symbol, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final n = plan.allocations.length;
    return Material(
      color: AppUi.card(context),
      borderRadius: BorderRadius.circular(AppColors.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            border: Border.all(color: AppUi.border(context)),
          ),
          child: Row(
            children: [
              IconTile(
                  icon: Icons.content_copy_rounded,
                  color: AppUi.textPrimary(context)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Copy ${DateFormat('MMMM').format(plan.periodStart)}\'s plan',
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${CurrencyFormatter.format(plan.monthlyIncome, symbol: symbol)} '
                      'salary · $n ${n == 1 ? 'item' : 'items'}',
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppUi.textSecondary(context)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppUi.textHint(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CopiedNote extends StatelessWidget {
  final DateTime from;
  final VoidCallback onUndo;
  const _CopiedNote({required this.from, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 4),
        Icon(Icons.check_circle_rounded, size: 18, color: AppColors.income),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Copied from ${CurrencyFormatter.monthYear(from)}',
            style: GoogleFonts.inter(
                fontSize: 14, color: AppUi.textSecondary(context)),
          ),
        ),
        TextButton(
          onPressed: onUndo,
          style: TextButton.styleFrom(
            foregroundColor: AppUi.textPrimary(context),
            minimumSize: const Size(44, 44),
          ),
          child: Text('Undo',
              style:
                  GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

// ─── Items ───────────────────────────────────────────────────────────────────

class _EmptyItems extends StatelessWidget {
  final bool hasIncome;
  final VoidCallback onAdd;
  final VoidCallback onEnterSalary;

  const _EmptyItems({
    required this.hasIncome,
    required this.onAdd,
    required this.onEnterSalary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hasIncome ? 'Nothing planned yet' : 'Start with your salary',
            style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context)),
          ),
          const SizedBox(height: 4),
          Text(
            hasIncome
                ? 'Split it into expenses, savings, loan and card payments.'
                : 'Enter it above, then split it into expenses, savings, '
                    'loan and card payments.',
            style: GoogleFonts.inter(
                fontSize: 14,
                height: 1.4,
                color: AppUi.textSecondary(context)),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: hasIncome ? onAdd : onEnterSalary,
            icon: Icon(hasIncome ? Icons.add_rounded : Icons.edit_outlined,
                size: 20),
            label: Text(hasIncome ? 'Add to Plan' : 'Enter Salary',
                style: GoogleFonts.inter(
                    fontSize: 15, fontWeight: FontWeight.w600)),
            style: FilledButton.styleFrom(
              backgroundColor: AppUi.raised(context),
              foregroundColor: AppUi.textPrimary(context),
              minimumSize: const Size(44, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: const StadiumBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemGroup extends StatelessWidget {
  final AllocationType type;
  final List<SalaryAllocation> items;
  final double income;
  final String symbol;
  final void Function(SalaryAllocation) onTap;
  final void Function(SalaryAllocation) onRemove;

  const _ItemGroup({
    required this.type,
    required this.items,
    required this.income,
    required this.symbol,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final subtotal = items.fold(0.0, (s, a) => s + a.amount);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppUi.cardDecoration(context),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: type.color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(PlanUi.groupLabel(type),
                      style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textSecondary(context))),
                ),
                Text(CurrencyFormatter.format(subtotal, symbol: symbol),
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textSecondary(context))),
              ],
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  indent: 78,
                  endIndent: 20,
                  color: AppUi.border(context)),
            _ItemRow(
              item: items[i],
              income: income,
              symbol: symbol,
              onTap: () => onTap(items[i]),
              onRemove: () => onRemove(items[i]),
            ),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final SalaryAllocation item;
  final double income;
  final String symbol;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _ItemRow({
    required this.item,
    required this.income,
    required this.symbol,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon = item.type.icon;
    Color color = item.type.color;
    if (item.type == AllocationType.category) {
      final cats = context
          .watch<CategoryProvider>()
          .categoriesForType(CategoryType.expense)
          .where((c) => c.name == item.name);
      if (cats.isNotEmpty) {
        icon = cats.first.icon;
        color = cats.first.color;
      }
    }
    final share = income > 0 ? (item.amount / income * 100) : 0.0;

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        color: AppColors.expense,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.delete_outline_rounded, color: Colors.white),
            const SizedBox(width: 6),
            Text('Remove',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
          ],
        ),
      ),
      child: Material(
        color: AppUi.card(context),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
            child: Row(
              children: [
                IconTile(icon: icon, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(item.name,
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AppUi.textPrimary(context))),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(CurrencyFormatter.format(item.amount, symbol: symbol),
                        style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context))),
                    if (income > 0)
                      Text(
                          '${share < 1 && share > 0 ? '<1' : share.round()}% of salary',
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: AppUi.textSecondary(context))),
                  ],
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded,
                    color: AppUi.textHint(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Add / edit item sheet ───────────────────────────────────────────────────

class _ItemResult {
  final SalaryAllocation? item;
  final bool remove;
  const _ItemResult.save(this.item) : remove = false;
  const _ItemResult.remove()
      : item = null,
        remove = true;
}

class _PlanItemSheet extends StatefulWidget {
  final SalaryAllocation? existing;
  final double remaining;
  final String symbol;

  const _PlanItemSheet({
    this.existing,
    required this.remaining,
    required this.symbol,
  });

  @override
  State<_PlanItemSheet> createState() => _PlanItemSheetState();
}

class _PlanItemSheetState extends State<_PlanItemSheet> {
  AllocationType _type = AllocationType.category;
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  String? _category;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _type = e.type;
      if (e.type == AllocationType.category) {
        _category = e.name;
      } else {
        _nameController.text = e.name;
      }
      _amountController.text = _CreateMonthlyPlanScreenState._plain(e.amount);
    }
    _nameController.addListener(() => setState(() {}));
    _amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  String get _name => _type == AllocationType.category
      ? (_category ?? '')
      : _nameController.text.trim();
  double get _amount =>
      double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;
  double get _overBy => _amount - widget.remaining;
  bool get _canSubmit => _name.isNotEmpty && _amount > 0 && _overBy <= 0.01;

  void _submit() {
    if (!_canSubmit) return;
    Navigator.of(context).pop(_ItemResult.save(SalaryAllocation(
      id: widget.existing?.id ?? const Uuid().v4(),
      name: _name,
      type: _type,
      amount: _amount,
    )));
  }

  String get _hint {
    switch (_type) {
      case AllocationType.category:
        return 'Becomes this category\'s monthly limit on Budgets.';
      case AllocationType.savingsGoal:
        return 'Money you set aside. Not counted as spending.';
      case AllocationType.loan:
        return 'A loan instalment. Not counted as spending.';
      case AllocationType.creditCard:
        return 'Money for your credit card bill. Not counted as spending.';
    }
  }

  String get _nameHint {
    switch (_type) {
      case AllocationType.category:
        return '';
      case AllocationType.savingsGoal:
        return 'e.g. Emergency fund';
      case AllocationType.loan:
        return 'e.g. Car loan';
      case AllocationType.creditCard:
        return 'e.g. Sampath Visa';
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = widget.symbol;
    final remaining = widget.remaining;
    final editing = widget.existing != null;
    final fmt = CurrencyFormatter.format;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: AppUi.card(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        editing ? 'Edit Plan Item' : 'Add to Plan',
                        style: GoogleFonts.inter(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppUi.textPrimary(context)),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cancel',
                      style: AppUi.roundIconStyle(context),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                Text(
                  remaining > 0.5
                      ? '${fmt(remaining, symbol: symbol)} left to plan'
                      : 'Nothing left to plan',
                  style: GoogleFonts.inter(
                      fontSize: 14, color: AppUi.textSecondary(context)),
                ),
                const SizedBox(height: 22),
                const _FieldLabel('Type'),
                _TypeChoices(
                  selected: _type,
                  onChanged: (t) => setState(() {
                    if (t == _type) return;
                    _type = t;
                    _nameController.clear();
                    _category = null;
                  }),
                ),
                const SizedBox(height: 10),
                Text(_hint,
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        height: 1.4,
                        color: AppUi.textSecondary(context))),
                const SizedBox(height: 22),
                _FieldLabel(
                    _type == AllocationType.category ? 'Category' : 'Name'),
                if (_type == AllocationType.category)
                  _CategoryChoices(
                    selected: _category,
                    onChanged: (c) => setState(() => _category = c),
                  )
                else
                  _InputBox(
                    child: TextField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      style: GoogleFonts.inter(
                          fontSize: 16, color: AppUi.textPrimary(context)),
                      decoration: _bare(
                        hintText: _nameHint,
                        hintStyle: GoogleFonts.inter(
                            fontSize: 16, color: AppUi.textHint(context)),
                      ),
                    ),
                  ),
                const SizedBox(height: 22),
                const _FieldLabel('Amount'),
                _InputBox(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(symbol,
                          style: GoogleFonts.inter(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: AppUi.textHint(context))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _amountController,
                          autofocus: !editing &&
                              _type != AllocationType.category,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}')),
                            LengthLimitingTextInputFormatter(12),
                          ],
                          style: GoogleFonts.inter(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: AppUi.textPrimary(context)),
                          decoration: _bare(
                            hintText: '0',
                            hintStyle: GoogleFonts.inter(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: AppUi.textHint(context)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_overBy > 0.01)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_rounded,
                            size: 18, color: AppColors.expense),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            remaining > 0.5
                                ? 'That\'s ${fmt(_overBy, symbol: symbol)} more '
                                    'than you have left. Lower it or raise '
                                    'your salary.'
                                : 'Your salary is fully planned. Lower '
                                    'another item or raise your salary first.',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                                color: PlanUi.errorText(context)),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (remaining > 0.5 && (_amount - remaining).abs() > 0.01)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => _amountController.text =
                          _CreateMonthlyPlanScreenState._plain(remaining),
                      style: TextButton.styleFrom(
                        foregroundColor: AppUi.textPrimary(context),
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      child: Text(
                          'Use all ${fmt(remaining, symbol: symbol)}',
                          style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline)),
                    ),
                  ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _canSubmit ? _submit : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppUi.raised(context),
                      disabledForegroundColor: AppUi.textHint(context),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(editing ? 'Save Changes' : 'Add to Plan',
                        style: GoogleFonts.inter(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
                if (editing) ...[
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton(
                      onPressed: () =>
                          Navigator.of(context).pop(const _ItemResult.remove()),
                      style: TextButton.styleFrom(
                        foregroundColor: PlanUi.errorText(context),
                        minimumSize: const Size(44, 48),
                      ),
                      child: Text('Remove from Plan',
                          style: GoogleFonts.inter(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(text,
          style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppUi.textSecondary(context))),
    );
  }
}

class _InputBox extends StatelessWidget {
  final Widget child;
  const _InputBox({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class _TypeChoices extends StatelessWidget {
  final AllocationType selected;
  final void Function(AllocationType) onChanged;
  const _TypeChoices({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    // Four across normally; two across when the text is large.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final cols = scale > 1.3 ? 2 : 4;
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 8 * (cols - 1)) / cols;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in AllocationType.values)
            SizedBox(
              width: w,
              child: _ChoiceTile(
                selected: t == selected,
                onTap: () => onChanged(t),
                semanticLabel: PlanUi.choiceLabel(t),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(t.icon, color: t.color, size: 24),
                    const SizedBox(height: 6),
                    Text(PlanUi.choiceLabel(t),
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context))),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}

class _CategoryChoices extends StatelessWidget {
  final String? selected;
  final void Function(String) onChanged;
  const _CategoryChoices({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cats = context
        .watch<CategoryProvider>()
        .categoriesForType(CategoryType.expense);
    final missing =
        selected != null && !cats.any((c) => c.name == selected);
    if (cats.isEmpty && !missing) {
      return Text(
        'No expense categories yet. Add some in More → Categories.',
        style: GoogleFonts.inter(
            fontSize: 14, color: AppUi.textSecondary(context)),
      );
    }
    Widget chip(String name, IconData icon, Color color) => _ChoiceTile(
          selected: name == selected,
          onTap: () => onChanged(name),
          semanticLabel: name,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          radius: 22,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(name,
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppUi.textPrimary(context))),
              ),
            ],
          ),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (missing)
          chip(selected!, AllocationType.category.icon,
              AllocationType.category.color),
        for (final c in cats) chip(c.name, c.icon, c.color),
      ],
    );
  }
}

/// Neutral selectable tile: raised fill, and a strong outline when chosen
/// (the outline, not a colour fill, marks the choice).
class _ChoiceTile extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final String semanticLabel;
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  const _ChoiceTile({
    required this.selected,
    required this.onTap,
    required this.semanticLabel,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: AppUi.raised(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(
            color: selected ? AppUi.textPrimary(context) : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(padding: padding, child: Center(
              widthFactor: 1,
              child: child,
            )),
          ),
        ),
      ),
    );
  }
}

/// A plain text field look: no box, fill or outline from the app theme.
InputDecoration _bare({String? hintText, TextStyle? hintStyle}) =>
    InputDecoration(
      isCollapsed: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      hintText: hintText,
      hintStyle: hintStyle,
    );
