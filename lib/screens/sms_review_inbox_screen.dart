import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/category_model.dart';
import '../models/sms_draft_model.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../services/balance_rules.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/sms_draft_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/sms_parser.dart';
import '../widgets/form_rows.dart';
import '../widgets/sms_message_card.dart';
import '../widgets/ui_kit.dart';
import 'sms_capture_screen.dart';

/// Review inbox: every captured bank SMS waits here as a draft. Nothing
/// becomes a transaction until it is saved.
class SmsReviewInboxScreen extends StatefulWidget {
  const SmsReviewInboxScreen({super.key});

  @override
  State<SmsReviewInboxScreen> createState() => _SmsReviewInboxScreenState();
}

/// Income green dark enough to read as text on a light card (4.5:1).
Color _incomeText(BuildContext context) =>
    AppUi.isDark(context) ? AppColors.income : const Color(0xFF00775F);

TextStyle _figure(BuildContext context, double size,
        {FontWeight weight = FontWeight.w600, Color? color}) =>
    GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppUi.textPrimary(context),
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// "HNB · ••8254", the account an SMS came from.
String _source(SmsDraftModel d) {
  final last4 = d.accountLast4?.trim() ?? '';
  return last4.isEmpty ? d.bank : '${d.bank} · ••$last4';
}

String _plural(int n, String one, String many) => n == 1 ? one : many;

/// Short reason on a message the app isn't sure is a payment.
String _doubtLabel(SmsDoubt d) => switch (d) {
      SmsDoubt.promotion => 'Looks like a promotion',
      SmsDoubt.reminder => 'Card statement or reminder',
      SmsDoubt.unclear => 'No payment words found',
    };

IconData _doubtIcon(SmsDoubt d) => switch (d) {
      SmsDoubt.promotion => Icons.campaign_outlined,
      SmsDoubt.reminder => Icons.receipt_long_outlined,
      SmsDoubt.unclear => Icons.help_outline_rounded,
    };

class _SmsReviewInboxScreenState extends State<SmsReviewInboxScreen> {
  bool _savingAll = false;

  @override
  void initState() {
    super.initState();
    // Bring in anything the receiver queued since the last import.
    context.read<SmsDraftProvider>().refresh();
  }

