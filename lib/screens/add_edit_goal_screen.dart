import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/goal_model.dart';
import '../models/wallet_model.dart';
import '../providers/goal_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// Create or edit a savings goal.
///
/// Built like the other add screens (big amount, then divider rows), with
/// one thing of its own: a live plan line that turns the amount and date
/// into "save X a month", so people see whether the goal is realistic while
/// they set it, not after.
class AddEditGoalScreen extends StatefulWidget {
  final GoalModel? editGoal;

  const AddEditGoalScreen({super.key, this.editGoal});

  @override
  State<AddEditGoalScreen> createState() => _AddEditGoalScreenState();
}

class _AddEditGoalScreenState extends State<AddEditGoalScreen> {
  final _nameController = TextEditingController();
  final _targetController = TextEditingController();
  final _savedController = TextEditingController();
  final _noteController = TextEditingController();
  final _targetFocus = FocusNode();
  final _savedFocus = FocusNode();

  late DateTime _targetDate;

  /// Days from today for the chosen preset; null when a date was picked.
  int? _datePreset;
  late String _category;
  String? _walletName;
  bool _showSaved = false;
  bool _isSaving = false;

  static const _presets = <(int, String)>[
    (90, '3 Months'),
    (180, '6 Months'),
    (365, '1 Year'),
    (730, '2 Years'),
  ];

  bool get _isEditing => widget.editGoal != null;

  @override
  void initState() {
    super.initState();
    _category = GoalCategory.all.first.name;
    _datePreset = 180;
    _targetDate = _today.add(const Duration(days: 180));

    final g = widget.editGoal;
    if (g != null) {
      _nameController.text = g.name;
      _targetController.text = _plain(g.targetAmount);
      if (g.savedAmount > 0) {
        _savedController.text = _plain(g.savedAmount);
        _showSaved = true;
      }
      _noteController.text = g.note ?? '';
      _targetDate = g.targetDate;
      _datePreset = null;
      _category = g.categoryName;
      _walletName =
          (g.walletName == null || g.walletName!.isEmpty) ? null : g.walletName;
    }
    for (final c in [_nameController, _targetController, _savedController]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _savedController.dispose();
    _noteController.dispose();
    _targetFocus.dispose();
    _savedFocus.dispose();
    super.dispose();
  }

  // ── Values ─────────────────────────────────────────────────────────────────

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  double? get _target {
    final v = double.tryParse(_targetController.text.trim());
    return (v == null || v <= 0) ? null : v;
  }

  double get _saved =>
      _showSaved ? (double.tryParse(_savedController.text.trim()) ?? 0) : 0;

  int get _daysLeft => _dayOnly(_targetDate).difference(_today).inDays;

  /// New goals need a future date; an existing goal may keep a past one.
  String? get _dateError => !_isEditing && _daysLeft <= 0
      ? 'Pick a date after today so there is time to save.'
      : null;

  /// The typed name, or the chosen goal type when the name is left empty.
  String get _goalName {
    final typed = _nameController.text.trim();
    return typed.isNotEmpty ? typed : _cat.name;
  }

  bool get _canSave => _target != null && _dateError == null;

  GoalCategory get _cat =>
      GoalCategory.findByName(_category) ?? GoalCategory.fallback;

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    final target = _target;
    if (target == null || _isSaving) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      final provider = context.read<GoalProvider>();
      final note = _noteController.text.trim();
      final goal = GoalModel(
        id: widget.editGoal?.id,
        name: _goalName,
        targetAmount: target,
        savedAmount: _saved,
        targetDate: _targetDate,
        categoryName: _category,
        note: note.isEmpty ? null : note,
        createdAt: widget.editGoal?.createdAt ?? DateTime.now(),
        walletName: _walletName,
      );
      if (_isEditing) {
        await provider.updateGoal(goal);
      } else {
        await provider.addGoal(goal);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text("Couldn't save this goal. $e",
            style: GoogleFonts.inter(fontSize: 14)),
      ));
    }
  }

  void _pickCategory(GoalCategory c) {
    HapticFeedback.selectionClick();
    final name = _nameController.text.trim();
    // An empty name already shows the type as its hint. If the name is
    // still the previous type's name, follow the new type.
    final followsType = GoalCategory.all.any((x) => x.name == name);
    setState(() => _category = c.name);
    if (followsType) {
      final next = c.name == 'Other' ? '' : c.name;
      _nameController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  void _setPreset(int days) {
    HapticFeedback.selectionClick();
    setState(() {
      _datePreset = days;
      _targetDate = _today.add(Duration(days: days));
    });
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final first = _isEditing && _targetDate.isBefore(_today)
        ? _dayOnly(_targetDate)
        : _today.add(const Duration(days: 1));
    final last = DateTime(2050, 12, 31);
    var initial = _targetDate;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: AppColors.primary,
                onPrimary: Colors.white,
              ),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    final days = _dayOnly(picked).difference(_today).inDays;
    setState(() {
      _targetDate = picked;
      _datePreset = _presets.any((p) => p.$1 == days) ? days : null;
    });
  }

  Future<void> _pickWallet(String symbol) async {
    FocusScope.of(context).unfocus();
    final wallets = context.read<WalletProvider>().wallets;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => FormSheet(
        title: 'Account',
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final w in wallets)
                FormSheetOption(
                  icon: WalletIconHelper.fromCodePoint(w.iconCodePoint),
                  color: Color(w.colorValue),
                  title: w.name,
                  subtitle: CurrencyFormatter.format(w.balance, symbol: symbol),
                  selected: w.name == _walletName,
                  onTap: () => Navigator.pop(sheetContext, w.name),
                ),
              FormSheetOption(
                icon: Icons.link_off_rounded,
                color: AppUi.textSecondary(context),
                title: 'No Account',
                subtitle: 'Choose an account each time you add savings',
                selected: _walletName == null,
                onTap: () => Navigator.pop(sheetContext, ''),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _walletName = picked.isEmpty ? null : picked);
  }

  void _openSaved() {
    setState(() => _showSaved = true);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _savedFocus.requestFocus());
  }

  static String _dayLabel(DateTime d) =>
      DateFormat('EEE, d MMM yyyy').format(d);

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final divider =
        Divider(height: 1, thickness: 1, color: AppUi.border(context));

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
          _isEditing ? 'Edit Goal' : 'New Goal',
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
        children: [
          _TargetHero(
            symbol: symbol,
            controller: _targetController,
            focusNode: _targetFocus,
            autofocus: !_isEditing,
          ),
          divider,
          _NameRow(
            controller: _nameController,
            category: _cat,
          ),
          _CategoryStrip(selected: _category, onPick: _pickCategory),
          divider,
          FormPickerRow(
            leading: Icons.flag_rounded,
            label: 'Reach it by',
            value: _dayLabel(_targetDate),
            onTap: _pickDate,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _presets)
                  FormPill(
                    label: p.$2,
                    selected: _datePreset == p.$1,
                    onTap: () => _setPreset(p.$1),
                  ),
                FormPill(
                  label: 'Other Date',
                  icon: Icons.calendar_month_rounded,
                  selected: _datePreset == null,
                  onTap: _pickDate,
                ),
              ],
            ),
          ),
          if (_dateError != null) FormErrorText(_dateError!),
          divider,
          if (_showSaved) ...[
            _SavedRow(
              symbol: symbol,
              controller: _savedController,
              focusNode: _savedFocus,
            ),
            const FormHintText(
              "Money you've already put aside. This doesn't change your "
              'account balances.',
              padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
            ),
          ] else
            _AddRow(
              label: "Add money you've already saved",
              onTap: _openSaved,
            ),
          divider,
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: _PlanCard(
              target: _target,
              saved: _saved,
              targetDate: _targetDate,
              daysLeft: _daysLeft,
              symbol: symbol,
            ),
          ),
          divider,
          FormPickerRow(
            leading: Icons.account_balance_wallet_rounded,
            label: 'Account',
            value: _walletName ?? 'No account',
            muted: _walletName == null,
            onTap: () => _pickWallet(symbol),
          ),
          FormHintText(
            _walletName == null
                ? 'Where you keep the money for this goal (optional).'
                : 'Suggested when you add savings to this goal.',
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          ),
          divider,
          _NoteRow(controller: _noteController),
          divider,
          const SizedBox(height: 24),
        ],
      ),
      bottomNavigationBar: FormSaveButton(
        label: _isEditing ? 'Save Changes' : 'Create Goal',
        enabled: _canSave,
        busy: _isSaving,
        onPressed: _save,
      ),
    );
  }
}

