import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'categories_screen.dart';

/// Add or edit an expense or an income.
///
/// Built like the other add screens: a type switch, a big amount in the
/// chosen currency, then divider rows that open sheets. Save stays disabled
/// until there is an amount and a category, so nothing has to be reported
/// after the tap.
class AddTransactionScreen extends StatefulWidget {
  final TransactionType initialType;
  final TransactionModel? editTransaction;
  final double? initialAmount;
  final String? initialCategory;

  /// Account to start with (e.g. when adding from an account's page).
  final String? initialWalletName;

  const AddTransactionScreen({
    super.key,
    required this.initialType,
    this.editTransaction,
    this.initialAmount,
    this.initialCategory,
    this.initialWalletName,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _amountFocus = FocusNode();
  final _noteFocus = FocusNode();

  late TransactionType _type;
  String? _category;
  String _walletName = '';
  late DateTime _date;
  bool _isSaving = false;

  bool get _isEditing => widget.editTransaction != null;
  bool get _isExpense => _type == TransactionType.expense;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _date = DateTime.now();

    final tx = widget.editTransaction;
    if (tx != null) {
      _type = tx.type;
      _amountController.text = _plain(tx.amount);
      _noteController.text = tx.note ?? '';
      _category = tx.category;
      _date = tx.date;
      _walletName = tx.walletName;
    } else {
      final amt = widget.initialAmount;
      if (amt != null && amt > 0) _amountController.text = _plain(amt);
      final cat = widget.initialCategory;
      if (cat != null && cat.isNotEmpty) _category = cat;
      _walletName = widget.initialWalletName ?? '';
    }

    _amountController.addListener(_refresh);
    _noteController.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _amountFocus.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  // ── Values ─────────────────────────────────────────────────────────────────

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  double? get _amount {
    final v = double.tryParse(_amountController.text.trim());
    return (v == null || v <= 0) ? null : v;
  }

  CategoryType get _catType =>
      _isExpense ? CategoryType.expense : CategoryType.income;

  bool get _canSave => _amount != null && _category != null;

  // ── Actions ────────────────────────────────────────────────────────────────

  void _setType(TransactionType t) {
    if (t == _type) return;
    setState(() {
      _type = t;
      final cats = context.read<CategoryProvider>().categoriesForType(_catType);
      if (!cats.any((c) => c.name == _category)) _category = null;
    });
  }

  Future<void> _pickCategory() async {
    FocusScope.of(context).unfocus();
    final cats = context.read<CategoryProvider>().categoriesForType(_catType);
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => FormSheet(
        title: 'Category',
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final c in cats)
                FormSheetOption(
                  icon: c.icon,
                  color: c.color,
                  title: c.name,
                  selected: c.name == _category,
                  onTap: () => Navigator.pop(sheetContext, c.name),
                ),
              FormSheetOption(
                icon: Icons.tune_rounded,
                color: AppUi.textSecondary(context),
                title: 'Manage Categories',
                subtitle: 'Add, rename or hide categories',
                selected: false,
                onTap: () => Navigator.pop(sheetContext, ''),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked.isEmpty) {
      await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => CategoriesScreen(initialType: _catType)),
      );
      if (mounted) setState(() {});
      return;
    }
    setState(() => _category = picked);
  }

