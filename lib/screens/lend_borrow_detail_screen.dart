import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/lend_borrow_model.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../providers/lend_borrow_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'add_lend_borrow_screen.dart';

/// One lend or borrow: how much is still owed, by when, and every payment
/// recorded against it.
///
/// The screen answers one question first ("how much is left?") and puts the
/// next action, recording a repayment, right under the answer. Everything
/// shown comes from stored data: the history lists the real transactions
/// linked to this entry.
class LendBorrowDetailScreen extends StatefulWidget {
  final LendBorrowModel entry;

  const LendBorrowDetailScreen({super.key, required this.entry});

  @override
  State<LendBorrowDetailScreen> createState() => _LendBorrowDetailScreenState();
}

class _LendBorrowDetailScreenState extends State<LendBorrowDetailScreen> {
  late LendBorrowModel _entry;

  @override
  void initState() {
    super.initState();
    _entry = widget.entry;
  }

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  static String _longDate(DateTime d) =>
      DateFormat('EEE, d MMM yyyy').format(d);

  bool get _isSettled => _entry.effectiveStatus == LendBorrowStatus.paid;

  double get _remaining {
    if (_isSettled) return 0;
    final left = _entry.amount - _entry.accumulatedAmount;
    return left < 0 ? 0 : left;
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _edit() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddLendBorrowScreen(editEntry: _entry)),
    );
  }

  Future<void> _delete(int linkedCount) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete this entry?',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(
          'This removes the entry with ${_entry.personName}'
          '${linkedCount > 0 ? ' and its $linkedCount '
              '${linkedCount == 1 ? 'transaction' : 'transactions'}' : ''}, '
          'and undoes what they did to your account balances. '
          "You can't undo this.",
          style: GoogleFonts.inter(fontSize: 15, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete',
                style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    color: AppUi.errorText(context))),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final lbProvider = context.read<LendBorrowProvider>();
    final txProvider = context.read<TransactionProvider>();
    final walletProvider = context.read<WalletProvider>();
    final nav = Navigator.of(context);
    await lbProvider.deleteEntry(_entry.id!);
    await txProvider.loadAll();
    await walletProvider.loadWallets();
    if (mounted) nav.pop();
  }

  Future<void> _copyReminder(String symbol) async {
    final amount = CurrencyFormatter.format(_remaining, symbol: symbol);
    final today = _dayOnly(DateTime.now());
    final due = _dayOnly(_entry.dueDate);
    final when = due.isBefore(today)
        ? 'It was due on ${DateFormat('d MMMM').format(due)}.'
        : 'Could you pay it back by ${DateFormat('d MMMM').format(due)}?';
    final message = 'Hi ${_entry.personName}, just a reminder about the '
        '$amount I lent you on ${DateFormat('d MMMM').format(_entry.date)}. '
        '$when Thanks!';
    await Clipboard.setData(ClipboardData(text: message));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(
        'Reminder copied. Paste it into a message to ${_entry.personName}.',
        style: GoogleFonts.inter(fontSize: 14),
      ),
    ));
  }

  Future<void> _addRepayment(String symbol) async {
    final result = await showModalBottomSheet<_Repayment>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RepaymentSheet(entry: _entry, remaining: _remaining),
    );
    if (result == null || !mounted) return;
    final provider = context.read<LendBorrowProvider>();
    final txProvider = context.read<TransactionProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await provider.addRepayment(_entry.id!, result.amount,
          walletName: result.walletName);
      await txProvider.loadAll();
      await walletProvider.loadWallets();
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          '${CurrencyFormatter.format(result.amount, symbol: symbol)} '
          '${_entry.isLent ? 'received from' : 'paid to'} '
          '${_entry.personName} recorded.',
          style: GoogleFonts.inter(fontSize: 14),
        ),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text("Couldn't record the repayment. $e",
            style: GoogleFonts.inter(fontSize: 14)),
      ));
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    _entry = context.watch<LendBorrowProvider>().entries.firstWhere(
          (e) => e.id == _entry.id,
          orElse: () => _entry,
        );
    final history = context
        .watch<TransactionProvider>()
        .allTransactions
        .where((t) => _entry.id != null && t.lendBorrowId == _entry.id)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final isLent = _entry.isLent;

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
          isLent ? 'Money Lent' : 'Money Borrowed',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: Icon(Icons.more_horiz_rounded,
                color: AppUi.textPrimary(context)),
            onSelected: (v) {
              if (v == 'edit') _edit();
              if (v == 'delete') _delete(history.length);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'edit',
                child: _MenuRow(
                    icon: Icons.edit_rounded,
                    label: 'Edit Entry',
                    color: AppUi.textPrimary(context)),
              ),
              PopupMenuItem(
                value: 'delete',
                child: _MenuRow(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete Entry',
                    color: AppUi.errorText(context)),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _BalanceCard(
            entry: _entry,
            remaining: _remaining,
            settled: _isSettled,
            symbol: symbol,
          ),
          if (!_isSettled) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: () => _addRepayment(symbol),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  isLent ? 'Record Money Received…' : 'Record a Repayment…',
                  style: GoogleFonts.inter(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
            if (isLent) ...[
              const SizedBox(height: 4),
              SizedBox(
                height: 48,
                child: TextButton.icon(
                  onPressed: () => _copyReminder(symbol),
                  icon: const Icon(Icons.content_copy_rounded, size: 20),
                  label: Text(
                    'Copy a Reminder for ${_firstName(_entry.personName)}',
                    style: GoogleFonts.inter(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  style: TextButton.styleFrom(
                      foregroundColor: AppUi.textPrimary(context)),
                ),
              ),
            ],
          ],
          const SectionHeader('Details',
              padding: EdgeInsets.fromLTRB(4, 24, 4, 10)),
          _DetailsCard(entry: _entry),
          const SectionHeader('History',
              padding: EdgeInsets.fromLTRB(4, 24, 4, 10)),
          if (history.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: AppUi.cardDecoration(context),
              child: Text(
                'No payments recorded yet.',
                style: GoogleFonts.inter(
                    fontSize: 15, color: AppUi.textSecondary(context)),
              ),
            )
          else
            Container(
              decoration: AppUi.cardDecoration(context),
              child: Column(
                children: [
                  for (var i = 0; i < history.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 72,
                        color: AppUi.border(context),
                      ),
                    _HistoryRow(tx: history[i], symbol: symbol),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _firstName(String name) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'Them' : first;
  }
}

// ── Balance card ────────────────────────────────────────────────────────────

class _BalanceCard extends StatelessWidget {
  final LendBorrowModel entry;
  final double remaining;
  final bool settled;
  final String symbol;

  const _BalanceCard({
    required this.entry,
    required this.remaining,
    required this.settled,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final isLent = entry.isLent;
    final paid = settled
        ? entry.amount
        : entry.accumulatedAmount.clamp(0, entry.amount).toDouble();
    final progress = entry.amount > 0 ? paid / entry.amount : 0.0;
    final name = entry.personName.trim();
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    final String bigAmount;
    final String caption;
    if (settled) {
      bigAmount = CurrencyFormatter.format(entry.amount, symbol: symbol);
      caption = 'Paid back in full';
    } else {
      bigAmount = CurrencyFormatter.format(remaining, symbol: symbol);
      caption = isLent ? 'Still owed to you' : 'Left for you to pay back';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Text(initial,
                      style: GoogleFonts.inter(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppUi.textPrimary(context))),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isLent ? 'You lent to' : 'You borrowed from',
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppUi.textSecondary(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _StatusChip(status: entry.effectiveStatus),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Semantics(
            label: '$bigAmount. $caption',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    bigAmount,
                    maxLines: 1,
                    style: GoogleFonts.inter(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                ),
                Text(caption,
                    style: GoogleFonts.inter(
                        fontSize: 15, color: AppUi.textSecondary(context))),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            label: '${(progress * 100).round()} percent paid back',
            excludeSemantics: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: AppUi.raised(context),
                valueColor: AlwaysStoppedAnimation<Color>(
                    settled ? AppColors.income : AppColors.primary),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${CurrencyFormatter.format(paid, symbol: symbol)} of '
            '${CurrencyFormatter.format(entry.amount, symbol: symbol)} paid back',
            style: GoogleFonts.inter(
                fontSize: 14, color: AppUi.textSecondary(context)),
          ),
          if (!settled) ...[
            const SizedBox(height: 16),
            _DueLine(entry: entry),
          ],
        ],
      ),
    );
  }
}

/// "Due in 30 days" / "Due today" / "Overdue by 3 days", with an icon so the
/// state never depends on colour.
class _DueLine extends StatelessWidget {
  final LendBorrowModel entry;
  const _DueLine({required this.entry});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due =
        DateTime(entry.dueDate.year, entry.dueDate.month, entry.dueDate.day);
    final days = due.difference(today).inDays;
    final date = DateFormat('d MMM yyyy').format(due);

    final String text;
    final IconData icon;
    var color = AppUi.textPrimary(context);
    if (days < 0) {
      final n = -days;
      text = 'Overdue by $n ${n == 1 ? 'day' : 'days'} · was due $date';
      icon = Icons.error_rounded;
      color = AppUi.errorText(context);
    } else if (days == 0) {
      text = 'Due today';
      icon = Icons.schedule_rounded;
    } else if (days == 1) {
      text = 'Due tomorrow · $date';
      icon = Icons.schedule_rounded;
    } else {
      text = 'Due in $days days · $date';
      icon = Icons.event_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: GoogleFonts.inter(
                    fontSize: 15, fontWeight: FontWeight.w600, color: color)),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final LendBorrowStatus status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String label) = switch (status) {
      LendBorrowStatus.paid => (Icons.check_circle_rounded, 'Paid Back'),
      LendBorrowStatus.overdue => (Icons.error_rounded, 'Overdue'),
      LendBorrowStatus.dueSoon => (Icons.schedule_rounded, 'Due Soon'),
      LendBorrowStatus.pending => (Icons.hourglass_empty_rounded, 'Open'),
    };
    final Color iconColor = switch (status) {
      LendBorrowStatus.paid => AppColors.income,
      LendBorrowStatus.overdue => AppUi.errorText(context),
      LendBorrowStatus.dueSoon => AppColors.spending,
      LendBorrowStatus.pending => AppUi.textSecondary(context),
    };
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
        decoration: BoxDecoration(
          color: AppUi.raised(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 5),
            Text(label,
                style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context))),
          ],
        ),
      ),
    );
  }
}

