import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/investment_model.dart';
import '../providers/investment_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/animated_money.dart';
import '../widgets/company_logo.dart';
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

class _GrowScreenState extends State<GrowScreen> with WidgetsBindingObserver {
  /// How often prices are looked up while this page is open.
  static const _every = Duration(seconds: 30);
  Timer? _timer;

  void _refresh() {
    if (!mounted) return;
    context.read<InvestmentProvider>().refreshIfStale(maxAge: _every);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _timer = Timer.periodic(_every, (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from another app: the prices may have moved a lot since.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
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

    // Each kind held gets a shade, darkest for the biggest share. The same
    // shade marks it in the bar and in its group heading.
    final worth = <InvestmentType, double>{
      for (final t in InvestmentType.values)
        if (provider.ofType(t).isNotEmpty) t: provider.valueOfType(t, now),
    };
    final ranked = worth.keys.toList()
      ..sort((a, b) => worth[b]!.compareTo(worth[a]!));
    final shades = <InvestmentType, double>{
      for (var i = 0; i < ranked.length; i++)
        ranked[i]: const [1.0, 0.6, 0.36, 0.2][i.clamp(0, 3)],
    };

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
                      if (provider.hasStocks) _PriceStatus(provider: provider),
                      if (ranked.length > 1)
                        _AllocationBar(
                            kinds: ranked, worth: worth, shades: shades),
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
                            shade: shades[type] ?? 1,
                            showKey: ranked.length > 1,
                            symbol: symbol,
                            now: now,
                          ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 32, 20, 0),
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
                  fontSize: 28,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: AppUi.textPrimary(context),
                ),
              ),
              const SizedBox(height: 12),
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
          Divider(height: 1, indent: 20, color: AppUi.border(context)),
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
            child: AnimatedMoney(
              value: value,
              symbol: symbol,
              style: GoogleFonts.inter(
                fontSize: 48,
                fontWeight: FontWeight.w600,
                letterSpacing: -1.2,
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
                    fontWeight: FontWeight.w500,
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

/// One line under the summary about how fresh the stock prices are. The dot
/// is green when they were updated in the last two minutes, grey when they
/// are older and red when the last update failed.
class _PriceStatus extends StatelessWidget {
  final InvestmentProvider provider;
  const _PriceStatus({required this.provider});

  @override
  Widget build(BuildContext context) {
    final style =
        GoogleFonts.inter(fontSize: 13, color: AppUi.textSecondary(context));
    final last = provider.lastRefresh;
    final fresh = last != null && DateTime.now().difference(last).inMinutes < 2;

    Widget dot(Color color) => Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        );

    final Widget child;
    if (provider.refreshing) {
      child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
              width: 12,
              height: 12,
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
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: dot(AppUi.errorText(context)),
          ),
          Text("Couldn't update stock prices. ${provider.refreshError}. ",
              textAlign: TextAlign.center, style: style),
          InkWell(
            onTap: provider.refreshPrices,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              child: Center(
                widthFactor: 1,
                child: Text('Try again',
                    style: style.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppUi.textPrimary(context))),
              ),
            ),
          ),
        ],
      );
    } else if (last != null) {
      child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          dot(fresh ? AppColors.income : AppUi.textHint(context)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Prices from the Colombo Stock Exchange, updated ${DateFormat('h:mm a').format(last)}',
              textAlign: TextAlign.center,
              style: style,
            ),
          ),
        ],
      );
    } else {
      child = Text('Stock prices not updated yet. Pull down to update.',
          textAlign: TextAlign.center, style: style);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Semantics(liveRegion: true, child: child),
    );
  }
}

/// The share of what you hold in each kind, as one bar.
class _AllocationBar extends StatelessWidget {
  final List<InvestmentType> kinds;
  final Map<InvestmentType, double> worth;
  final Map<InvestmentType, double> shades;
  const _AllocationBar(
      {required this.kinds, required this.worth, required this.shades});

  @override
  Widget build(BuildContext context) {
    final total = worth.values.fold(0.0, (a, b) => a + b);
    if (total <= 0) return const SizedBox.shrink();
    final ink = AppUi.textPrimary(context);
    final label = [
      for (final k in kinds) '${k.label} ${(worth[k]! / total * 100).round()}%'
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Semantics(
        label: 'Share of your investments: $label',
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                for (var i = 0; i < kinds.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: (worth[kinds[i]]! / total * 1000)
                        .round()
                        .clamp(1, 1000),
                    child: ColoredBox(
                        color: ink.withValues(alpha: shades[kinds[i]] ?? 1)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final InvestmentType type;
  final List<Investment> items;
  final double total;
  final double share;
  final double shade;
  final bool showKey;
  final String symbol;
  final DateTime now;

  const _Group({
    required this.type,
    required this.items,
    required this.total,
    required this.share,
    required this.shade,
    required this.showKey,
    required this.symbol,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                if (showKey) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color:
                          AppUi.textPrimary(context).withValues(alpha: shade),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    type.label,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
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
                        height: 1, indent: 72, color: AppUi.border(context)),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            if (item.type == InvestmentType.stock)
              CompanyLogo(path: item.logoPath, ticker: title, size: 44)
            else
              IconTile(
                  icon: item.type.icon, color: AppUi.textSecondary(context)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AppUi.textPrimary(context))),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppUi.textSecondary(context))),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AnimatedMoney(
                  value: item.valueAt(now),
                  symbol: symbol,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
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
                    fontWeight: FontWeight.w500,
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
