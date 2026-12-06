import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../models/investment_model.dart';
import '../providers/investment_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/gain_style.dart';
import '../widgets/ui_kit.dart';
import 'add_investment_screen.dart';
import 'investment_detail_screen.dart';

/// Everything invested, in one place: stocks, fixed deposits, gold and unit
/// trusts, with what each is worth today.
class GrowScreen extends StatefulWidget {
  const GrowScreen({super.key});

  @override
  State<GrowScreen> createState() => _GrowScreenState();
}

class _GrowScreenState extends State<GrowScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<InvestmentProvider>();
      if (p.hasStocks && p.lastRefresh == null) p.refreshPrices();
    });
  }

  Future<void> _add(InvestmentType type) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AddInvestmentScreen(type: type),
    ));
  }

  Future<void> _chooseType() async {
    final picked = await showModalBottomSheet<InvestmentType>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => FormSheet(
        title: 'What did you invest in?',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in InvestmentType.values)
              FormSheetOption(
                icon: t.icon,
                color: AppUi.textSecondary(sheetContext),
                title: t.singular,
                subtitle: t.blurb,
                selected: false,
                onTap: () => Navigator.pop(sheetContext, t),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await _add(picked);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InvestmentProvider>();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final now = DateTime.now();
    final empty = provider.items.isEmpty;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        centerTitle: true,
        title: Text(
          'Grow',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        actions: [
          if (!empty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                tooltip: 'Add investment',
                style: AppUi.roundIconStyle(context),
                icon: const Icon(Icons.add_rounded),
                onPressed: _chooseType,
              ),
            ),
        ],
      ),
      body: provider.isLoading && empty
          ? const Center(child: CircularProgressIndicator())
          : empty
              ? _EmptyState(onPick: _add)
              : RefreshIndicator(
                  onRefresh: provider.refreshPrices,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 32),
                    children: [
                      _Summary(
                        value: provider.totalValue(now),
                        invested: provider.totalInvested(),
                        gain: provider.totalGain(now),
                        percent: provider.totalGainPercent(now),
                        symbol: symbol,
                      ),
                      if (provider.hasStocks)
                        _PriceStatus(provider: provider),
                      for (final type in InvestmentType.values)
                        if (provider.ofType(type).isNotEmpty)
                          _Group(
                            type: type,
                            items: provider.ofType(type),
                            total: provider.valueOfType(type, now),
                            share: provider.totalValue(now) <= 0
                                ? 0
                                : provider.valueOfType(type, now) /
                                    provider.totalValue(now),
                            symbol: symbol,
                            now: now,
                          ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                        child: PillButton(
                          label: 'Add investment',
                          icon: Icons.add_rounded,
                          expand: true,
                          onTap: _chooseType,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                        child: Text(
                          'Values are estimates. Stock prices come from the Colombo Stock Exchange website and can be delayed or unavailable.',
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              height: 1.4,
                              color: AppUi.textHint(context)),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final ValueChanged<InvestmentType> onPick;
  const _EmptyState({required this.onPick});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Keep track of what you invest in',
                style: GoogleFonts.inter(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  height: 1.2,
                  color: AppUi.textPrimary(context),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Add what you hold and see what it is worth today, in one place.',
                style: GoogleFonts.inter(
                    fontSize: 15,
                    height: 1.4,
                    color: AppUi.textSecondary(context)),
              ),
            ],
          ),
        ),
        for (final t in InvestmentType.values) ...[
          Divider(
              height: 1, indent: 20, color: AppUi.border(context)),
          FormSheetOption(
            icon: t.icon,
            color: AppUi.textSecondary(context),
            title: t.singular,
            subtitle: t.blurb,
            selected: false,
            onTap: () => onPick(t),
          ),
        ],
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  final double value;
  final double invested;
  final double gain;
  final double percent;
  final String symbol;

  const _Summary({
    required this.value,
    required this.invested,
    required this.gain,
    required this.percent,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final color = gainColor(context, gain);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(
        children: [
          Text('Worth today',
              style: GoogleFonts.inter(
                  fontSize: 15, color: AppUi.textSecondary(context))),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              CurrencyFormatter.format(value, symbol: symbol),
              maxLines: 1,
              style: GoogleFonts.inter(
                fontSize: 48,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.5,
                color: AppUi.textPrimary(context),
                fontFeatures: const [ui.FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(gainIcon(gain), color: color, size: 26),
              Flexible(
                child: Text(
                  '${signedMoney(gain, symbol)}  (${signedPercent(percent)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: color,
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'on ${CurrencyFormatter.format(invested, symbol: symbol)} put in',
            style: GoogleFonts.inter(
                fontSize: 14, color: AppUi.textSecondary(context)),
          ),
        ],
      ),
    );
  }
}

/// One line under the summary about how fresh the stock prices are.
class _PriceStatus extends StatelessWidget {
  final InvestmentProvider provider;
  const _PriceStatus({required this.provider});

  @override
  Widget build(BuildContext context) {
    final muted = AppUi.textSecondary(context);
    final style = GoogleFonts.inter(fontSize: 13, color: muted);
    final Widget child;
    if (provider.refreshing) {
      child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 8),
          Text('Updating stock prices', style: style),
        ],
      );
    } else if (provider.refreshError != null) {
      child = Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text("Couldn't update stock prices. ${provider.refreshError}. ",
              textAlign: TextAlign.center, style: style),
          InkWell(
            onTap: provider.refreshPrices,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Try again',
                  style: style.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppUi.textPrimary(context))),
            ),
          ),
        ],
      );
    } else if (provider.lastRefresh != null) {
      child = Text(
        'Stock prices from the Colombo Stock Exchange, ${DateFormat('d MMM, h:mm a').format(provider.lastRefresh!)}',
        textAlign: TextAlign.center,
        style: style,
      );
    } else {
      child = Text('Stock prices not updated yet. Pull down to update.',
          textAlign: TextAlign.center, style: style);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Semantics(liveRegion: true, child: child),
    );
  }
}

