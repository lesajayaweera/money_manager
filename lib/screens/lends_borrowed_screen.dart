import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/lend_borrow_model.dart';
import '../providers/lend_borrow_provider.dart';
import '../providers/settings_provider.dart';
import 'add_lend_borrow_screen.dart';
import 'lend_borrow_detail_screen.dart';
import '../widgets/ui_kit.dart';

class LendsBorrowedScreen extends StatefulWidget {
  final int initialIndex;
  const LendsBorrowedScreen({super.key, this.initialIndex = 0});

  @override
  State<LendsBorrowedScreen> createState() => _LendsBorrowedScreenState();
}

class _LendsBorrowedScreenState extends State<LendsBorrowedScreen> {
  late int _tab = widget.initialIndex; // 0 = lent, 1 = borrowed

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LendBorrowProvider>().loadEntries();
    });
  }

  bool get _isLent => _tab == 0;

  Future<void> _openAddEntry() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddLendBorrowScreen(
          initialType: _isLent ? LendBorrowType.lent : LendBorrowType.borrowed,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LendBorrowProvider>();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    final entries = _isLent ? provider.lentEntries : provider.borrowedEntries;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: roundBackButton(context),
        title: const Text('Lends & Borrowed'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              style: AppUi.roundIconStyle(context),
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Add entry',
              onPressed: _openAddEntry,
            ),
          ),
        ],
      ),
      body: provider.isLoading && provider.entries.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: provider.loadEntries,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  _Segmented(
                    labels: const ['Lent', 'Borrowed'],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _isLent ? 'Owed to you' : 'You owe',
                    style: GoogleFonts.inter(
                        fontSize: 15, color: AppUi.textSecondary(context)),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      money(_isLent
                          ? provider.totalToReceive
                          : provider.totalToPay),
                      style: GoogleFonts.inter(
                        fontSize: 40,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                        color: AppUi.textPrimary(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: 'To receive',
                          value: money(provider.totalToReceive),
                          color: AppColors.income,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatTile(
                          label: 'To pay',
                          value: money(provider.totalToPay),
                          color: AppColors.expense,
                        ),
                      ),
                    ],
                  ),
                  SectionHeader(
                      _isLent ? 'People who owe you' : 'People you owe'),
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: EmptyHero(
                        emoji: _isLent ? '🤝' : '🧾',
                        title: _isLent ? 'Nothing lent' : 'Nothing borrowed',
                        message: _isLent
                            ? 'Lent someone money? Note it here with a due '
                                'date so you remember to collect it.'
                            : 'Borrowed money? Note it here with a due date '
                                'so you remember to pay it back.',
                        actionLabel: 'Add entry',
                        onAction: _openAddEntry,
                      ),
                    )
                  else
                    Container(
                      decoration: AppUi.cardDecoration(context),
                      child: Column(
                        children: [
                          for (var i = 0; i < entries.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                indent: 74,
                                endIndent: 16,
                                color: AppUi.border(context),
                              ),
                            _EntryTile(entry: entries[i], money: money),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

// ─── Segmented switch ─────────────────────────────────────────────────────────

class _Segmented extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const _Segmented(
      {required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppUi.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppUi.border(context)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: i == index
                        ? AppUi.textPrimary(context)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: i == index
                          ? AppUi.card(context)
                          : AppUi.textSecondary(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Entry row ────────────────────────────────────────────────────────────────

class _EntryTile extends StatelessWidget {
  final LendBorrowModel entry;
  final String Function(double) money;
  const _EntryTile({required this.entry, required this.money});

  @override
  Widget build(BuildContext context) {
    final initial =
        entry.personName.isNotEmpty ? entry.personName[0].toUpperCase() : '?';
    final palette = [
      AppColors.primary,
      AppColors.income,
      AppColors.expense,
      AppColors.budget,
      AppColors.spending,
    ];
    final color = palette[initial.codeUnitAt(0) % palette.length];
    final status = entry.effectiveStatus;

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LendBorrowDetailScreen(entry: entry),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppUi.raised(context),
                borderRadius: BorderRadius.circular(13),
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.personName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    status == LendBorrowStatus.paid
                        ? 'Paid back'
                        : '${status.label} · due ${CurrencyFormatter.shortDate(entry.dueDate)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: status == LendBorrowStatus.overdue
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: status == LendBorrowStatus.overdue
                          ? AppUi.errorText(context)
                          : AppUi.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              money(entry.amount),
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: entry.isLent ? AppColors.income : AppColors.expense,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
