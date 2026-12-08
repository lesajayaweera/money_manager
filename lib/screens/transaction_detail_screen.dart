import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/transaction_model.dart';
import '../models/category_model.dart';
import '../providers/transaction_provider.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/linked_record_dialog.dart';
import 'add_transaction_screen.dart';
import '../widgets/ui_kit.dart';

class TransactionDetailScreen extends StatefulWidget {
  final TransactionModel transaction;

  const TransactionDetailScreen({super.key, required this.transaction});

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  late TransactionModel _tx;

  @override
  void initState() {
    super.initState();
    _tx = widget.transaction;
  }

  /// True when this belongs to a lend record, which is where it is changed.
  Future<bool> _handledByRecord() async {
    if (!await redirectIfLoanLinked(context, _tx)) return false;
    if (!mounted) return true;
    // The record may have changed or removed this transaction meanwhile.
    final provider = context.read<TransactionProvider>();
    await provider.loadAll();
    if (!mounted) return true;
    final matches = provider.allTransactions.where((e) => e.id == _tx.id);
    if (matches.isEmpty) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _tx = matches.first);
    }
    return true;
  }

  void _showOptions() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkPrimarySurface
                        : AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.edit_outlined,
                      color: AppColors.primary, size: 18),
                ),
                title: Text('Edit Transaction',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w500)),
                onTap: () async {
                  Navigator.pop(context);
                  if (await _handledByRecord() || !mounted) return;
                  final result = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => AddTransactionScreen(
                        initialType: _tx.type,
                        editTransaction: _tx,
                      ),
                    ),
                  );
                  if (result == true && mounted) {
                    final provider = context.read<TransactionProvider>();
                    await provider.loadAll();
                    final updated = provider.allTransactions.firstWhere(
                      (e) => e.id == _tx.id,
                      orElse: () => _tx,
                    );
                    setState(() => _tx = updated);
                  }
                },
              ),
              ListTile(
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.expenseLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.delete_outline_rounded,
                      color: AppColors.expense, size: 18),
                ),
                title: Text('Delete Transaction',
                    style: GoogleFonts.inter(
                        color: AppColors.expense, fontWeight: FontWeight.w500)),
                onTap: () async {
                  Navigator.pop(context);
                  if (await _handledByRecord() || !mounted) return;
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      title: Text('Delete Transaction',
                          style:
                              GoogleFonts.inter(fontWeight: FontWeight.w700)),
                      content: Text(
                          'Are you sure you want to delete this transaction?',
                          style: GoogleFonts.inter()),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel')),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text('Delete',
                              style: GoogleFonts.inter(
                                  color: AppColors.expense)),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && mounted) {
                    final txProvider = context.read<TransactionProvider>();
                    final walletProvider = context.read<WalletProvider>();
                    final nav = Navigator.of(context);
                    await txProvider.deleteTransaction(_tx.id!);
                    if (mounted) {
                      await walletProvider.loadWallets();
                      nav.pop(true);
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final categoryProvider = context.watch<CategoryProvider>();
    final type = _tx.isIncome ? CategoryType.income : CategoryType.expense;
    final cat = categoryProvider.findByName(_tx.category, type) ??
        (type == CategoryType.income
            ? AppCategory.defaultIncomeCategories.last
            : AppCategory.defaultExpenseCategories.last);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          style: AppUi.roundIconStyle(context),
          icon: Icon(Icons.chevron_left_rounded,
              color: Theme.of(context).textTheme.titleLarge?.color ??
                  Colors.white),
          onPressed: () => Navigator.pop(context, true),
        ),
        title: Text(
          'Transaction Details',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color:
                Theme.of(context).textTheme.titleLarge?.color ?? Colors.white,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.more_vert_rounded,
                color: Theme.of(context).textTheme.titleLarge?.color ??
                    Colors.white),
            onPressed: _showOptions,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: Column(
          children: [
            // Amount Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: AppUi.cardDecoration(context),
              child: Column(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: cat.color,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(cat.icon, color: Colors.white, size: 28),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _tx.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).textTheme.titleLarge?.color ??
                          Colors.white,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      CurrencyFormatter.formatWithSign(_tx.signedAmount,
                          symbol: settings.currencySymbol),
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color:
                            _tx.isIncome ? AppColors.income : AppColors.expense,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Details List
            Container(
              decoration: AppUi.cardDecoration(context),
              child: Column(
                children: [
                  _buildDetailRow(
                    'Category',
                    _tx.category,
                    icon: Icons.category_rounded,
                  ),
                  _buildDivider(),
                  _buildDetailRow(
                    'Date',
                    CurrencyFormatter.shortDate(_tx.date),
                    icon: Icons.calendar_today_rounded,
                  ),
                  _buildDivider(),
                  _buildDetailRow(
                    'Time',
                    CurrencyFormatter.time(_tx.date),
                    icon: Icons.access_time_rounded,
                  ),
                  _buildDivider(),
                  _buildDetailRow(
                    'Wallet',
                    _tx.walletName,
                    icon: Icons.account_balance_wallet_rounded,
                  ),
                  if (_tx.note != null && _tx.note!.isNotEmpty) ...[
                    _buildDivider(),
                    _buildDetailRow(
                      'Note',
                      _tx.note!,
                      icon: Icons.notes_rounded,
                    ),
                  ],
                ],
              ),
            ),
            if (_tx.hasSmsBody) ...[
              const SizedBox(height: 16),
              _buildSmsNote(_tx.smsBody!.trim()),
            ],
          ],
        ),
      ),
    );
  }

  /// Notes card showing the bank SMS an auto-captured transaction came from.
  Widget _buildSmsNote(String message) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.color ?? Colors.white;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sms_outlined, size: 20, color: muted),
              const SizedBox(width: 12),
              Text(
                'Notes · SMS message',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? AppColors.darkPrimarySurface
                  : AppColors.primarySurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              message,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                height: 1.5,
                color: theme.textTheme.titleLarge?.color ?? Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {required IconData icon}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon,
              size: 20,
              color: Theme.of(context).textTheme.bodyMedium?.color ??
                  Colors.white),
          const SizedBox(width: 12),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 15,
              color:
                  Theme.of(context).textTheme.bodyMedium?.color ?? Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(
                fontSize: 15,
                color: Theme.of(context).textTheme.titleLarge?.color ??
                    Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Container(
      height: 1,
      color: const Color(0xFFF5F5F5),
      margin: const EdgeInsets.symmetric(horizontal: 20),
    );
  }
}