class _Group extends StatelessWidget {
  final InvestmentType type;
  final List<Investment> items;
  final double total;
  final double share;
  final String symbol;
  final DateTime now;

  const _Group({
    required this.type,
    required this.items,
    required this.total,
    required this.share,
    required this.symbol,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    type.label,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                ),
                Text(
                  '${CurrencyFormatter.format(total, symbol: symbol)}  ·  ${(share * 100).round()}%',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppUi.textSecondary(context),
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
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
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    Divider(
                        height: 1,
                        indent: 16,
                        color: AppUi.border(context)),
                  _Row(item: items[i], symbol: symbol, now: now),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _rowSubtitle(Investment i, String symbol) {
  String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
  String qty(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
  switch (i.type) {
    case InvestmentType.stock:
      return '${qty(i.quantity)} ${i.quantity == 1 ? 'share' : 'shares'}  ·  bought at ${money(i.buyPrice)}';
    case InvestmentType.fixedDeposit:
      final m = i.maturityDate;
      final rate = i.interestRate;
      return [
        if (rate != null) '${qty(rate)}% a year',
        if (m != null) 'matures ${DateFormat('d MMM yyyy').format(m)}',
      ].join('  ·  ');
    case InvestmentType.gold:
      return '${qty(i.quantity)} g  ·  bought at ${money(i.buyPrice)} per gram';
    case InvestmentType.unitTrust:
      return '${qty(i.quantity)} units  ·  bought at ${money(i.buyPrice)}';
  }
}

class _Row extends StatelessWidget {
  final Investment item;
  final String symbol;
  final DateTime now;
  const _Row({required this.item, required this.symbol, required this.now});

  @override
  Widget build(BuildContext context) {
    final gain = item.gainAt(now);
    final color = gainColor(context, gain);
    final title = item.type == InvestmentType.stock && item.symbol != null
        ? item.symbol!.split('.').first
        : item.name;
    final sub = _rowSubtitle(item, symbol);
    final waiting = item.type == InvestmentType.stock && !item.hasLivePrice;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => InvestmentDetailScreen(id: item.id!),
      )),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context))),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppUi.textSecondary(context))),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.format(item.valueAt(now), symbol: symbol),
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  waiting
                      ? 'No price yet'
                      : signedPercent(item.gainPercentAt(now)),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: waiting ? AppUi.textHint(context) : color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