// ── Details ─────────────────────────────────────────────────────────────────

class _DetailsCard extends StatelessWidget {
  final LendBorrowModel entry;
  const _DetailsCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final wallet = entry.walletName;
    final note = entry.note?.trim() ?? '';
    final rows = <Widget>[
      _InfoRow(
        icon: Icons.calendar_today_rounded,
        label: entry.isLent ? 'Date lent' : 'Date borrowed',
        value: _LendBorrowDetailScreenState._longDate(entry.date),
      ),
      _InfoRow(
        icon: Icons.event_available_rounded,
        label: 'Pay back by',
        value: _LendBorrowDetailScreenState._longDate(entry.dueDate),
      ),
      _InfoRow(
        icon: Icons.account_balance_wallet_rounded,
        label: 'Account',
        value: (wallet == null || wallet.isEmpty) ? 'Not linked' : wallet,
        muted: wallet == null || wallet.isEmpty,
      ),
      if (note.isNotEmpty)
        _InfoRow(icon: Icons.notes_rounded, label: 'Note', value: note),
    ];
    return Container(
      decoration: AppUi.cardDecoration(context),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 56,
                color: AppUi.border(context),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool muted;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 22, color: AppUi.textSecondary(context)),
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
                  Text(value,
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: muted
                              ? AppUi.textSecondary(context)
                              : AppUi.textPrimary(context))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── History ─────────────────────────────────────────────────────────────────

class _HistoryRow extends StatelessWidget {
  final TransactionModel tx;
  final String symbol;
  const _HistoryRow({required this.tx, required this.symbol});

