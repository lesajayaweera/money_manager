import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/lend_borrow_model.dart';
import '../models/wallet_model.dart';
import '../providers/lend_borrow_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// Add or edit money you lent to someone or borrowed from someone.
///
/// Built like the other add screens: a type switch, a big amount, then
/// divider rows. Choices are offered before typing wherever possible
/// (people you have lent to before, pay-back presets, account sheet) and
/// mistakes are shown inline while you type instead of after tapping Save.
class AddLendBorrowScreen extends StatefulWidget {
  final LendBorrowType initialType;
  final LendBorrowModel? editEntry;

  const AddLendBorrowScreen({
    super.key,
    this.initialType = LendBorrowType.lent,
    this.editEntry,
  });

  @override
  State<AddLendBorrowScreen> createState() => _AddLendBorrowScreenState();
}

class _AddLendBorrowScreenState extends State<AddLendBorrowScreen> {
  final _personController = TextEditingController();
  final _amountController = TextEditingController();
  final _paidBackController = TextEditingController();
  final _noteController = TextEditingController();
  final _amountFocus = FocusNode();
  final _paidBackFocus = FocusNode();

  late LendBorrowType _type;
  late DateTime _date;
  late DateTime _dueDate;

  /// Days between the date and the pay-back date when one of the presets is
  /// chosen; null when a specific pay-back date was picked.
  int? _dueDays;
  bool _paidInFull = false;
  bool _showPaidBack = false;
  String? _walletName;
  bool _isSaving = false;

  static const _duePresets = <(int, String)>[
    (7, '1 Week'),
    (14, '2 Weeks'),
    (30, '1 Month'),
    (90, '3 Months'),
  ];

  bool get _isEditing => widget.editEntry != null;
  bool get _isLent => _type == LendBorrowType.lent;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _date = DateTime.now();
    _dueDays = 30;
    _dueDate = _dayOnly(_date).add(const Duration(days: 30));

    final e = widget.editEntry;
    if (e != null) {
      _type = e.type;
      _personController.text = e.personName;
      _amountController.text = _plain(e.amount);
      if (e.accumulatedAmount > 0) {
        _paidBackController.text = _plain(e.accumulatedAmount);
        _showPaidBack = true;
      }
      _noteController.text = e.note ?? '';
      _date = e.date;
      _dueDate = e.dueDate;
      final days = _dayOnly(e.dueDate).difference(_dayOnly(e.date)).inDays;
      _dueDays = _duePresets.any((p) => p.$1 == days) ? days : null;
      _paidInFull = e.status == LendBorrowStatus.paid;
      _walletName =
          (e.walletName == null || e.walletName!.isEmpty) ? null : e.walletName;
    }

    for (final c in [
      _personController,
      _amountController,
      _paidBackController
    ]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _personController.dispose();
    _amountController.dispose();
    _paidBackController.dispose();
    _noteController.dispose();
    _amountFocus.dispose();
    _paidBackFocus.dispose();
    super.dispose();
  }

  // ── Values and validation ──────────────────────────────────────────────────

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  double? get _amount {
    final v = double.tryParse(_amountController.text.trim());
    return (v == null || v <= 0) ? null : v;
  }

  double get _paidBack => _showPaidBack
      ? (double.tryParse(_paidBackController.text.trim()) ?? 0)
      : 0;

  String get _person => _personController.text.trim();

  String? _paidBackError(String symbol) {
    final amount = _amount;
    if (amount == null || _paidBack <= amount) return null;
    return 'This is more than the ${CurrencyFormatter.format(amount, symbol: symbol)} '
        '${_isLent ? 'you lent' : 'you borrowed'}. Lower it to save.';
  }

  String? get _dueError => _dayOnly(_dueDate).isBefore(_dayOnly(_date))
      ? 'The pay-back date is before the ${_isLent ? 'lending' : 'borrowing'} '
          'date. Pick a later date.'
      : null;