// ── Rows ────────────────────────────────────────────────────────────────────

class _TargetHero extends StatelessWidget {
  final String symbol;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;

  const _TargetHero({
    required this.symbol,
    required this.controller,
    required this.focusNode,
    required this.autofocus,
  });

  @override
  Widget build(BuildContext context) {
    final big = GoogleFonts.inter(
      fontSize: 56,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.5,
      color: AppUi.textPrimary(context),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                ExcludeSemantics(
                  child: Text(symbol,
                      style: big.copyWith(color: AppUi.textHint(context))),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: IntrinsicWidth(
                    child: Semantics(
                      label: 'Goal amount in $symbol',
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: autofocus,
                        style: big,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}')),
                          LengthLimitingTextInputFormatter(12),
                        ],
                        decoration: bareInput(
                          hintText: '0',
                          hintStyle:
                              big.copyWith(color: AppUi.textHint(context)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'How much do you need?',
              style: GoogleFonts.inter(
                  fontSize: 15, color: AppUi.textSecondary(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  final TextEditingController controller;
  final GoalCategory category;

  const _NameRow({required this.controller, required this.category});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: category.color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(category.icon, color: category.color, size: 26),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Saving for',
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
                const SizedBox(height: 2),
                Semantics(
                  label: 'Goal name',
                  child: TextField(
                    controller: controller,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    maxLength: 40,
                    style: GoogleFonts.inter(
                        fontSize: 18, color: AppUi.textPrimary(context)),
                    decoration: bareInput(
                      counterText: '',
                      hintText: category.name == 'Other'
                          ? 'Name, like "New laptop"'
                          : category.name,
                      hintStyle: GoogleFonts.inter(
                          fontSize: 18, color: AppUi.textHint(context)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear name',
              icon: Icon(Icons.close_rounded,
                  color: AppUi.textSecondary(context)),
              onPressed: controller.clear,
            ),
        ],
      ),
    );
  }
}

/// Goal types as one-tap choices; picking one also fills an empty name.
class _CategoryStrip extends StatelessWidget {
  final String selected;
  final ValueChanged<GoalCategory> onPick;

  const _CategoryStrip({required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in GoalCategory.all)
            _CategoryTile(
              category: c,
              selected: c.name == selected,
              onTap: () => onPick(c),
            ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final GoalCategory category;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ring = AppUi.textPrimary(context);
    return Semantics(
      button: true,
      selected: selected,
      label: category.name,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 96,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: selected
                        ? category.color.withValues(alpha: 0.18)
                        : AppUi.raised(context),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? ring : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Icon(category.icon,
                      size: 24,
                      color: selected
                          ? category.color
                          : AppUi.textSecondary(context)),
                ),
                const SizedBox(height: 6),
                Text(
                  category.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? AppUi.textPrimary(context)
                        : AppUi.textSecondary(context),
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

class _SavedRow extends StatelessWidget {
  final String symbol;
  final TextEditingController controller;
  final FocusNode focusNode;

  const _SavedRow({
    required this.symbol,
    required this.controller,
    required this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final style =
        GoogleFonts.inter(fontSize: 18, color: AppUi.textPrimary(context));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Row(
        children: [
          const FormRowIcon(Icons.savings_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Already saved',
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    ExcludeSemantics(
                      child: Text('$symbol ',
                          style:
                              style.copyWith(color: AppUi.textHint(context))),
                    ),
                    Expanded(
                      child: Semantics(
                        label: 'Already saved, in $symbol',
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          style: style,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}')),
                            LengthLimitingTextInputFormatter(12),
                          ],
                          decoration: bareInput(
                            hintText: '0',
                            hintStyle:
                                style.copyWith(color: AppUi.textHint(context)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The live plan: how much to put aside each month (or week, for short
/// goals) to reach the amount by the date.
class _PlanCard extends StatelessWidget {
  final double? target;
  final double saved;
  final DateTime targetDate;
  final int daysLeft;
  final String symbol;

  const _PlanCard({
    required this.target,
    required this.saved,
    required this.targetDate,
    required this.daysLeft,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final String headline;
    String? detail;
    final date = DateFormat('d MMM yyyy').format(targetDate);
    final t = target;

    if (t == null) {
      icon = Icons.insights_rounded;
      headline = 'Your plan shows here';
      detail = 'Enter how much you need to see what to save each month.';
    } else if (saved >= t) {
      icon = Icons.check_circle_rounded;
      headline = "You've already saved enough";
      detail = 'Lower the saved amount if you still want to track it.';
    } else if (daysLeft <= 0) {
      icon = Icons.event_busy_rounded;
      headline = '${CurrencyFormatter.format(t - saved, symbol: symbol)} to go';
      detail = 'The date has passed. Pick a later date for a new plan.';
    } else {
      final left = t - saved;
      final String every;
      final double each;
      if (daysLeft < 60) {
        final weeks = daysLeft / 7;
        each = left / (weeks < 1 ? 1 : weeks);
        every = 'a week';
      } else {
        final months = daysLeft / 30.4375;
        each = left / months;
        every = 'a month';
      }
      icon = Icons.trending_up_rounded;
      headline =
          'Save ${CurrencyFormatter.format(each.ceilToDouble(), symbol: symbol)} $every';
      detail = 'to reach ${CurrencyFormatter.format(t, symbol: symbol)} by '
          '$date · $daysLeft ${daysLeft == 1 ? 'day' : 'days'} to go';
    }

    final done = t != null && saved >= t;
    return Semantics(
      liveRegion: true,
      label: '$headline. $detail',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppUi.raised(context),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon,
                size: 24,
                color: done
                    ? AppColors.income
                    : (t == null
                        ? AppUi.textSecondary(context)
                        : AppColors.primary)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(headline,
                      style: GoogleFonts.inter(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: t == null
                              ? AppUi.textSecondary(context)
                              : AppUi.textPrimary(context))),
                  const SizedBox(height: 4),
                  Text(detail,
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
    );
  }
}

class _AddRow extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _AddRow({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              const FormRowIcon(Icons.add_rounded),
              const SizedBox(width: 16),
              Expanded(
                child: Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 16, color: AppUi.textPrimary(context))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  final TextEditingController controller;
  const _NoteRow({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          const FormRowIcon(Icons.notes_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: 120,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context)),
              decoration: bareInput(
                counterText: '',
                hintText: 'Note (optional)',
                hintStyle: GoogleFonts.inter(
                    fontSize: 16, color: AppUi.textHint(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