  @override
  Widget build(BuildContext context) {
    final moneyIn = tx.type == TransactionType.income;
    final amount = CurrencyFormatter.format(tx.amount, symbol: symbol);
    final date = DateFormat('d MMM yyyy').format(tx.date);
    final subtitle = tx.walletName.isEmpty ? date : '$date · ${tx.walletName}';
    final color = moneyIn ? AppColors.income : AppColors.expense;

    return Semantics(
      label: '${tx.title}, $subtitle, '
          '${moneyIn ? 'money in' : 'money out'} $amount',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 18, 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                moneyIn ? Icons.south_west_rounded : Icons.north_east_rounded,
                size: 20,
                color: color,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tx.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context))),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppUi.textSecondary(context))),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${moneyIn ? '+' : '−'}$amount',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppUi.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _MenuRow(
      {required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 15, fontWeight: FontWeight.w500, color: color)),
      ],
    );
  }
}

// ── Repayment sheet ─────────────────────────────────────────────────────────

class _Repayment {
  final double amount;
  final String? walletName;
  const _Repayment(this.amount, this.walletName);
}

class _RepaymentSheet extends StatefulWidget {
  final LendBorrowModel entry;
  final double remaining;
  const _RepaymentSheet({required this.entry, required this.remaining});

  @override
  State<_RepaymentSheet> createState() => _RepaymentSheetState();
}