  bool _canSave(String symbol) =>
      _person.isNotEmpty &&
      _amount != null &&
      _paidBackError(symbol) == null &&
      _dueError == null;

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    final amount = _amount;
    if (amount == null || _isSaving) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      final provider = context.read<LendBorrowProvider>();
      final txProvider = context.read<TransactionProvider>();
      final walletProvider = context.read<WalletProvider>();
      final note = _noteController.text.trim();
      final entry = LendBorrowModel(
        id: widget.editEntry?.id,
        type: _type,
        personName: _person,
        amount: amount,
        date: _date,
        dueDate: _dueDate,
        note: note.isEmpty ? null : note,
        status: _paidInFull ? LendBorrowStatus.paid : LendBorrowStatus.pending,
        walletName: _walletName,
        accumulatedAmount: _paidBack,
        // Keep the links to the transactions this entry already created.
        transactionId: widget.editEntry?.transactionId,
        settlementTransactionId: widget.editEntry?.settlementTransactionId,
        createdAt: widget.editEntry?.createdAt ?? DateTime.now(),
      );

      if (_isEditing) {
        await provider.updateEntry(entry);
      } else {
        await provider.addEntry(entry);
      }
      if (mounted) {
        await txProvider.loadAll();
        await walletProvider.loadWallets();
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text("Couldn't save this entry. $e",
            style: GoogleFonts.inter(fontSize: 14)),
      ));
    }
  }

  void _setType(LendBorrowType t) {
    if (t == _type) return;
    HapticFeedback.selectionClick();
    setState(() => _type = t);
  }

  void _usePerson(String name) {
    _personController.value = TextEditingValue(
      text: name,
      selection: TextSelection.collapsed(offset: name.length),
    );
    if (_amount == null) {
      _amountFocus.requestFocus();
    } else {
      FocusScope.of(context).unfocus();
    }
  }

  Future<DateTime?> _showPicker(DateTime initial) {
    FocusScope.of(context).unfocus();
    final first = DateTime(2015);
    final last = DateTime(2040, 12, 31);
    final safe = initial.isBefore(first)
        ? first
        : (initial.isAfter(last) ? last : initial);
    return showDatePicker(
      context: context,
      initialDate: safe,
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
  }

  Future<void> _pickDate() async {
    final picked = await _showPicker(_date);
    if (picked == null) return;
    setState(() {
      // Keep the time of day so the entry stays in order with others.
      _date = DateTime(picked.year, picked.month, picked.day, _date.hour,
          _date.minute, _date.second);
      if (_dueDays != null) {
        _dueDate = _dayOnly(_date).add(Duration(days: _dueDays!));
      }
    });
  }

  Future<void> _pickDueDate() async {
    final picked = await _showPicker(_dueDate);
    if (picked == null) return;
    final days = _dayOnly(picked).difference(_dayOnly(_date)).inDays;
    setState(() {
      _dueDate = picked;
      _dueDays = _duePresets.any((p) => p.$1 == days) ? days : null;
    });
  }

  void _setDuePreset(int days) {
    HapticFeedback.selectionClick();
    setState(() {
      _dueDays = days;
      _dueDate = _dayOnly(_date).add(Duration(days: days));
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
                title: "Don't Link an Account",
                subtitle: 'No account balance changes',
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

  void _openPaidBack() {
    setState(() => _showPaidBack = true);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _paidBackFocus.requestFocus());
  }

  // ── Labels ─────────────────────────────────────────────────────────────────

  static String _dayLabel(DateTime d) {
    final today = _dayOnly(DateTime.now());
    final diff = _dayOnly(d).difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    if (diff == 1) return 'Tomorrow';
    return DateFormat('EEE, d MMM yyyy').format(d);
  }

  String get _heroCaption {
    if (_person.isEmpty) {
      return _isLent ? 'How much did you lend?' : 'How much did you borrow?';
    }
    return _isLent
        ? 'You lent this to $_person'
        : 'You borrowed this from $_person';
  }

  String get _walletHint {
    if (_walletName == null) {
      return "Your account balances won't change.";
    }
    return _isLent
        ? 'Taken out of $_walletName now. Money paid back goes into it.'
        : 'Added to $_walletName now. Money you pay back comes out of it.';
  }

  String get _paidBackHint {
    if (_isEditing) {
      return 'If you change this, the difference is recorded as a '
          '${_isLent ? 'payment you received' : 'payment you made'}.';
    }
    return _isLent
        ? 'Recorded as money you received back.'
        : 'Recorded as money you paid back.';
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final names = _knownNames(context.watch<LendBorrowProvider>().entries);
    final divider =
        Divider(height: 1, thickness: 1, color: AppUi.border(context));
    final paidBackError = _paidBackError(symbol);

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
          _isEditing ? 'Edit Entry' : 'Lend or Borrow',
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: _TypeSwitch(selected: _type, onChanged: _setType),
          ),
          _AmountHero(
            symbol: symbol,
            controller: _amountController,
            focusNode: _amountFocus,
            autofocus: !_isEditing,
            caption: _heroCaption,
          ),
          divider,
          _PersonRow(
            controller: _personController,
            label: _isLent ? 'Lent to' : 'Borrowed from',
            onSubmitted: () => _amount == null
                ? _amountFocus.requestFocus()
                : FocusScope.of(context).unfocus(),
          ),
          _NameSuggestions(
            names: names,
            query: _person,
            onPick: _usePerson,
          ),
          divider,
          FormPickerRow(
            leading: Icons.calendar_today_rounded,
            label: _isLent ? 'Date lent' : 'Date borrowed',
            value: _dayLabel(_date),
            onTap: _pickDate,
          ),
          divider,
          FormPickerRow(
            leading: Icons.event_available_rounded,
            label: _isLent ? 'They pay you back by' : 'You pay back by',
            value: _dayLabel(_dueDate),
            onTap: _pickDueDate,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _duePresets)
                  FormPill(
                    label: p.$2,
                    selected: _dueDays == p.$1,
                    onTap: () => _setDuePreset(p.$1),
                  ),
                FormPill(
                  label: 'Other Date',
                  icon: Icons.calendar_month_rounded,
                  selected: _dueDays == null,
                  onTap: _pickDueDate,
                ),
              ],
            ),
          ),
          if (_dueError != null) FormErrorText(_dueError!),
          divider,
          FormPickerRow(
            leading: Icons.account_balance_wallet_rounded,
            label: 'Account',
            value: _walletName ?? 'Not linked',
            muted: _walletName == null,
            onTap: () => _pickWallet(symbol),
          ),
          FormHintText(_walletHint,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16)),
          divider,
          if (_showPaidBack) ...[
            _PaidBackRow(
              symbol: symbol,
              controller: _paidBackController,
              focusNode: _paidBackFocus,
              onFill: _amount == null
                  ? null
                  : () => _paidBackController.text = _plain(_amount!),
            ),
            if (paidBackError != null)
              FormErrorText(paidBackError)
            else
              FormHintText(_paidBackHint,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16)),
          ] else
            _AddRow(
              label: _isLent
                  ? 'Add an amount already paid back'
                  : 'Add an amount you already paid back',
              onTap: _openPaidBack,
            ),
          divider,
          if (_isEditing) ...[
            _SwitchRow(
              label: 'Paid back in full',
              value: _paidInFull,
              onChanged: (v) => setState(() => _paidInFull = v),
            ),
            divider,
          ],
          _NoteRow(controller: _noteController),
          divider,
          const SizedBox(height: 24),
        ],
      ),
      bottomNavigationBar: FormSaveButton(
        label: _isEditing ? 'Save Changes' : 'Save Entry',
        enabled: _canSave(symbol),
        busy: _isSaving,
        onPressed: _save,
      ),
    );
  }

  /// People from earlier entries, most recent first, without duplicates.
  static List<String> _knownNames(List<LendBorrowModel> entries) {
    final sorted = [...entries]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final seen = <String>{};
    final names = <String>[];
    for (final e in sorted) {
      final n = e.personName.trim();
      if (n.isNotEmpty && seen.add(n.toLowerCase())) names.add(n);
    }
    return names;
  }
}