  Future<void> _pickWallet(String symbol) async {
    FocusScope.of(context).unfocus();
    final wallets = context.read<WalletProvider>().wallets;
    if (wallets.isEmpty) return;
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
                  icon: w.icon,
                  color: w.color,
                  title: w.name,
                  subtitle: CurrencyFormatter.format(w.balance, symbol: symbol),
                  selected: w.name == _walletName,
                  onTap: () => Navigator.pop(sheetContext, w.name),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _walletName = picked);
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final first = DateTime(2020);
    final initial = _date.isAfter(now)
        ? now
        : (_date.isBefore(first) ? first : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      // Keep the time of day so the entry stays in order with others.
      _date = DateTime(picked.year, picked.month, picked.day, _date.hour,
          _date.minute, _date.second);
    });
  }

  void _useNote(String note) {
    _noteController.value = TextEditingValue(
      text: note,
      selection: TextSelection.collapsed(offset: note.length),
    );
    FocusScope.of(context).unfocus();
  }

  Future<void> _save() async {
    final amount = _amount;
    final category = _category;
    if (amount == null || category == null || _isSaving) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);

    final provider = context.read<TransactionProvider>();
    final wallets = context.read<WalletProvider>();
    final old = widget.editTransaction;
    final note = _noteController.text.trim();

    try {
      final tx = TransactionModel(
        id: old?.id,
        title: category,
        amount: amount,
        type: _type,
        category: category,
        date: _date,
        note: note.isEmpty ? null : note,
        walletName: _walletName,
        // Keep the source SMS when editing an auto-captured transaction.
        smsBody: old?.smsBody,
      );

      if (old != null) {
        await provider.updateTransaction(tx);
        // Take the old amount back out of its account, then apply the new
        // one, so changing the account or the type moves the money too.
        await _applyToWallet(wallets, old.walletName, old.type, -old.amount);
        await _applyToWallet(wallets, _walletName, _type, amount);
      } else {
        await provider.addTransaction(tx);
        await _applyToWallet(wallets, _walletName, _type, amount);
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text("Couldn't save this transaction. $e",
            style: GoogleFonts.inter(fontSize: 14)),
      ));
    }
  }

  /// Adds [amount] to the account as income, or takes it out as an expense.
  /// A negative amount undoes an earlier one.
  static Future<void> _applyToWallet(WalletProvider wallets, String name,
      TransactionType type, double amount) async {
    if (name.isEmpty || amount == 0) return;
    final i = wallets.wallets.indexWhere((w) => w.name == name);
    if (i < 0) return;
    final w = wallets.wallets[i];
    final change = type == TransactionType.income ? amount : -amount;
    await wallets.updateWallet(w.copyWith(balance: w.balance + change));
  }

  // ── Labels ─────────────────────────────────────────────────────────────────

  static String _dayLabel(DateTime d) {
    final diff = _dayOnly(d).difference(_dayOnly(DateTime.now())).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    return DateFormat('EEE, d MMM yyyy').format(d);
  }

  String get _heroCaption {
    final c = _category;
    if (c == null) {
      return _isExpense ? 'How much did you spend?' : 'How much came in?';
    }
    return _isExpense ? 'Spent on $c' : 'Income from $c';
  }

  String get _title {
    if (_isEditing) return _isExpense ? 'Edit Expense' : 'Edit Income';
    return _isExpense ? 'Add Expense' : 'Add Income';
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final wallets = context.watch<WalletProvider>().wallets;
    final categories =
        context.watch<CategoryProvider>().categoriesForType(_catType);
    final divider =
        Divider(height: 1, thickness: 1, color: AppUi.border(context));

    // Fall back to the first account when the chosen one no longer exists.
    if (wallets.isEmpty) {
      _walletName = '';
    } else if (!wallets.any((w) => w.name == _walletName)) {
      _walletName = wallets.first.name;
    }

    AppCategory? category;
    for (final c in categories) {
      if (c.name == _category) category = c;
    }

    final notes = context
        .read<TransactionProvider>()
        .allTransactions
        .where((t) => t.type == _type)
        .map((t) => t.note?.trim() ?? '')
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        title: Text(
          _title,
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
          if (!_isEditing)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: FormSegmented<TransactionType>(
                options: const [
                  (TransactionType.expense, 'Expense'),
                  (TransactionType.income, 'Income'),
                ],
                selected: _type,
                onChanged: _setType,
              ),
            ),
          _AmountHero(
            symbol: symbol,
            controller: _amountController,
            focusNode: _amountFocus,
            autofocus: !_isEditing && widget.initialAmount == null,
            caption: _heroCaption,
          ),
          divider,
          _CategoryRow(
            category: category,
            fallbackName: _category,
            onTap: _pickCategory,
          ),
          divider,
          FormPickerRow(
            leading: Icons.calendar_today_rounded,
            label: 'Date',
            value: _dayLabel(_date),
            onTap: _pickDate,
          ),
          divider,
          FormPickerRow(
            leading: Icons.account_balance_wallet_rounded,
            label: _isExpense ? 'Paid from' : 'Paid into',
            value: _walletName.isEmpty ? 'No accounts yet' : _walletName,
            muted: _walletName.isEmpty,
            onTap: () => _pickWallet(symbol),
          ),
          if (_walletName.isEmpty)
            const FormHintText(
                'Add an account from the Accounts tab to track its balance',
                padding: EdgeInsets.fromLTRB(20, 0, 20, 16)),
          divider,
          _NoteRow(
            controller: _noteController,
            focusNode: _noteFocus,
            hint: _isExpense
                ? 'What was it for? (optional)'
                : 'Where did it come from? (optional)',
          ),
          _NoteSuggestions(
            notes: notes,
            query: _noteController.text.trim(),
            onPick: _useNote,
          ),
          divider,
          const SizedBox(height: 24),
        ],
      ),
      bottomNavigationBar: FormSaveButton(
        label: _isEditing
            ? 'Save Changes'
            : (_isExpense ? 'Save Expense' : 'Save Income'),
        enabled: _canSave,
        busy: _isSaving,
        onPressed: _save,
      ),
    );
  }
}

