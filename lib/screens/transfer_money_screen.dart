import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../models/wallet_model.dart';
import '../providers/settings_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// Move money between two of your own accounts.
///
/// Built like the other add screens: a big amount, then the two accounts
/// with what each will hold afterwards, updated as you type. A swap button
/// flips the direction, and the button stays disabled until the move is
/// possible, so nothing fails after the tap.
class TransferMoneyScreen extends StatefulWidget {
  final WalletModel? fromWallet;
  const TransferMoneyScreen({super.key, this.fromWallet});

  @override
  State<TransferMoneyScreen> createState() => _TransferMoneyScreenState();
}

class _TransferMoneyScreenState extends State<TransferMoneyScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _amountFocus = FocusNode();

  int? _fromId;
  int? _toId;
  DateTime _date = DateTime.now();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    // Start with the account we came from (or the first one) and the next
    // account after it, so a two-account user only has to type the amount.
    final wallets = context.read<WalletProvider>().wallets;
    _fromId = widget.fromWallet?.id ??
        (wallets.isNotEmpty ? wallets.first.id : null);
    for (final w in wallets) {
      if (w.id != _fromId) {
        _toId = w.id;
        break;
      }
    }
    _amountController.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _amountFocus.dispose();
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

  static WalletModel? _find(List<WalletModel> wallets, int? id) {
    if (id == null) return null;
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  void _swap() {
    HapticFeedback.selectionClick();
    setState(() {
      final t = _fromId;
      _fromId = _toId;
      _toId = t;
    });
  }

  Future<void> _pickAccount({required bool isFrom}) async {
    FocusScope.of(context).unfocus();
    final wallets = context.read<WalletProvider>().wallets;
    final symbol = context.read<SettingsProvider>().currencySymbol;
    final current = isFrom ? _fromId : _toId;
    final other = isFrom ? _toId : _fromId;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => FormSheet(
        title: isFrom ? 'Move from' : 'Move to',
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final w in wallets)
                FormSheetOption(
                  icon: w.icon,
                  color: w.color,
                  title: w.name,
                  subtitle: w.id == other
                      ? '${CurrencyFormatter.format(w.balance, symbol: symbol)}'
                          ' · picking it swaps From and To'
                      : CurrencyFormatter.format(w.balance, symbol: symbol),
                  selected: w.id == current,
                  onTap: () => Navigator.pop(sheetContext, w.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked == current) return;
    setState(() {
      if (picked == other) {
        // Picking the account on the other side swaps the two.
        _fromId = isFrom ? picked : current;
        _toId = isFrom ? current : picked;
      } else if (isFrom) {
        _fromId = picked;
      } else {
        _toId = picked;
      }
    });
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final first = DateTime(2020);
    final initial =
        _date.isAfter(now) ? now : (_date.isBefore(first) ? first : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      // Keep the time of day so the transfer stays in order with others.
      _date = DateTime(picked.year, picked.month, picked.day, _date.hour,
          _date.minute, _date.second);
    });
  }

  Future<void> _save(WalletModel from, WalletModel to, String symbol) async {
    final amount = _amount;
    if (amount == null || _isSaving) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    final note = _noteController.text.trim();
    try {
      await context.read<WalletProvider>().transferBetweenWallets(
            fromId: from.id!,
            toId: to.id!,
            amount: amount,
            date: _date,
            note: note.isEmpty ? null : note,
          );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
            'Moved ${CurrencyFormatter.format(amount, symbol: symbol)} '
            'to ${to.name}',
            style: GoogleFonts.inter(fontSize: 14)),
      ));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text("Couldn't move the money. $e",
            style: GoogleFonts.inter(fontSize: 14)),
      ));
    }
  }

  // ── Labels ─────────────────────────────────────────────────────────────────

  static String _dayLabel(DateTime d) {
    final diff = _dayOnly(d).difference(_dayOnly(DateTime.now())).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    return DateFormat('EEE, d MMM yyyy').format(d);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final wallets = context.watch<WalletProvider>().wallets;
    final from = _find(wallets, _fromId);
    final to = _find(wallets, _toId);
    final amount = _amount;
    final divider =
        Divider(height: 1, thickness: 1, color: AppUi.border(context));
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);

    final tooMuch = amount != null && from != null && amount > from.balance;
    final canSave = from != null &&
        to != null &&
        from.id != to.id &&
        amount != null &&
        !tooMuch;

    final String caption;
    if (from != null && to != null) {
      caption = 'From ${from.name} to ${to.name}';
    } else {
      caption = 'How much are you moving?';
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        title: Text(
          'Transfer Money',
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
          _AmountHero(
            symbol: symbol,
            controller: _amountController,
            focusNode: _amountFocus,
            autofocus: true,
            caption: caption,
          ),
          if (from != null && from.balance > 0 && amount != from.balance)
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Center(
                child: FormPill(
                  label: 'All of It, ${money(from.balance)}',
                  selected: false,
                  onTap: () {
                    _amountController.text = _plain(from.balance);
                    FocusScope.of(context).unfocus();
                  },
                ),
              ),
            ),
          divider,
          if (wallets.length < 2)
            const FormHintText(
                'You need at least two accounts to move money. Add another '
                'one from the Accounts tab.',
                padding: EdgeInsets.fromLTRB(20, 16, 20, 16))
          else ...[
            _AccountRow(
              label: 'From',
              wallet: from,
              change: amount == null ? null : -amount,
              money: money,
              onTap: () => _pickAccount(isFrom: true),
            ),
            if (tooMuch)
              FormErrorText(
                  "That's more than the ${money(from.balance)} in "
                  '${from.name}. Lower the amount to move it.'),
            _SwapLine(onSwap: from == null && to == null ? null : _swap),
            _AccountRow(
              label: 'To',
              wallet: to,
              change: amount,
              money: money,
              onTap: () => _pickAccount(isFrom: false),
            ),
          ],
          divider,
          FormPickerRow(
            leading: Icons.calendar_today_rounded,
            label: 'Date',
            value: _dayLabel(_date),
            onTap: _pickDate,
          ),
          divider,
          _NoteRow(controller: _noteController),
          divider,
          const FormHintText(
              'Your total stays the same. The money only moves between your '
              'own accounts.'),
          const SizedBox(height: 16),
        ],
      ),
      bottomNavigationBar: FormSaveButton(
        label: amount == null ? 'Move Money' : 'Move ${money(amount)}',
        enabled: canSave,
        busy: _isSaving,
        onPressed: () => _save(from!, to!, symbol),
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
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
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
                      label: 'Amount to move, in $symbol',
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

/// One side of the move: the account, and its balance now or, once an
/// amount is typed, what it will hold afterwards.
class _AccountRow extends StatelessWidget {
  final String label;
  final WalletModel? wallet;
  final double? change;
  final String Function(double) money;
  final VoidCallback onTap;

  const _AccountRow({
    required this.label,
    required this.wallet,
    required this.change,
    required this.money,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final w = wallet;
    final c = change;
    final after = (w == null || c == null) ? null : w.balance + c;
    final semantics = w == null
        ? '$label, choose an account'
        : after == null
            ? '$label ${w.name}, balance ${money(w.balance)}'
            : '$label ${w.name}, ${money(w.balance)} now, '
                '${money(after)} after';
    const tabular = [FontFeature.tabularFigures()];

    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Row(
            children: [
              if (w == null)
                const FormRowIcon(Icons.account_balance_wallet_rounded)
              else
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: w.color.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(w.icon, color: w.color, size: 24),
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
                    Text(
                      w?.name ?? 'Choose an account',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        color: w == null
                            ? AppUi.textHint(context)
                            : AppUi.textPrimary(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (w != null) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          after == null ? 'Balance' : money(w.balance),
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppUi.textSecondary(context),
                            decoration: after == null
                                ? null
                                : TextDecoration.lineThrough,
                            decorationColor: AppUi.textSecondary(context),
                            fontFeatures: tabular,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          money(after ?? w.balance),
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: after == null
                                ? FontWeight.w500
                                : FontWeight.w600,
                            color: AppUi.textPrimary(context),
                            fontFeatures: tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Icon(Icons.unfold_more_rounded,
                  color: AppUi.textSecondary(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The line between From and To, with the button that flips them. It sits
/// in the icon column so it reads as the money's path down the page.
class _SwapLine extends StatelessWidget {
  final VoidCallback? onSwap;
  const _SwapLine({required this.onSwap});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 24),
        IconButton(
          tooltip: 'Swap From and To',
          style: AppUi.roundIconStyle(context),
          onPressed: onSwap,
          icon: const Icon(Icons.swap_vert_rounded, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Divider(height: 1, thickness: 1, color: AppUi.border(context)),
        ),
      ],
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
              maxLength: 60,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context)),
              decoration: bareInput(
                counterText: '',
                hintText: 'What is it for? (optional)',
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
