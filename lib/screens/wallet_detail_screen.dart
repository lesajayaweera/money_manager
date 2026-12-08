import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/ui_kit.dart';
import 'add_edit_wallet_screen.dart';
import 'add_transaction_screen.dart';
import 'transaction_detail_screen.dart';
import 'transfer_money_screen.dart';

/// One account: its balance, this month's money in and out, and the
/// month's transactions with arrows to move between months.
class WalletDetailScreen extends StatefulWidget {
  final WalletModel wallet;
  const WalletDetailScreen({super.key, required this.wallet});

  @override
  State<WalletDetailScreen> createState() => _WalletDetailScreenState();
}

class _WalletDetailScreenState extends State<WalletDetailScreen> {
  late DateTime _month;
  List<WalletTransfer> _transfers = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _loadTransfers();
  }

  Future<void> _loadTransfers() async {
    final id = widget.wallet.id;
    if (id == null) return;
    final list = await context.read<WalletProvider>().getTransfersForWallet(id);
    if (mounted) setState(() => _transfers = list);
  }

  void _shiftMonth(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  Future<void> _openEdit(WalletModel wallet) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddEditWalletScreen(wallet: wallet)),
    );
    // Leave this page when the account was deleted there.
    if (!mounted || wallet.id == null) return;
    if (context.read<WalletProvider>().findById(wallet.id!) == null) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openTransfer(WalletModel wallet) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TransferMoneyScreen(fromWallet: wallet)),
    );
    if (result == true) _loadTransfers();
  }

  void _openAdd(WalletModel wallet) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AddTransactionScreen(
        initialType: TransactionType.expense,
        initialWalletName: wallet.name,
      ),
    ));
  }

  void _showBalanceInfo(WalletModel wallet) {
    final fromSms = wallet.tracksSms;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppUi.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'About this balance',
              style: GoogleFonts.inter(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppUi.textPrimary(context),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              fromSms
                  ? 'This is the balance your bank reported in its most '
                      'recent SMS. It updates by itself each time the bank '
                      'texts you about this account.'
                  : 'This balance is kept by the app. It changes when you '
                      'add transactions or transfers to this account, or '
                      'edit the account.',
              style: GoogleFonts.inter(
                fontSize: 15,
                height: 1.45,
                color: AppUi.textSecondary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final txProvider = context.watch<TransactionProvider>();
    // Use the live copy so edits and SMS balance updates show straight away.
    final wallet = (widget.wallet.id != null
            ? walletProvider.findById(widget.wallet.id!)
            : null) ??
        widget.wallet;

    final items = _monthItems(wallet, txProvider.allTransactions,
        walletProvider);
    double income = 0, expense = 0;
    for (final t in items) {
      if (t.tx.isIncome) {
        income += t.tx.amount;
      } else {
        expense += t.tx.amount;
      }
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 72,
        leadingWidth: 76,
        leading: Center(child: roundBackButton(context)),
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              wallet.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              wallet.endingWith ?? wallet.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                color: AppUi.textSecondary(context),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Edit account',
            style: AppUi.roundIconStyle(context),
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => _openEdit(wallet),
          ),
          const SizedBox(width: 20),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
        children: [
          // ── Balance ─────────────────────────────────────────────────────
          Row(
            children: [
              Text(
                'Current balance',
                style: GoogleFonts.inter(
                  fontSize: 15.5,
                  color: AppUi.textSecondary(context),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _showBalanceInfo(wallet),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.info_outline_rounded,
                      size: 19, color: AppUi.textSecondary(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _money(context, wallet.balance),
              maxLines: 1,
              softWrap: false,
              style: GoogleFonts.inter(
                fontSize: 40,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                color: AppUi.textPrimary(context),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ── Money in / out this month ───────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _TotalTile(
                  label: 'Total income',
                  value: _money(context, income),
                  icon: Icons.trending_up_rounded,
                  color: AppColors.income,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TotalTile(
                  label: 'Total expense',
                  value: _money(context, expense),
                  icon: Icons.trending_down_rounded,
                  color: AppColors.expense,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _InfoLine(
            icon: Icons.calendar_today_outlined,
            text: 'Showing transactions for '
                '${DateFormat('MMMM yyyy').format(_month)}',
          ),
          if (wallet.balanceUpdatedAt != null) ...[
            const SizedBox(height: 10),
            _InfoLine(
              icon: Icons.schedule_rounded,
              text: 'Last updated '
                  '${DateFormat('MMM d, hh:mm a').format(wallet.balanceUpdatedAt!)}',
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _openTransfer(wallet),
              style: TextButton.styleFrom(
                foregroundColor: AppUi.textPrimary(context),
                padding: const EdgeInsets.symmetric(horizontal: 0),
              ),
              icon: const Icon(Icons.swap_horiz_rounded, size: 20),
              label: Text(
                'Transfer money',
                style: GoogleFonts.inter(
                    fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // ── Month switcher ──────────────────────────────────────────────
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left_rounded, size: 28),
                color: AppUi.textPrimary(context),
                onPressed: () => _shiftMonth(-1),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_month),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right_rounded, size: 28),
                color: _isCurrentMonth
                    ? AppUi.textHint(context)
                    : AppUi.textPrimary(context),
                onPressed: _isCurrentMonth ? null : () => _shiftMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (items.isEmpty)
            const _NoTransactions()
          else
            ..._grouped(context, items),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add transaction',
        onPressed: () => _openAdd(wallet),
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  /// This account's transactions and transfers in the selected month,
  /// newest first.
  List<_Item> _monthItems(WalletModel wallet, List<TransactionModel> all,
      WalletProvider walletProvider) {
    bool inMonth(DateTime d) =>
        d.year == _month.year && d.month == _month.month;

    final items = <_Item>[
      for (final tx in all)
        if (tx.walletName == wallet.name && inMonth(tx.date))
          _Item(tx, isTransfer: false),
    ];

    for (final t in _transfers) {
      if (!inMonth(t.date)) continue;
      final incoming = t.toWalletId == wallet.id;
      final other = walletProvider
          .findById(incoming ? t.fromWalletId : t.toWalletId)
          ?.name;
      items.add(_Item(
        TransactionModel(
          id: -(t.id ?? 0),
          title: incoming
              ? 'Transfer from ${other ?? 'account'}'
              : 'Transfer to ${other ?? 'account'}',
          amount: t.amount,
          type: incoming ? TransactionType.income : TransactionType.expense,
          category: 'Transfer',
          date: t.date,
          note: t.note,
          walletName: wallet.name,
        ),
        isTransfer: true,
      ));
    }

    items.sort((a, b) => b.tx.date.compareTo(a.tx.date));
    return items;
  }

  /// Day headings ("Today", "3 Dec") over cards of that day's items.
  List<Widget> _grouped(BuildContext context, List<_Item> items) {
    final out = <Widget>[];
    var i = 0;
    while (i < items.length) {
      final day = items[i].tx.date;
      final dayItems = <_Item>[];
      while (i < items.length && _sameDay(items[i].tx.date, day)) {
        dayItems.add(items[i++]);
      }
      out.add(SectionHeader(
        _dayLabel(day),
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
      ));
      out.add(Container(
        decoration: AppUi.cardDecoration(context),
        child: Column(
          children: [
            for (var j = 0; j < dayItems.length; j++) ...[
              if (j > 0)
                Divider(
                  height: 1,
                  indent: 74,
                  endIndent: 18,
                  color: AppUi.border(context),
                ),
              _TxRow(item: dayItems[j]),
            ],
          ],
        ),
      ));
    }
    return out;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return 'Today';
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    return DateFormat('EEE, d MMM').format(d);
  }
}

class _Item {
  final TransactionModel tx;
  final bool isTransfer;
  const _Item(this.tx, {required this.isTransfer});
}

String _money(BuildContext context, double v) {
  final s = context.watch<SettingsProvider>();
  if (!s.balanceVisible) return '${s.currencySymbol} ••••';
  return CurrencyFormatter.format(v, symbol: s.currencySymbol);
}

// ─── Pieces ────────────────────────────────────────────────────────────────────

class _TotalTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _TotalTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 18),
      decoration: BoxDecoration(
        color: AppUi.card(context),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    color: AppUi.textSecondary(context),
                  ),
                ),
              ),
              Icon(icon, size: 20, color: AppUi.textSecondary(context)),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppUi.textSecondary(context)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              color: AppUi.textSecondary(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _NoTransactions extends StatelessWidget {
  const _NoTransactions();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          Icon(Icons.receipt_long_rounded,
              size: 64, color: AppUi.textHint(context)),
          const SizedBox(height: 16),
          Text(
            'No transactions found',
            style: GoogleFonts.inter(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: AppUi.textSecondary(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Nothing in or out of this account this month.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14,
              color: AppUi.textHint(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  final _Item item;
  const _TxRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final tx = item.tx;
    final isIncome = tx.isIncome;

    final IconData icon;
    final Color color;
    if (item.isTransfer) {
      icon = Icons.swap_horiz_rounded;
      color = AppColors.primary;
    } else {
      final type = isIncome ? CategoryType.income : CategoryType.expense;
      final category =
          context.watch<CategoryProvider>().findByName(tx.category, type) ??
              (type == CategoryType.income
                  ? AppCategory.defaultIncomeCategories.last
                  : AppCategory.defaultExpenseCategories.last);
      icon = category.icon;
      color = category.color;
    }

    return InkWell(
      onTap: item.isTransfer
          ? null
          : () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TransactionDetailScreen(transaction: tx),
              )),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.isTransfer ? 'Transfer' : tx.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      color: AppUi.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      _money(context, tx.amount),
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isIncome ? AppColors.income : AppColors.expense,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    DateFormat('h:mm a').format(tx.date),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppUi.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