// ── Rows ────────────────────────────────────────────────────────────────────

class _AmountHero extends StatelessWidget {
  final String symbol;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final String caption;

  const _AmountHero({
    required this.symbol,
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final big = GoogleFonts.inter(
      fontSize: 56,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.5,
      color: AppUi.textPrimary(context),
      fontFeatures: const [FontFeature.tabularFigures()],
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
                      label: 'Amount in $symbol',
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: autofocus,
                        style: big,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}')),
                          LengthLimitingTextInputFormatter(12),
                        ],
                        decoration: bareInput(
                            hintText: '0',
                            hintStyle:
                                big.copyWith(color: AppUi.textHint(context))),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              caption,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 15, color: AppUi.textSecondary(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Category picker row. Once chosen, the round icon takes the category's
/// own icon and colour, the one place colour appears on this form.
class _CategoryRow extends StatelessWidget {
  final AppCategory? category;
  final String? fallbackName;
  final VoidCallback onTap;

  const _CategoryRow({
    required this.category,
    required this.fallbackName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = category;
    final name = c?.name ?? fallbackName;
    return Semantics(
      button: true,
      label: 'Category, ${name ?? 'not chosen'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              if (c == null)
                const FormRowIcon(Icons.category_rounded)
              else
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: c.color.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(c.icon, color: c.color, size: 24),
                ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Category',
                        style: GoogleFonts.inter(
                            fontSize: 14, color: AppUi.textSecondary(context))),
                    const SizedBox(height: 2),
                    Text(
                      name ?? 'Choose a category',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        color: name == null
                            ? AppUi.textHint(context)
                            : AppUi.textPrimary(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more_rounded,
                  color: AppUi.textSecondary(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;

  const _NoteRow({
    required this.controller,
    required this.focusNode,
    required this.hint,
  });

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
              focusNode: focusNode,
              maxLength: 120,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context)),
              decoration: bareInput(
                counterText: '',
                hintText: hint,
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

/// Earlier notes that match what is being typed, as one-tap choices.
class _NoteSuggestions extends StatelessWidget {
  final List<String> notes;
  final String query;
  final ValueChanged<String> onPick;

  const _NoteSuggestions({
    required this.notes,
    required this.query,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    if (q.isEmpty || notes.any((n) => n.toLowerCase() == q)) {
      return const SizedBox.shrink();
    }
    final matches =
        notes.where((n) => n.toLowerCase().contains(q)).take(6).toList();
    if (matches.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        children: [
          for (final n in matches) ...[
            FormPill(
              label: n,
              icon: Icons.history_rounded,
              selected: false,
              onTap: () => onPick(n),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