class _RepaymentSheetState extends State<_RepaymentSheet> {
  final _controller = TextEditingController();
  String? _wallet;

  @override
  void initState() {
    super.initState();
    final w = widget.entry.walletName;
    _wallet = (w == null || w.isEmpty) ? null : w;
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  double? get _amount {
    final v = double.tryParse(_controller.text.trim());
    return (v == null || v <= 0) ? null : v;
  }

  bool get _tooMuch => (_amount ?? 0) > widget.remaining + 0.001;

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final wallets = context.watch<WalletProvider>().wallets;
    final isLent = widget.entry.isLent;
    final left = CurrencyFormatter.format(widget.remaining, symbol: symbol);
    final big = GoogleFonts.inter(
      fontSize: 44,
      fontWeight: FontWeight.w700,
      letterSpacing: -1,
      color: AppUi.textPrimary(context),
    );
    // A repayment always follows the entry's own account when it has one,
    // so only entries without an account can stay unlinked.
    final entryHasWallet = widget.entry.walletName?.isNotEmpty == true;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: FormSheet(
        title: isLent ? 'Money Received' : 'Repayment',
        child: Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FormHintText(
                  isLent
                      ? 'How much did ${widget.entry.personName} pay you back? '
                          '$left is still owed.'
                      : 'How much did you pay ${widget.entry.personName}? '
                          '$left is left to pay.',
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      ExcludeSemantics(
                        child: Text(symbol,
                            style:
                                big.copyWith(color: AppUi.textHint(context))),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Semantics(
                          label: 'Amount in $symbol',
                          child: TextField(
                            controller: _controller,
                            autofocus: true,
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
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: FormPill(
                    label: 'All of It · $left',
                    selected: _amount != null &&
                        (_amount! - widget.remaining).abs() < 0.001,
                    onTap: () => _controller.text = _plain(widget.remaining),
                  ),
                ),
                if (_tooMuch)
                  FormErrorText(
                    'That is more than the $left '
                    '${isLent ? 'still owed' : 'left to pay'}. Lower it to save.',
                  ),
                if (wallets.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                    child: Text(
                      isLent ? 'Received into' : 'Paid from',
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppUi.textSecondary(context)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final w in wallets)
                          FormPill(
                            label: w.name,
                            icon:
                                WalletIconHelper.fromCodePoint(w.iconCodePoint),
                            selected: _wallet == w.name,
                            onTap: () => setState(() => _wallet = w.name),
                          ),
                        if (!entryHasWallet)
                          FormPill(
                            label: 'No Account',
                            icon: Icons.link_off_rounded,
                            selected: _wallet == null,
                            onTap: () => setState(() => _wallet = null),
                          ),
                      ],
                    ),
                  ),
                ],
                FormSaveButton(
                  label: 'Save Repayment',
                  enabled: _amount != null && !_tooMuch,
                  busy: false,
                  onPressed: () =>
                      Navigator.pop(context, _Repayment(_amount!, _wallet)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