  Future<void> _saveAll(List<SmsDraftModel> pending) async {
    if (_savingAll) return;
    setState(() => _savingAll = true);
    final smsProvider = context.read<SmsDraftProvider>();
    final txProvider = context.read<TransactionProvider>();
    final walletProvider = context.read<WalletProvider>();
    final messenger = ScaffoldMessenger.of(context);
    var count = 0;
    var transfers = 0;
    try {
      // A copy: saving changes the provider's list underneath us.
      for (final d in List.of(pending)) {
        if (d.isWithdrawal) {
          final wallets = walletProvider.wallets;
          final from = SmsDraftProvider.bestBankWallet(wallets, d.bank,
              last4: d.accountLast4);
          final to = SmsDraftProvider.bestCashWallet(wallets);
          if (from != null && to != null && from.id != to.id) {
            await walletProvider.transferBetweenWallets(
              fromId: from.id!,
              toId: to.id!,
              adjustFrom: !BalanceRules.alreadyCounted(
                  from, d.transactionDate ?? DateTime.now()),
              amount: d.amount,
              date: d.transactionDate ?? DateTime.now(),
              note: SmsDraftProvider.describe(d),
              smsBody: SmsDraftProvider.messageText(d),
            );
            transfers++;
          } else {
            await txProvider.addTransaction(smsProvider
                .toTransaction(d)
                .copyWith(walletName: from?.name ?? 'Cash'));
          }
        } else {
          await txProvider.addTransaction(smsProvider.toTransaction(d));
        }
        await smsProvider.markSaved(d.id!);
        count++;
      }
    } finally {
      if (mounted) setState(() => _savingAll = false);
    }
    HapticFeedback.lightImpact();
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(
        transfers == 0
            ? 'Saved $count ${_plural(count, 'transaction', 'transactions')}'
            : 'Saved $count · $transfers as ${_plural(transfers, 'a transfer', 'transfers')} to cash',
        style: GoogleFonts.inter(fontSize: 14),
      ),
    ));
  }

  Future<void> _confirmClear(int count) async {
    final provider = context.read<SmsDraftProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Clear all drafts?',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
        content: Text(
          'The $count ${_plural(count, 'message', 'messages')} waiting here '
          'will be removed. Nothing is saved as a transaction.',
          style: GoogleFonts.inter(fontSize: 15, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter(fontSize: 15)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppUi.errorText(ctx)),
            child: Text('Clear Drafts',
                style: GoogleFonts.inter(
                    fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (confirmed == true) await provider.clearAllDrafts();
  }

  Future<void> _dismissAll(List<SmsDraftModel> drafts) async {
    final provider = context.read<SmsDraftProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ids = [for (final d in drafts) d.id!];
    await provider.dismissDrafts(ids);
    HapticFeedback.lightImpact();
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(
        'Dismissed ${ids.length} ${_plural(ids.length, 'message', 'messages')}',
        style: GoogleFonts.inter(fontSize: 14),
      ),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => provider.restoreDrafts(ids),
      ),
    ));
  }

  void _openReview(SmsDraftModel draft) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
        child: _ReviewSheet(draft: draft),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SmsDraftProvider>();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    context.watch<CategoryProvider>();
    final pending = List.of(provider.pendingDrafts)
      ..sort((a, b) => (b.transactionDate ?? b.createdAt)
          .compareTo(a.transactionDate ?? a.createdAt));

    // Withdrawals only move money to cash, so they are not counted as out.
    // Messages that read like adverts or statement reminders wait apart,
    // for the person to decide; Save All and the totals leave them out.
    final doubts = {
      for (final d in pending) d.id: SmsDraftProvider.doubtOf(d),
    };
    final unsure = [
      for (final d in pending)
        if (doubts[d.id] != null) d
    ];
    final sure = [
      for (final d in pending)
        if (doubts[d.id] == null) d
    ];

    final out = sure
        .where((d) => d.txType == TransactionType.expense && !d.isWithdrawal)
        .fold(0.0, (s, d) => s + d.amount);
    final inn = sure
        .where((d) => d.txType == TransactionType.income)
        .fold(0.0, (s, d) => s + d.amount);

    // Group by day, newest first.
    final groups = <DateTime, List<SmsDraftModel>>{};
    for (final d in sure) {
      final t = d.transactionDate ?? d.createdAt;
      groups.putIfAbsent(DateTime(t.year, t.month, t.day), () => []).add(d);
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
          'Review Inbox',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
        actions: [
          if (pending.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: 'Clear all drafts',
                style: AppUi.roundIconStyle(context),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed:
                    _savingAll ? null : () => _confirmClear(pending.length),
              ),
            ),
        ],
      ),
      body: pending.isEmpty
          ? _EmptyState(enabled: provider.enabled)
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${pending.length} ${_plural(pending.length, 'message', 'messages')} waiting',
                        style: GoogleFonts.inter(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (out > 0)
                            '${CurrencyFormatter.format(out, symbol: symbol)} out',
                          if (inn > 0)
                            '${CurrencyFormatter.format(inn, symbol: symbol)} in',
                          'nothing is saved until you confirm',
                        ].join(' · '),
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          height: 1.4,
                          color: AppUi.textSecondary(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                if (unsure.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 24, 0, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Not sure these are payments',
                                style: GoogleFonts.inter(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppUi.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'They mention an offer or a card reminder. '
                                'Open one to save it if money really moved.',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: AppUi.textSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed:
                              _savingAll ? null : () => _dismissAll(unsure),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          child: Text(
                            unsure.length == 1 ? 'Dismiss' : 'Dismiss All',
                            style: GoogleFonts.inter(
                                fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: AppUi.cardDecoration(context),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < unsure.length; i++) ...[
                          if (i > 0)
                            Divider(
                                height: 1,
                                thickness: 1,
                                indent: 76,
                                color: AppUi.border(context)),
                          _DraftRow(
                            draft: unsure[i],
                            symbol: symbol,
                            doubt: doubts[unsure[i].id],
                            onTap: _savingAll
                                ? null
                                : () => _openReview(unsure[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
                    child: Text(
                      CurrencyFormatter.relativeDate(entry.key),
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textSecondary(context),
                      ),
                    ),
                  ),
                  Container(
                    decoration: AppUi.cardDecoration(context),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.value.length; i++) ...[
                          if (i > 0)
                            Divider(
                                height: 1,
                                thickness: 1,
                                indent: 76,
                                color: AppUi.border(context)),
                          _DraftRow(
                            draft: entry.value[i],
                            symbol: symbol,
                            onTap: _savingAll
                                ? null
                                : () => _openReview(entry.value[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const FormHintText(
                  'Tap a message to check it, change it or dismiss it',
                  padding: EdgeInsets.symmetric(horizontal: 4),
                ),
              ],
            ),
      bottomNavigationBar: sure.isEmpty
          ? null
          : FormSaveButton(
              label: sure.length == 1 ? 'Save It' : 'Save All ${sure.length}',
              enabled: true,
              busy: _savingAll,
              onPressed: () => _saveAll(sure),
            ),
    );
  }
}

// ─── One captured message ────────────────────────────────────────────────────

class _DraftRow extends StatelessWidget {
  final SmsDraftModel draft;
  final String symbol;
  final SmsDoubt? doubt;
  final VoidCallback? onTap;

  const _DraftRow({
    required this.draft,
    required this.symbol,
    required this.onTap,
    this.doubt,
  });

  @override
  Widget build(BuildContext context) {
    final isIncome = draft.txType == TransactionType.income;
    final isWithdrawal = draft.isWithdrawal;

    IconData icon = Icons.swap_horiz_rounded;
    Color color = AppColors.catOther;
    if (doubt != null) {
      icon = _doubtIcon(doubt!);
    } else if (!isWithdrawal) {
      final c = context.read<CategoryProvider>().findByName(draft.category,
          isIncome ? CategoryType.income : CategoryType.expense);
      icon = c?.icon ?? Icons.more_horiz_rounded;
      color = c?.color ?? AppColors.catOther;
    }

    final amount = CurrencyFormatter.format(draft.amount, symbol: symbol);
    final title =
        isWithdrawal && doubt == null ? 'Cash withdrawal' : draft.title;
    final subtitle = doubt != null
        ? '${_doubtLabel(doubt!)} · ${_source(draft)}'
        : isWithdrawal
            ? _source(draft)
            : '${_source(draft)} · ${draft.category}';
    final amountColor = doubt != null
        ? AppUi.textSecondary(context)
        : (isIncome ? _incomeText(context) : null);
    final time = draft.transactionDate == null
        ? null
        : DateFormat('h:mm a').format(draft.transactionDate!);

    return Semantics(
      button: true,
      label: '$title, ${isIncome ? 'received' : 'paid'} $amount, $subtitle',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              CategoryBadge(icon: icon, color: color, size: 44),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppUi.textSecondary(context)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isIncome ? '+$amount' : amount,
                    style: _figure(context, 16, color: amountColor),
                  ),
                  if (time != null) ...[
                    const SizedBox(height: 2),
                    Text(time,
                        style: _figure(context, 13,
                            weight: FontWeight.w400,
                            color: AppUi.textSecondary(context))),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Review sheet ────────────────────────────────────────────────────────────

class _ReviewSheet extends StatefulWidget {
  final SmsDraftModel draft;
  const _ReviewSheet({required this.draft});

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late DraftKind _kind;
  late String _category;
  late String _wallet;
  late DateTime? _date;
  int? _fromWalletId;
  int? _toWalletId;
  bool _saving = false;

  TransactionType get _type => _kind == DraftKind.income
      ? TransactionType.income
      : TransactionType.expense;

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    _titleController = TextEditingController(text: d.title);
    _amountController = TextEditingController(
        text: d.amount == d.amount.roundToDouble()
            ? d.amount.toStringAsFixed(0)
            : d.amount.toStringAsFixed(2));
    _kind = d.kind;
    _category = d.category;
    _wallet = d.walletName;
    _date = d.transactionDate;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  double get _amount =>
      double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;

  WalletModel? _walletById(List<WalletModel> wallets, int? id) {
    if (id == null) return null;
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
  }

  WalletModel? _from(List<WalletModel> wallets) =>
      _walletById(wallets, _fromWalletId) ??
      SmsDraftProvider.bestBankWallet(wallets, widget.draft.bank,
          last4: widget.draft.accountLast4);

  WalletModel? _to(List<WalletModel> wallets) =>
      _walletById(wallets, _toWalletId) ??
      SmsDraftProvider.bestCashWallet(wallets);

  String? _accountsError(List<WalletModel> wallets) {
    if (_kind != DraftKind.withdrawal) return null;
    final from = _from(wallets);
    final to = _to(wallets);
    if (from == null || to == null) {
      return 'Add the bank account and a cash account first';
    }
    if (from.id == to.id) return 'Choose two different accounts';
    return null;
  }

  void _setKind(DraftKind k) {
    setState(() {
      _kind = k;
      if (k == DraftKind.withdrawal) {
        _category = 'Other';
      } else {
        final names = context
            .read<CategoryProvider>()
            .categoriesForType(k == DraftKind.income
                ? CategoryType.income
                : CategoryType.expense)
            .map((c) => c.name);
        if (!names.contains(_category)) _category = 'Other';
      }
    });
  }

  Future<void> _pickCategory() async {
    final cType = _type == TransactionType.income
        ? CategoryType.income
        : CategoryType.expense;
    final cats = context.read<CategoryProvider>().categoriesForType(cType);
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
              if (!cats.any((c) => c.name == _category))
                FormSheetOption(
                  icon: Icons.more_horiz_rounded,
                  color: AppColors.catOther,
                  title: _category,
                  selected: true,
                  onTap: () => Navigator.pop(sheetContext, _category),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _category = picked);
  }

  Future<WalletModel?> _pickAccount(String title, int? selectedId) {
    final wallets = context.read<WalletProvider>().wallets;
    return showModalBottomSheet<WalletModel>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => FormSheet(
        title: title,
        child: Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final w in wallets)
                FormSheetOption(
                  icon: w.icon,
                  color: w.color,
                  title: w.name,
                  subtitle: w.bankLabel ?? w.subtitle,
                  selected: w.id == selectedId,
                  onTap: () => Navigator.pop(sheetContext, w),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _date ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(now) ? now : current,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (picked != null && mounted) {
      // Keep the time the SMS gave.
      setState(() => _date = DateTime(
          picked.year, picked.month, picked.day, current.hour, current.minute));
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final wallets = context.read<WalletProvider>().wallets;
    if (_amount <= 0 || _accountsError(wallets) != null) return;
    setState(() => _saving = true);

    final provider = context.read<SmsDraftProvider>();
    final updated = widget.draft.copyWith(
      title: _titleController.text.trim().isEmpty
          ? widget.draft.bank
          : _titleController.text.trim(),
      amount: _amount,
      txType: _type,
      kind: _kind,
      category: _category,
      walletName: _kind == DraftKind.withdrawal ? null : _wallet,
      transactionDate: _date,
    );

    try {
      if (_kind == DraftKind.withdrawal) {
        final walletProvider = context.read<WalletProvider>();
        final from = _from(wallets)!;
        final to = _to(wallets)!;
        await walletProvider.transferBetweenWallets(
          fromId: from.id!,
          toId: to.id!,
          adjustFrom:
              !BalanceRules.alreadyCounted(from, _date ?? DateTime.now()),
          amount: _amount,
          date: _date ?? DateTime.now(),
          note: SmsDraftProvider.describe(updated),
          smsBody: SmsDraftProvider.messageText(updated),
        );
      } else {
        await context
            .read<TransactionProvider>()
            .addTransaction(provider.toTransaction(updated));
      }
      await provider.markSaved(widget.draft.id!);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      rethrow;
    }
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _dismiss() async {
    final provider = context.read<SmsDraftProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final original = widget.draft;
    await provider.dismissDraft(original.id!);
    if (mounted) Navigator.pop(context);
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content:
          Text('Message dismissed', style: GoogleFonts.inter(fontSize: 14)),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => provider
            .updateDraft(original.copyWith(status: SmsDraftStatus.draft)),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final wallets = context.watch<WalletProvider>().wallets;
    context.watch<CategoryProvider>();
    final isWithdrawal = _kind == DraftKind.withdrawal;
    final from = _from(wallets);
    final to = _to(wallets);
    final accountsError = _accountsError(wallets);
    final canSave = _amount > 0 && accountsError == null;
    final doubt = SmsDraftProvider.doubtOf(widget.draft);

    final cat = context.read<CategoryProvider>().findByName(
        _category,
        _type == TransactionType.income
            ? CategoryType.income
            : CategoryType.expense);

    Widget divider() => Divider(
        height: 1, thickness: 1, indent: 88, color: AppUi.border(context));

    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppUi.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Review Message',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    color: AppUi.textSecondary(context),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  if (doubt != null) ...[
                    _DoubtNote(doubt: doubt),
                    const SizedBox(height: 16),
                  ],
                  SmsMessageCard(draft: widget.draft),
                  const SizedBox(height: 24),
                  FormSegmented<DraftKind>(
                    options: const [
                      (DraftKind.expense, 'Expense'),
                      (DraftKind.withdrawal, 'Withdrawal'),
                      (DraftKind.income, 'Income'),
                    ],
                    selected: _kind,
                    onChanged: _setKind,
                  ),
                  const SizedBox(height: 24),
                  _AmountField(
                    controller: _amountController,
                    symbol: symbol,
                    onChanged: () => setState(() {}),
                  ),
                  if (_amount <= 0)
                    const Center(
                      child: FormErrorText(
                        'Enter the amount from the message',
                        padding: EdgeInsets.only(top: 8),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Container(
                    decoration: AppUi.cardDecoration(context),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _TitleRow(
                          controller: _titleController,
                          label: switch (_kind) {
                            DraftKind.expense => 'Paid to',
                            DraftKind.income => 'Received from',
                            DraftKind.withdrawal => 'Description',
                          },
                          hint: widget.draft.bank,
                        ),
                        divider(),
                        if (!isWithdrawal) ...[
                          _CategoryPickerRow(
                            icon: cat?.icon ?? Icons.more_horiz_rounded,
                            color: cat?.color ?? AppColors.catOther,
                            value: _category,
                            onTap: _pickCategory,
                          ),
                          divider(),
                          FormPickerRow(
                            leading: Icons.account_balance_wallet_outlined,
                            label: 'Account',
                            value: _wallet,
                            onTap: () async {
                              final current = wallets
                                  .where((w) => w.name == _wallet)
                                  .firstOrNull;
                              final w =
                                  await _pickAccount('Account', current?.id);
                              if (w != null && mounted) {
                                setState(() => _wallet = w.name);
                              }
                            },
                          ),
                        ] else ...[
                          FormPickerRow(
                            leading: Icons.account_balance_outlined,
                            label: 'From',
                            value: from?.name ?? 'Choose an account',
                            muted: from == null,
                            onTap: () async {
                              final w = await _pickAccount('From', from?.id);
                              if (w != null && mounted) {
                                setState(() => _fromWalletId = w.id);
                              }
                            },
                          ),
                          divider(),
                          FormPickerRow(
                            leading: Icons.payments_outlined,
                            label: 'To',
                            value: to?.name ?? 'Choose an account',
                            muted: to == null,
                            onTap: () async {
                              final w = await _pickAccount('To', to?.id);
                              if (w != null && mounted) {
                                setState(() => _toWalletId = w.id);
                              }
                            },
                          ),
                        ],
                        divider(),
                        FormPickerRow(
                          leading: Icons.event_outlined,
                          label: 'Date',
                          value: _date == null
                              ? 'When it was received'
                              : '${CurrencyFormatter.relativeDate(_date!)}, '
                                  '${DateFormat('h:mm a').format(_date!)}',
                          muted: _date == null,
                          onTap: _pickDate,
                        ),
                      ],
                    ),
                  ),
                  if (accountsError != null)
                    FormErrorText(
                      accountsError,
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _saving ? null : _dismiss,
                    style: TextButton.styleFrom(
                      foregroundColor: AppUi.textSecondary(context),
                      minimumSize: const Size(112, 56),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(doubt != null ? 'Not a Payment' : 'Dismiss',
                        style: GoogleFonts.inter(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        onPressed: canSave ? (_saving ? () {} : _save) : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppUi.raised(context),
                          disabledForegroundColor: AppUi.textHint(context),
                          shape: const StadiumBorder(),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2),
                              )
                            : Text(
                                doubt != null
                                    ? 'Save Anyway'
                                    : (isWithdrawal ? 'Save Transfer' : 'Save'),
                                style: GoogleFonts.inter(
                                    fontSize: 16, fontWeight: FontWeight.w600),
                              ),
                      ),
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

/// Says why the app isn't sure this message is a payment.
class _DoubtNote extends StatelessWidget {
  final SmsDoubt doubt;
  const _DoubtNote({required this.doubt});

  @override
  Widget build(BuildContext context) {
    final title = switch (doubt) {
      SmsDoubt.promotion => 'This looks like a promotion',
      SmsDoubt.reminder => 'This looks like a card statement or reminder',
      SmsDoubt.unclear => 'This may not be a payment',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_doubtIcon(doubt),
              size: 20, color: AppUi.textSecondary(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Save it only if money really moved. Otherwise choose '
                  'Not a Payment.',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    height: 1.35,
                    color: AppUi.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String symbol;
  final VoidCallback onChanged;

  const _AmountField({
    required this.controller,
    required this.symbol,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          symbol,
          style: GoogleFonts.inter(
            fontSize: 24,
            fontWeight: FontWeight.w500,
            color: AppUi.textHint(context),
          ),
        ),
        const SizedBox(width: 8),
        IntrinsicWidth(
          child: TextField(
            controller: controller,
            onChanged: (_) => onChanged(),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: _figure(context, 44),
            decoration: bareInput(
              hintText: '0',
              hintStyle: _figure(context, 44, color: AppUi.textHint(context)),
            ),
          ),
        ),
      ],
    );
  }
}

class _TitleRow extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;

  const _TitleRow({
    required this.controller,
    required this.label,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          const FormRowIcon(Icons.storefront_outlined),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
                const SizedBox(height: 2),
                TextField(
                  controller: controller,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  style: GoogleFonts.inter(
                      fontSize: 18, color: AppUi.textPrimary(context)),
                  decoration: bareInput(
                    counterText: '',
                    hintText: hint,
                    hintStyle: GoogleFonts.inter(
                        fontSize: 18, color: AppUi.textHint(context)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Like [FormPickerRow], with the category's own badge as the icon.
class _CategoryPickerRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final VoidCallback onTap;

  const _CategoryPickerRow({
    required this.icon,
    required this.color,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Category, $value',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              CategoryBadge(icon: icon, color: color, size: 52),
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
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 18, color: AppUi.textPrimary(context)),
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

// ─── Empty ───────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final bool enabled;
  const _EmptyState({required this.enabled});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppUi.raised(context),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                enabled ? Icons.mark_chat_read_outlined : Icons.sms_outlined,
                size: 32,
                color: AppUi.textSecondary(context),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              enabled ? 'All caught up' : 'Auto Capture is off',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              enabled
                  ? 'New bank SMS wait here until you check and save them'
                  : 'Turn it on and bank SMS will wait here for you to check '
                      'before anything is saved',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 15,
                height: 1.4,
                color: AppUi.textSecondary(context),
              ),
            ),
            if (!enabled) ...[
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const SmsCaptureScreen()),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(220, 52),
                  shape: const StadiumBorder(),
                ),
                child: Text('Set Up Auto Capture',
                    style: GoogleFonts.inter(
                        fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
