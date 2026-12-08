import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/category_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/wallet_provider.dart';
import '../models/wallet_model.dart';
import '../widgets/ui_kit.dart';
import '../widgets/linked_record_dialog.dart';
import 'transaction_detail_screen.dart';

/// Timeline: one month at a time, with its net balance, income and expenses,
/// then every transaction grouped by day with that day's total.
class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _searchController = TextEditingController();
  bool _showSearch = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _inMonth(DateTime d) =>
      d.year == _month.year && d.month == _month.month;

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  /// Transfers become an "out" and an "in" row so both wallets show them.
  List<TransactionModel> _transferRows(WalletProvider walletProvider) {
    return walletProvider.allTransfers.expand((t) {
      final fromW = walletProvider.findById(t.fromWalletId);
      final toW = walletProvider.findById(t.toWalletId);
      final transferNote = TransactionModel.displayNote(t.note);
      return [
        TransactionModel(
          id: -(t.id ?? 999999) * 2,
          title: '${transferNote ?? 'Transfer to ${toW?.name ?? '?'}'} (Out)',
          amount: t.amount,
          type: TransactionType.expense,
          category: 'Transfer',
          date: t.date,
          walletName: fromW?.name ?? 'Unknown',
          smsBody: t.smsBody,
        ),
        TransactionModel(
          id: -(t.id ?? 999999) * 2 - 1,
          title:
              '${transferNote ?? 'Transfer from ${fromW?.name ?? '?'}'} (In)',
          amount: t.amount,
          type: TransactionType.income,
          category: 'Transfer',
          date: t.date,
          walletName: toW?.name ?? 'Unknown',
          smsBody: t.smsBody,
        ),
      ];
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Consumer2<TransactionProvider, WalletProvider>(
          builder: (context, provider, walletProvider, _) {
            final filter = provider.activeFilter;
            final query = provider.searchQuery.toLowerCase();

            // Month totals ignore filters/search, transfers and loans.
            final monthTxs = provider.spendingTransactions
                .where((t) => _inMonth(t.date))
                .toList();
            final income = monthTxs
                .where((t) => t.isIncome)
                .fold<double>(0, (s, t) => s + t.amount);
            final expenses = monthTxs
                .where((t) => t.isExpense)
                .fold<double>(0, (s, t) => s + t.amount);

            bool matches(TransactionModel t) {
              if (!_inMonth(t.date)) return false;
              if (filter == TransactionFilter.income && !t.isIncome) {
                return false;
              }
              if (filter == TransactionFilter.expense && !t.isExpense) {
                return false;
              }
              if (query.isNotEmpty &&
                  !t.title.toLowerCase().contains(query) &&
                  !(t.note?.toLowerCase().contains(query) ?? false)) {
                return false;
              }
              return true;
            }

            final showTransfers = filter != TransactionFilter.income &&
                filter != TransactionFilter.expense;
            final rows = [
              ...provider.allTransactions.where(matches),
              if (showTransfers) ..._transferRows(walletProvider).where(matches),
            ]..sort((a, b) => b.date.compareTo(a.date));

            return _GroupedList(
              transactions: rows,
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _topBar(context),
                  if (_showSearch) _searchField(context),
                  _MonthNav(
                    month: _month,
                    onPrev: () => _shiftMonth(-1),
                    onNext: () => _shiftMonth(1),
                  ),
                  _MonthSummary(income: income, expenses: expenses),
                  const _FilterChipsRow(),
                ],
              ),
              empty: _EmptyState(hasSearch: query.isNotEmpty),
            );
          },
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Timeline',
              style: GoogleFonts.inter(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: AppUi.textPrimary(context),
              ),
            ),
          ),
          Material(
            color: AppUi.card(context),
            shape: CircleBorder(side: BorderSide(color: AppUi.border(context))),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                setState(() {
                  _showSearch = !_showSearch;
                  if (!_showSearch) {
                    _searchController.clear();
                    context.read<TransactionProvider>().setSearchQuery('');
                  }
                });
              },
              child: SizedBox(
                width: 46,
                height: 46,
                child: Icon(
                  _showSearch ? Icons.close_rounded : Icons.search_rounded,
                  size: 21,
                  color: AppUi.textPrimary(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (q) => context.read<TransactionProvider>().setSearchQuery(q),
        style: GoogleFonts.inter(fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Search transactions...',
          prefixIcon: Icon(Icons.search_rounded,
              color: AppUi.textSecondary(context), size: 20),
          filled: true,
          fillColor: AppUi.card(context),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

// ─── Month navigation + summary ───────────────────────────────────────────────

class _MonthNav extends StatelessWidget {
  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  const _MonthNav(
      {required this.month, required this.onPrev, required this.onNext});

  @override
  Widget build(BuildContext context) {
    final last = DateTime(month.year, month.month + 1, 0);
    final range =
        '${DateFormat('d MMM').format(month)} – ${DateFormat('d MMM').format(last)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onPrev,
            icon: Icon(Icons.chevron_left_rounded,
                color: AppUi.textPrimary(context)),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  DateFormat('MMMM yyyy').format(month),
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
                Text(
                  range,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppUi.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onNext,
            icon: Icon(Icons.chevron_right_rounded,
                color: AppUi.textPrimary(context)),
          ),
        ],
      ),
    );
  }
}

class _MonthSummary extends StatelessWidget {
  final double income;
  final double expenses;
  const _MonthSummary({required this.income, required this.expenses});

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final net = income - expenses;

    Widget tile(String label, double v, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppUi.cardDecoration(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: AppUi.textSecondary(context))),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    CurrencyFormatter.format(v, symbol: symbol),
                    style: GoogleFonts.inter(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Net balance',
              style: GoogleFonts.inter(
                  fontSize: 14, color: AppUi.textSecondary(context))),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              CurrencyFormatter.format(net, symbol: symbol),
              style: GoogleFonts.inter(
                fontSize: 34,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                color: AppUi.textPrimary(context),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              tile('Income', income, AppColors.income),
              const SizedBox(width: 12),
              tile('Expenses', expenses, AppColors.expense),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Filter Chips ─────────────────────────────────────────────────────────────

class _FilterChipsRow extends StatelessWidget {
  const _FilterChipsRow();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    final active = provider.activeFilter;
    Widget chip(String label, TransactionFilter f) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _Chip(
            label: label,
            isActive: active == f ||
                (f == TransactionFilter.all &&
                    (active == TransactionFilter.today ||
                        active == TransactionFilter.thisMonth)),
            onTap: () => provider.setFilter(f),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Row(
        children: [
          chip('All', TransactionFilter.all),
          chip('Income', TransactionFilter.income),
          chip('Expenses', TransactionFilter.expense),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _Chip({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? AppUi.textPrimary(context) : AppUi.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? AppUi.textPrimary(context) : AppUi.border(context),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isActive
                ? Theme.of(context).scaffoldBackgroundColor
                : AppUi.textSecondary(context),
          ),
        ),
      ),
    );
  }
}

// ─── Grouped List ─────────────────────────────────────────────────────────────

class _GroupedList extends StatelessWidget {
  final List<TransactionModel> transactions;
  final Widget header;
  final Widget empty;
  const _GroupedList({
    required this.transactions,
    required this.header,
    required this.empty,
  });

  @override
  Widget build(BuildContext context) {
    // Group transactions by calendar day (already sorted newest first).
    final groups = <DateTime, List<TransactionModel>>{};
    for (final tx in transactions) {
      final day = DateTime(tx.date.year, tx.date.month, tx.date.day);
      groups.putIfAbsent(day, () => []).add(tx);
    }
    final days = groups.keys.toList();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    String dayLabel(DateTime d) {
      if (d == today) return 'Today';
      if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
      return DateFormat('EEEE, d MMMM').format(d);
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: days.isEmpty ? 2 : days.length + 1,
      itemBuilder: (ctx, index) {
        if (index == 0) return header;
        if (days.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 48),
            child: empty,
          );
        }
        final day = days[index - 1];
        final txs = groups[day]!;
        // Day total: money in minus money out, transfers excluded.
        final dayNet = txs
            .where((t) => t.category != 'Transfer')
            .fold<double>(0, (s, t) => s + t.signedAmount);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              color: AppUi.card(context),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      dayLabel(day),
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                  ),
                  Text(
                    CurrencyFormatter.formatWithSign(dayNet, symbol: symbol),
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
            ...txs.asMap().entries.map((entry) {
              final i = entry.key;
              final tx = entry.value;
              return _TxTile(
                transaction: tx,
                isLast: i == txs.length - 1,
                onEdit: () async {
                  final result = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => TransactionDetailScreen(
                        transaction: tx,
                      ),
                    ),
                  );
                  if (result == true && context.mounted) {
                    await context.read<TransactionProvider>().loadAll();
                  }
                },
                onDelete: () => _deleteTx(ctx, tx),
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _deleteTx(BuildContext context, TransactionModel tx) async {
    if (await redirectIfLoanLinked(context, tx) || !context.mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete Transaction',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(
          'Delete "${tx.title}"?',
          style: GoogleFonts.inter(
              color: Theme.of(context).textTheme.bodyMedium?.color ??
                  Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: GoogleFonts.inter(
                    color: Theme.of(context).textTheme.bodyMedium?.color ??
                        Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete',
                style: GoogleFonts.inter(
                    color: AppColors.expense, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted && tx.id != null) {
      try {
        await context.read<TransactionProvider>().deleteTransaction(tx.id!);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e')),
          );
        }
      }
    }
  }
}

// ─── Transaction Tile ─────────────────────────────────────────────────────────

class _TxTile extends StatelessWidget {
  final TransactionModel transaction;
  final bool isLast;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _TxTile({
    required this.transaction,
    required this.isLast,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final categoryProvider = context.watch<CategoryProvider>();
    final walletProvider = context.watch<WalletProvider>();
    final type =
        transaction.isIncome ? CategoryType.income : CategoryType.expense;
    final settings = context.watch<SettingsProvider>();
    final isIncome = transaction.isIncome;

    final isTransfer = transaction.category == 'Transfer';
    final matchingWallets =
        walletProvider.wallets.where((w) => w.name == transaction.walletName);
    final transferWallet = (isTransfer && matchingWallets.isNotEmpty)
        ? matchingWallets.first
        : null;

    final Color bgColor;
    final IconData iconData;
    if (isTransfer && transferWallet != null) {
      bgColor = Color(transferWallet.colorValue);
      iconData = WalletIconHelper.fromCodePoint(transferWallet.iconCodePoint);
    } else {
      final cat = categoryProvider.findByName(transaction.category, type) ??
          (type == CategoryType.income
              ? AppCategory.defaultIncomeCategories.last
              : AppCategory.defaultExpenseCategories.last);
      bgColor = cat.color;
      iconData = cat.icon;
    }

    return InkWell(
      onTap: isTransfer ? null : onEdit,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          border: isLast
              ? null
              : Border(bottom: BorderSide(color: AppUi.border(context))),
        ),
        child: Row(
          children: [
            IconTile(icon: iconData, color: bgColor, size: 44),
            const SizedBox(width: 14),
            // Title + date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).textTheme.titleLarge?.color ??
                          Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    transaction.walletName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Theme.of(context).textTheme.bodyMedium?.color ??
                          Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Amount
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyFormatter.formatWithSign(transaction.signedAmount,
                          symbol: settings.currencySymbol),
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isIncome ? AppColors.income : AppColors.expense,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('h:mm a').format(transaction.date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Theme.of(context).textTheme.bodySmall?.color ??
                          Colors.white,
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

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final bool hasSearch;
  const _EmptyState({required this.hasSearch});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            hasSearch ? Icons.search_off_rounded : Icons.receipt_long_outlined,
            size: 64,
            color: Theme.of(context).textTheme.bodySmall?.color ?? Colors.white,
          ),
          const SizedBox(height: 16),
          Text(
            hasSearch ? 'No results found' : 'No transactions yet',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color:
                  Theme.of(context).textTheme.bodyMedium?.color ?? Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasSearch
                ? 'Try a different search term'
                : 'Nothing this month yet.\nTap + to add a transaction.',
            style: GoogleFonts.inter(
                fontSize: 13,
                color: Theme.of(context).textTheme.bodySmall?.color ??
                    Colors.white),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