// ── Type switch ─────────────────────────────────────────────────────────────

/// Two-segment control: text only, equal widths, with the selection shown by
/// a raised thumb and weight, not by colour.
class _TypeSwitch extends StatelessWidget {
  final LendBorrowType selected;
  final ValueChanged<LendBorrowType> onChanged;

  const _TypeSwitch({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final dark = AppUi.isDark(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final isLent = selected == LendBorrowType.lent;

    Widget segment(LendBorrowType t, String label) {
      final on = t == selected;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(t),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on
                      ? AppUi.textPrimary(context)
                      : AppUi.textSecondary(context),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppUi.card(context) : AppUi.raised(context),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: isLent ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: dark ? AppUi.raised(context) : AppUi.card(context),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: dark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                segment(LendBorrowType.lent, 'I Lent'),
                segment(LendBorrowType.borrowed, 'I Borrowed'),
              ],
            ),
          ),
        ],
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
                        textInputAction: TextInputAction.next,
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

class _PersonRow extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final VoidCallback onSubmitted;

  const _PersonRow({
    required this.controller,
    required this.label,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final name = controller.text.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
      child: Row(
        children: [
          ExcludeSemantics(
            child: name.isEmpty
                ? const FormRowIcon(Icons.person_rounded)
                : Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      name.characters.first.toUpperCase(),
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
                const SizedBox(height: 2),
                Semantics(
                  label: label,
                  child: TextField(
                    controller: controller,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onSubmitted(),
                    maxLength: 40,
                    style: GoogleFonts.inter(
                        fontSize: 18, color: AppUi.textPrimary(context)),
                    decoration: bareInput(
                      counterText: '',
                      hintText: 'Name',
                      hintStyle: GoogleFonts.inter(
                          fontSize: 18, color: AppUi.textHint(context)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (name.isNotEmpty)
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

/// People from earlier entries, as one-tap choices under the name field.
class _NameSuggestions extends StatelessWidget {
  final List<String> names;
  final String query;
  final ValueChanged<String> onPick;

  const _NameSuggestions({
    required this.names,
    required this.query,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    if (names.any((n) => n.toLowerCase() == q)) {
      return const SizedBox(height: 4);
    }
    final matches = names
        .where((n) => q.isEmpty || n.toLowerCase().contains(q))
        .take(8)
        .toList();
    if (matches.isEmpty) return const SizedBox(height: 4);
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

class _PaidBackRow extends StatelessWidget {
  final String symbol;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback? onFill;

  const _PaidBackRow({
    required this.symbol,
    required this.controller,
    required this.focusNode,
    required this.onFill,
  });

  @override
  Widget build(BuildContext context) {
    final style =
        GoogleFonts.inter(fontSize: 18, color: AppUi.textPrimary(context));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
      child: Row(
        children: [
          const FormRowIcon(Icons.payments_rounded),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Paid back so far',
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
                        label: 'Paid back so far, in $symbol',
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
          if (onFill != null)
            TextButton(
              onPressed: onFill,
              child: Text('All of It',
                  style: GoogleFonts.inter(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
        ],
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

class _SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
        child: Row(
          children: [
            const FormRowIcon(Icons.task_alt_rounded),
            const SizedBox(width: 16),
            Expanded(
              child: Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 16, color: AppUi.textPrimary(context))),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.primary,
            ),
          ],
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
                hintText: 'What was it for? (optional)',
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
