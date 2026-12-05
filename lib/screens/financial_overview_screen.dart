import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/lend_borrow_model.dart';
import '../models/wallet_model.dart';
import '../providers/lend_borrow_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'lend_borrow_detail_screen.dart';
import 'wallet_detail_screen.dart';

/// Net worth: what you have in your accounts, minus what you owe, laid out
/// like the two sides of a passbook.
class FinancialOverviewScreen extends StatefulWidget {
  const FinancialOverviewScreen({super.key});

  @override
  State<FinancialOverviewScreen> createState() =>
      _FinancialOverviewScreenState();
}

TextStyle _figure(BuildContext context, double size,
        {FontWeight weight = FontWeight.w600, Color? color}) =>
    GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppUi.textPrimary(context),
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// The "owe" side of the bar: the expense red, a little softer on dark.
Color _oweColor(BuildContext context) => AppUi.isDark(context)
    ? AppColors.expense.withValues(alpha: 0.85)
    : AppColors.expense;

/// One line on either side of the sheet.
class _Line {
  final String name;
  final String detail;
  final double amount;
  final IconData icon;
  final Color color;
  final bool late;
  final VoidCallback onTap;

  const _Line({
    required this.name,
    required this.detail,
    required this.amount,
    required this.icon,
    required this.color,
    required this.onTap,
    this.late = false,
  });
}

class _FinancialOverviewScreenState extends State<FinancialOverviewScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WalletProvider>().loadWallets();
      context.read<LendBorrowProvider>().loadEntries();
    });
  }

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final wallets = context.watch<WalletProvider>().wallets;
    final loans = context.watch<LendBorrowProvider>().borrowedEntries;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);

    final counted = wallets.where((w) => w.includeInTotal).toList();

    // Accounts in credit are yours; an account below zero (an overdrawn
    // account or a card balance) is money owed. Net worth is the same sum
    // either way.
    final own = <_Line>[
      for (final w in counted.where((w) => w.balance >= 0))
        _Line(
          name: w.name,
          detail: w.bankLabel ?? w.type.displayName,
          amount: w.balance,
          icon: w.icon,
          color: w.color,
          onTap: () => _open(WalletDetailScreen(wallet: w)),
        ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final owe = <_Line>[
      for (final w in counted.where((w) => w.balance < 0))
        _Line(
          name: w.name,
          detail: '${w.bankLabel ?? w.type.displayName} · below zero',
          amount: -w.balance,
          icon: w.icon,
          color: w.color,
          onTap: () => _open(WalletDetailScreen(wallet: w)),
        ),
      for (final e in loans.where(
          (e) => e.effectiveStatus != LendBorrowStatus.paid))
        if (e.amount - e.accumulatedAmount > 0)
          _Line(
            name: e.personName,
            detail: e.effectiveStatus == LendBorrowStatus.overdue
                ? 'Borrowed · was due ${DateFormat('d MMM').format(e.dueDate)}'
                : 'Borrowed · due ${DateFormat('d MMM').format(e.dueDate)}',
            amount: e.amount - e.accumulatedAmount,
            icon: Icons.person_outline_rounded,
            color: AppColors.catOther,
            late: e.effectiveStatus == LendBorrowStatus.overdue,
            onTap: () => _open(LendBorrowDetailScreen(entry: e)),
          ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final ownTotal = own.fold(0.0, (s, l) => s + l.amount);
    final oweTotal = owe.fold(0.0, (s, l) => s + l.amount);
    final net = ownTotal - oweTotal;

    final summary = ownTotal == 0 && oweTotal == 0
        ? 'Add an account to see what you\'re worth'
        : net >= 0
            ? 'You have ${money(net)} more than you owe'
            : 'You owe ${money(-net)} more than you have';

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        title: Text(
          'Net Worth',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          // ── Figure ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Net worth',
                  style: GoogleFonts.inter(
                      fontSize: 15, color: AppUi.textSecondary(context)),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(money(net), style: _figure(context, 40)),
                ),
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    height: 1.4,
                    color: AppUi.textSecondary(context),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _SplitCard(
            ownTotal: ownTotal,
            oweTotal: oweTotal,
            money: money,
          ),

          // ── What you have ───────────────────────────────────────────────
          _SideHeader(
            title: 'What you have',
            count: own.length,
            noun: ('account', 'accounts'),
          ),
          if (own.isEmpty)
            const _EmptyLine('No accounts counted in your total')
          else
            _LinesCard(lines: own, total: ownTotal, money: money),

          // ── What you owe ────────────────────────────────────────────────
          _SideHeader(
            title: 'What you owe',
            count: owe.length,
            noun: ('item', 'items'),
          ),
          if (owe.isEmpty)
            const _EmptyLine('Nothing to pay back')
          else
            _LinesCard(
              lines: owe,
              total: oweTotal,
              money: money,
              oweSide: true,
            ),

          const FormHintText(
            'Accounts you leave out of your total aren\'t counted. Money '
            'you lent counts once it\'s paid back into an account.',
            padding: EdgeInsets.fromLTRB(4, 16, 4, 0),
          ),
        ],
      ),
    );
  }
}

// ─── The two sides as one bar ────────────────────────────────────────────────

class _SplitCard extends StatelessWidget {
  final double ownTotal;
  final double oweTotal;
  final String Function(double) money;

  const _SplitCard({
    required this.ownTotal,
    required this.oweTotal,
    required this.money,
  });

  @override
  Widget build(BuildContext context) {
    final sum = ownTotal + oweTotal;
    final ownShare = sum == 0 ? 0.0 : ownTotal / sum;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: sum == 0
                ? 'Nothing recorded yet'
                : '${(ownShare * 100).round()} percent is yours, '
                    '${100 - (ownShare * 100).round()} percent is owed',
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ownShare),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, share, _) => _Bar(
                ownShare: share,
                hasOwe: oweTotal > 0,
                empty: sum == 0,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SideFigure(
                  label: 'You have',
                  value: money(ownTotal),
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _SideFigure(
                  label: 'You owe',
                  value: money(oweTotal),
                  color: _oweColor(context),
                  alignEnd: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final double ownShare;
  final bool hasOwe;
  final bool empty;

  const _Bar({
    required this.ownShare,
    required this.hasOwe,
    required this.empty,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 12,
      child: LayoutBuilder(builder: (context, c) {
        if (empty) {
          return DecoratedBox(
            decoration: BoxDecoration(
              color: AppUi.raised(context),
              borderRadius: BorderRadius.circular(6),
            ),
          );
        }
        // A sliver of debt stays visible, and a 2pt gap keeps the sides apart.
        final gap = hasOwe && ownShare > 0 ? 2.0 : 0.0;
        var ownWidth = (c.maxWidth - gap) * ownShare;
        if (hasOwe) ownWidth = ownWidth.clamp(0, c.maxWidth - gap - 6);
        return Row(
          children: [
            if (ownWidth > 0)
              Container(
                width: ownWidth,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.horizontal(
                    left: const Radius.circular(6),
                    right: Radius.circular(hasOwe ? 2 : 6),
                  ),
                ),
              ),
            if (hasOwe) ...[
              SizedBox(width: gap),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: _oweColor(context),
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(ownWidth > 0 ? 2 : 6),
                      right: const Radius.circular(6),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      }),
    );
  }
}

class _SideFigure extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool alignEnd;

  const _SideFigure({
    required this.label,
    required this.value,
    required this.color,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.inter(
                  fontSize: 14, color: AppUi.textSecondary(context)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: _figure(context, 18)),
        ),
      ],
    );
  }
}

// ─── The two sides as lists ──────────────────────────────────────────────────

class _SideHeader extends StatelessWidget {
  final String title;
  final int count;
  final (String, String) noun;

  const _SideHeader({
    required this.title,
    required this.count,
    required this.noun,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 32, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
              ),
            ),
          ),
          if (count > 0)
            Text(
              '$count ${count == 1 ? noun.$1 : noun.$2}',
              style: GoogleFonts.inter(
                  fontSize: 14, color: AppUi.textSecondary(context)),
            ),
        ],
      ),
    );
  }
}

class _LinesCard extends StatelessWidget {
  final List<_Line> lines;
  final double total;
  final String Function(double) money;
  final bool oweSide;

  const _LinesCard({
    required this.lines,
    required this.total,
    required this.money,
    this.oweSide = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppUi.cardDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 76,
                color: AppUi.border(context),
              ),
            _LineRow(
              line: lines[i],
              share: total == 0 ? 0 : lines[i].amount / total,
              money: money,
              oweSide: oweSide,
            ),
          ],
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  final _Line line;
  final double share;
  final String Function(double) money;
  final bool oweSide;

  const _LineRow({
    required this.line,
    required this.share,
    required this.money,
    required this.oweSide,
  });

  @override
  Widget build(BuildContext context) {
    final percent = '${(share * 100).round()}%';
    return Semantics(
      button: true,
      label: '${line.name}, ${line.detail}, ${money(line.amount)}, '
          '$percent of what you ${oweSide ? 'owe' : 'have'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: line.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              CategoryBadge(icon: line.icon, color: line.color, size: 44),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.name,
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
                      line.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: line.late
                            ? AppUi.errorText(context)
                            : AppUi.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(money(line.amount), style: _figure(context, 16)),
                  const SizedBox(height: 2),
                  Text(
                    percent,
                    style: _figure(context, 13,
                        weight: FontWeight.w400,
                        color: AppUi.textSecondary(context)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String text;
  const _EmptyLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: AppUi.cardDecoration(context),
      child: Text(
        text,
        style: GoogleFonts.inter(
            fontSize: 15, color: AppUi.textSecondary(context)),
      ),
    );
  }
}
