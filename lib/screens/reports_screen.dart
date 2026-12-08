import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/budget_model.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/budget_provider.dart';
import '../providers/category_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/insights_service.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';
import 'budget_category_detail_screen.dart';
import 'budget_setup_screen.dart';
import 'month_comparison_screen.dart';

/// The Insights tab: where the money went, as a statement would tell it.
/// Every figure says what it is compared with.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;

  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget tab(String label) => Tab(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, softWrap: false),
          ),
        );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Insights',
                  style: GoogleFonts.inter(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 40,
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                indicator: BoxDecoration(
                  color: AppUi.textPrimary(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: Theme.of(context).scaffoldBackgroundColor,
                unselectedLabelColor: AppUi.textSecondary(context),
                dividerColor: Colors.transparent,
                splashBorderRadius: BorderRadius.circular(20),
                labelPadding: const EdgeInsets.symmetric(horizontal: 16),
                labelStyle: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w600),
                unselectedLabelStyle: GoogleFonts.inter(
                    fontSize: 14, fontWeight: FontWeight.w500),
                tabs: [
                  tab('Overview'),
                  tab('Categories'),
                  tab('Daily'),
                  tab('Budget'),
                  tab('Tips'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  const _OverviewTab(),
                  const _CategoriesTab(),
                  const _DailyTab(),
                  _BudgetTab(onOpenTips: () => _tabController.animateTo(4)),
                  const _TipsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared look ─────────────────────────────────────────────────────────────

/// Figures line up like a statement column.
TextStyle _figure(
  BuildContext context,
  double size, {
  FontWeight weight = FontWeight.w600,
  Color? color,
}) =>
    GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppUi.textPrimary(context),
      fontFeatures: const [FontFeature.tabularFigures()],
    );

TextStyle _secondary(BuildContext context, [double size = 14]) =>
    GoogleFonts.inter(fontSize: size, color: AppUi.textSecondary(context));

/// Income green dark enough to read as text on a light card (4.5:1).
Color _incomeText(BuildContext context) =>
    AppUi.isDark(context) ? AppColors.income : const Color(0xFF00775F);

String _money(double v, String symbol) =>
    CurrencyFormatter.format(v, symbol: symbol);

/// "12K", "1.2M" for chart axes.
String _compact(double v) {
  final a = v.abs();
  if (a >= 1000000) {
    final m = a / 1000000;
    return '${m >= 10 ? m.round() : m.toStringAsFixed(1)}M';
  }
  if (a >= 1000) {
    final k = a / 1000;
    return '${k >= 10 ? k.round() : k.toStringAsFixed(1)}K';
  }
  return a.round().toString();
}

/// A round number at or above [v], for the top of a chart.
double _niceCeil(double v) {
  if (v <= 0) return 1;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final step in [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (step * mag >= v) return step * mag;
  }
  return 10 * mag;
}

/// "Rs. 2,100 less than November", "Same as yesterday".
String _versus(double now, double before, String symbol, String than) {
  if (before == 0 && now == 0) return 'Nothing in $than either';
  if (before == 0) return 'Nothing in $than';
  final d = now - before;
  if (d.abs() < 1) return 'Same as $than';
  return '${_money(d.abs(), symbol)} ${d > 0 ? 'more' : 'less'} than $than';
}

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const _Card({required this.child, this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: AppUi.cardDecoration(context),
        child: child,
      );
}

class _CardTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _CardTitle(this.title, {this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppUi.textPrimary(context),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: _secondary(context)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String text;
  const _EmptyLine(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text, style: _secondary(context, 15)),
      );
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 100),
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
              child: Icon(icon, size: 32, color: AppUi.textSecondary(context)),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: _secondary(context, 15).copyWith(height: 1.4),
            ),
            if (action != null) ...[
              const SizedBox(height: 24),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

({IconData icon, Color color}) _categoryLook(
    BuildContext context, String name, CategoryType type) {
  final c = context.read<CategoryProvider>().findByName(name, type);
  return (
    icon: c?.icon ?? Icons.more_horiz_rounded,
    color: c?.color ?? AppColors.catOther,
  );
}

// ─── Periods ─────────────────────────────────────────────────────────────────

enum _Range { day, month, year, custom }

enum _Unit { hour, day, week, month }

class _Period {
  final _Range range;
  final DateTime start;
  final DateTime end;
  final DateTime prevStart;
  final DateTime prevEnd;

  /// When the period is still running, the previous one is only counted up
  /// to the same point, so "so far" is compared fairly.
  final DateTime prevCut;
  final bool running;
  final String title;

  /// "November", "this point in November", "yesterday".
  final String than;
  final String prevName;

  const _Period({
    required this.range,
    required this.start,
    required this.end,
    required this.prevStart,
    required this.prevEnd,
    required this.prevCut,
    required this.running,
    required this.title,
    required this.than,
    required this.prevName,
  });

  factory _Period.of(_Range range, DateTimeRange? custom) {
    final now = DateTime.now();
    late DateTime s, e, ps, pe;
    late String title, prevName;
    switch (range) {
      case _Range.day:
        s = DateTime(now.year, now.month, now.day);
        e = DateTime(now.year, now.month, now.day + 1);
        ps = DateTime(now.year, now.month, now.day - 1);
        pe = s;
        title = 'Today, ${DateFormat('d MMMM').format(now)}';
        prevName = 'yesterday';
      case _Range.month:
        s = DateTime(now.year, now.month);
        e = DateTime(now.year, now.month + 1);
        ps = DateTime(now.year, now.month - 1);
        pe = s;
        title = DateFormat('MMMM yyyy').format(now);
        prevName = DateFormat('MMMM').format(ps);
      case _Range.year:
        s = DateTime(now.year);
        e = DateTime(now.year + 1);
        ps = DateTime(now.year - 1);
        pe = s;
        title = '${now.year}';
        prevName = '${now.year - 1}';
      case _Range.custom:
        final r = custom ??
            DateTimeRange(
                start: DateTime(now.year, now.month), end: DateTime.now());
        s = DateTime(r.start.year, r.start.month, r.start.day);
        e = DateTime(r.end.year, r.end.month, r.end.day + 1);
        final days = e.difference(s).inDays;
        ps = DateTime(s.year, s.month, s.day - days);
        pe = s;
        final sameYear = s.year == r.end.year;
        title = '${DateFormat(sameYear ? 'd MMM' : 'd MMM yyyy').format(s)} – '
            '${DateFormat('d MMM yyyy').format(r.end)}';
        prevName = days == 1 ? 'the day before' : 'the $days days before';
    }
    final running = !now.isBefore(s) && now.isBefore(e);
    var cut = running ? ps.add(now.difference(s)) : pe;
    if (cut.isAfter(pe)) cut = pe;
    final than = !running || range == _Range.custom
        ? prevName
        : range == _Range.day
            ? 'this time yesterday'
            : 'this point in $prevName';
    return _Period(
      range: range,
      start: s,
      end: e,
      prevStart: ps,
      prevEnd: pe,
      prevCut: cut,
      running: running,
      title: title,
      than: than,
      prevName: prevName,
    );
  }

  int get days => end.difference(start).inDays;

  /// Step for the main running-total chart.
  _Unit get fineUnit => switch (range) {
        _Range.day => _Unit.hour,
        _Range.year => _Unit.month,
        _ => days > 120 ? _Unit.week : _Unit.day,
      };

  /// Step for the smaller money in / out chart; null hides it.
  _Unit? get coarseUnit => switch (range) {
        _Range.day => null,
        _Range.month => _Unit.week,
        _Range.year => _Unit.month,
        _ => days <= 14
            ? _Unit.day
            : days <= 182
                ? _Unit.week
                : _Unit.month,
      };
}

/// Bucket starts from [start] up to [end], plus [end] itself.
List<DateTime> _edges(DateTime start, DateTime end, _Unit unit) {
  final out = <DateTime>[];
  for (var i = 0; i < 1000; i++) {
    final d = switch (unit) {
      _Unit.hour => DateTime(start.year, start.month, start.day, i),
      _Unit.day => DateTime(start.year, start.month, start.day + i),
      _Unit.week => DateTime(start.year, start.month, start.day + 7 * i),
      _Unit.month => DateTime(start.year, start.month + i, start.day),
    };
    if (!d.isBefore(end)) break;
    out.add(d);
  }
  out.add(end);
  return out;
}

/// Sums [amount] of [txs] into the buckets between consecutive [edges].
List<double> _bucket(List<TransactionModel> txs, List<DateTime> edges) {
  final sums = List<double>.filled(math.max(edges.length - 1, 0), 0);
  for (final t in txs) {
    for (var i = 0; i < sums.length; i++) {
      if (!t.date.isBefore(edges[i]) && t.date.isBefore(edges[i + 1])) {
        sums[i] += t.amount;
        break;
      }
    }
  }
  return sums;
}

List<TransactionModel> _within(
        List<TransactionModel> txs, DateTime from, DateTime to) =>
    txs.where((t) => !t.date.isBefore(from) && t.date.isBefore(to)).toList();

double _sum(Iterable<TransactionModel> txs) =>
    txs.fold(0.0, (s, t) => s + t.amount);

// ─── Overview ────────────────────────────────────────────────────────────────

class _OverviewTab extends StatefulWidget {
  const _OverviewTab();

  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  _Range _range = _Range.month;
  DateTimeRange? _custom;

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _custom ??
          DateTimeRange(start: DateTime(now.year, now.month), end: now),
    );
    if (picked != null && mounted) {
      setState(() {
        _custom = picked;
        _range = _Range.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = context.watch<TransactionProvider>().spendingTransactions;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final walletProvider = context.watch<WalletProvider>();
    final wallets = walletProvider.wallets;
    context.watch<CategoryProvider>();

    final p = _Period.of(_range, _custom);
    final txs = _within(all, p.start, p.end);
    final prevAll = _within(all, p.prevStart, p.prevEnd);
    final prevSoFar = _within(all, p.prevStart, p.prevCut);

    final spent = _sum(txs.where((t) => t.isExpense));
    final income = _sum(txs.where((t) => t.isIncome));
    final prevSpent = _sum(prevSoFar.where((t) => t.isExpense));
    final prevIncome = _sum(prevSoFar.where((t) => t.isIncome));

    List<_ShareItem> byCategory(TransactionType type) {
      final totals = <String, double>{};
      for (final t in txs.where((t) => t.type == type)) {
        totals[t.category] = (totals[t.category] ?? 0) + t.amount;
      }
      final cType = type == TransactionType.expense
          ? CategoryType.expense
          : CategoryType.income;
      final items = totals.entries.map((e) {
        final look = _categoryLook(context, e.key, cType);
        return _ShareItem(
            name: e.key, value: e.value, icon: look.icon, color: look.color);
      }).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return items;
    }

    final accounts = wallets
        .map((w) => _ShareItem(
              name: w.name,
              value: math.max(w.balance, 0),
              shown: w.balance,
              icon: w.icon,
              color: w.color,
            ))
        .toList()
      ..sort((a, b) => b.shown.compareTo(a.shown));
    // The same total the Accounts screen shows.
    final accountsTotal = walletProvider.totalBalance;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        FormSegmented<_Range>(
          options: const [
            (_Range.day, 'Day'),
            (_Range.month, 'Month'),
            (_Range.year, 'Year'),
            (_Range.custom, 'Custom'),
          ],
          selected: _range,
          onChanged: (r) {
            if (r == _Range.custom) {
              _pickCustom();
            } else {
              setState(() => _range = r);
            }
          },
        ),
        const SizedBox(height: 20),
        _PeriodHeading(
          title: p.title,
          onChange: _range == _Range.custom ? _pickCustom : null,
          onCompare: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const MonthComparisonScreen()),
          ),
        ),
        const SizedBox(height: 12),
        _TotalsCard(
          spent: spent,
          income: income,
          prevSpent: prevSpent,
          prevIncome: prevIncome,
          than: p.than,
          symbol: symbol,
        ),
        const SizedBox(height: 16),
        _RunningTotalCard(
          period: p,
          spending: txs.where((t) => t.isExpense).toList(),
          prevSpending: prevAll.where((t) => t.isExpense).toList(),
          symbol: symbol,
        ),
        if (p.coarseUnit != null) ...[
          const SizedBox(height: 16),
          _InOutCard(period: p, txs: txs, symbol: symbol),
        ],
        const SizedBox(height: 16),
        _ShareCard(
          title: 'Where it went',
          subtitle: spent > 0 ? '${_money(spent, symbol)} spent' : null,
          items: byCategory(TransactionType.expense),
          emptyText: 'No spending in this period',
          symbol: symbol,
        ),
        const SizedBox(height: 16),
        _ShareCard(
          title: 'Where it came from',
          subtitle: income > 0 ? '${_money(income, symbol)} received' : null,
          items: byCategory(TransactionType.income),
          emptyText: 'No income in this period',
          symbol: symbol,
        ),
        const SizedBox(height: 16),
        _ShareCard(
          title: 'By account',
          subtitle: wallets.isEmpty
              ? null
              : '${_money(accountsTotal, symbol)} in total',
          items: accounts,
          emptyText: 'No accounts yet',
          symbol: symbol,
          showPercent: false,
        ),
      ],
    );
  }
}

class _PeriodHeading extends StatelessWidget {
  final String title;
  final VoidCallback? onChange;
  final VoidCallback onCompare;
  const _PeriodHeading({
    required this.title,
    required this.onChange,
    required this.onCompare,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: AppUi.textPrimary(context),
      ),
    );
    return Row(
      children: [
        const SizedBox(width: 4),
        Expanded(
          child: onChange == null
              ? text
              : InkWell(
                  onTap: onChange,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Flexible(child: text),
                        const SizedBox(width: 4),
                        Icon(Icons.expand_more_rounded,
                            size: 20, color: AppUi.textSecondary(context)),
                      ],
                    ),
                  ),
                ),
        ),
        TextButton(
          onPressed: onCompare,
          style: TextButton.styleFrom(
            foregroundColor: AppUi.textSecondary(context),
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Compare months',
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w500)),
              const Icon(Icons.chevron_right_rounded, size: 18),
            ],
          ),
        ),
      ],
    );
  }
}

class _TotalsCard extends StatelessWidget {
  final double spent;
  final double income;
  final double prevSpent;
  final double prevIncome;
  final String than;
  final String symbol;

  const _TotalsCard({
    required this.spent,
    required this.income,
    required this.prevSpent,
    required this.prevIncome,
    required this.than,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final net = income - spent;
    final prevNet = prevIncome - prevSpent;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Spent', style: _secondary(context)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_money(spent, symbol), style: _figure(context, 32)),
          ),
          const SizedBox(height: 4),
          Text(_versus(spent, prevSpent, symbol, than),
              style: _secondary(context)),
          const SizedBox(height: 20),
          Divider(height: 1, thickness: 1, color: AppUi.border(context)),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniFigure(
                  label: 'Income',
                  value: _money(income, symbol),
                  note: _versus(income, prevIncome, symbol, than),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _MiniFigure(
                  label: net >= 0 ? 'Left over' : 'Overspent',
                  value: _money(net.abs(), symbol),
                  valueColor: net < 0 ? AppUi.errorText(context) : null,
                  note: prevNet == 0
                      ? null
                      : '${CurrencyFormatter.formatWithSign(prevNet, symbol: symbol)} in $than',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniFigure extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final Color? valueColor;
  const _MiniFigure({
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _secondary(context)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: _figure(context, 20, color: valueColor)),
        ),
        if (note != null) ...[
          const SizedBox(height: 4),
          Text(note!, style: _secondary(context, 13).copyWith(height: 1.35)),
        ],
      ],
    );
  }
}

// ── The main chart: spending building up, over the previous period ──────────

class _RunningTotalCard extends StatelessWidget {
  final _Period period;
  final List<TransactionModel> spending;
  final List<TransactionModel> prevSpending;
  final String symbol;

  const _RunningTotalCard({
    required this.period,
    required this.spending,
    required this.prevSpending,
    required this.symbol,
  });

  List<double> _running(List<double> v) {
    var s = 0.0;
    return [for (final x in v) s += x];
  }

  @override
  Widget build(BuildContext context) {
    final unit = period.fineUnit;
    final edges = _edges(period.start, period.end, unit);
    final prevEdges = _edges(period.prevStart, period.prevEnd, unit);
    final cur = _running(_bucket(spending, edges));
    final prev = _running(_bucket(prevSpending, prevEdges));

    // A running period stops at the current bucket.
    var last = cur.length - 1;
    if (period.running) {
      final now = DateTime.now();
      for (var i = 0; i < edges.length - 1; i++) {
        if (!now.isBefore(edges[i]) && now.isBefore(edges[i + 1])) last = i;
      }
    }
    final shown = cur.take(last + 1).toList();
    final n = math.max(cur.length, prev.length);
    final top =
        _niceCeil([...shown, ...prev, 1.0].reduce((a, b) => math.max(a, b)));

    final accent = AppColors.primary;
    final quiet = AppUi.textHint(context);
    final labelStep = switch (unit) {
      _Unit.hour => 6,
      _Unit.day =>
        period.range == _Range.month ? 7 : math.max(1, (n / 4).ceil()),
      _Unit.week => math.max(1, (n / 4).ceil()),
      _Unit.month => 3,
    };

    String xLabel(int i) {
      if (i < 0 || i >= edges.length - 1) return '';
      final d = edges[i];
      return switch (unit) {
        _Unit.hour => DateFormat('h a').format(d),
        _Unit.month => DateFormat('MMM').format(d),
        _ => period.range == _Range.month
            ? '${d.day}'
            : DateFormat('d MMM').format(d),
      };
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardTitle('Spending so far'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _LegendKey(color: accent, label: _thisLabel(period)),
              _LegendKey(
                  color: quiet,
                  label: _capitalise(period.prevName),
                  dashed: true),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: math.max(n - 1, 1).toDouble(),
                minY: 0,
                maxY: top,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: top / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: AppUi.border(context),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: top / 2,
                      getTitlesWidget: (v, meta) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          _compact(v),
                          textAlign: TextAlign.right,
                          style: _figure(context, 13,
                              weight: FontWeight.w400,
                              color: AppUi.textSecondary(context)),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: labelStep.toDouble(),
                      getTitlesWidget: (v, meta) => Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          xLabel(v.round()),
                          style: _secondary(context, 13),
                        ),
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBgColor: AppUi.raised(context),
                    tooltipRoundedRadius: 8,
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItems: (spots) => spots
                        .map((s) => LineTooltipItem(
                              _money(s.y, symbol),
                              _figure(context, 13,
                                  color: s.barIndex == 1
                                      ? AppUi.textSecondary(context)
                                      : AppUi.textPrimary(context)),
                            ))
                        .toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < shown.length; i++)
                        FlSpot(i.toDouble(), shown[i]),
                    ],
                    isCurved: true,
                    curveSmoothness: 0.2,
                    preventCurveOverShooting: true,
                    color: accent,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: accent.withValues(alpha: 0.08),
                    ),
                  ),
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < prev.length; i++)
                        FlSpot(i.toDouble(), prev[i]),
                    ],
                    isCurved: true,
                    curveSmoothness: 0.2,
                    preventCurveOverShooting: true,
                    color: quiet,
                    barWidth: 2,
                    dashArray: const [4, 4],
                    dotData: const FlDotData(show: false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _thisLabel(_Period p) => switch (p.range) {
        _Range.day => 'Today',
        _Range.month => DateFormat('MMMM').format(p.start),
        _Range.year => '${p.start.year}',
        _Range.custom => 'This period',
      };
}

String _capitalise(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _LegendKey extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;
  const _LegendKey(
      {required this.color, required this.label, this.dashed = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 16,
          height: 3,
          child: dashed
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(width: 6, color: color),
                    Container(width: 6, color: color),
                  ],
                )
              : DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Text(label, style: _secondary(context, 13)),
      ],
    );
  }
}

// ── Money in and out, a smaller chart of a different kind ───────────────────

class _InOutCard extends StatelessWidget {
  final _Period period;
  final List<TransactionModel> txs;
  final String symbol;

  const _InOutCard({
    required this.period,
    required this.txs,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final unit = period.coarseUnit!;
    final edges = _edges(period.start, period.end, unit);
    final ins = _bucket(txs.where((t) => t.isIncome).toList(), edges);
    final outs = _bucket(txs.where((t) => t.isExpense).toList(), edges);
    final top =
        _niceCeil([...ins, ...outs, 1.0].reduce((a, b) => math.max(a, b)));
    const inColor = AppColors.income;
    final outColor = AppUi.textHint(context);
    final n = edges.length - 1;
    final barW = n > 8 ? 6.0 : 10.0;

    String label(int i) {
      if (i < 0 || i >= n) return '';
      final d = edges[i];
      return switch (unit) {
        _Unit.month => DateFormat('MMM').format(d).substring(0, 1),
        _Unit.week => period.range == _Range.month
            ? 'Wk ${i + 1}'
            : DateFormat('d/M').format(d),
        _ => DateFormat('d').format(d),
      };
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(
            'Money in and out',
            subtitle: switch (unit) {
              _Unit.week => 'Week by week',
              _Unit.month => 'Month by month',
              _ => 'Day by day',
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              const _LegendKey(color: inColor, label: 'In'),
              _LegendKey(color: outColor, label: 'Out'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 140,
            child: BarChart(
              BarChartData(
                maxY: top,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    tooltipBgColor: AppUi.raised(context),
                    tooltipRoundedRadius: 8,
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                      '${ri == 0 ? 'In' : 'Out'} ${_money(rod.toY, symbol)}',
                      _figure(context, 13),
                    ),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: top / 2,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: AppUi.border(context), strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: top / 2,
                      getTitlesWidget: (v, meta) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          _compact(v),
                          textAlign: TextAlign.right,
                          style: _figure(context, 13,
                              weight: FontWeight.w400,
                              color: AppUi.textSecondary(context)),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        // Thin out labels when there are many bars.
                        if (n > 8 && i % ((n / 6).ceil()) != 0) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(label(i), style: _secondary(context, 13)),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < n; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 2,
                      barRods: [
                        BarChartRodData(
                          toY: ins[i],
                          color: inColor,
                          width: barW,
                          borderRadius: BorderRadius.circular(2),
                        ),
                        BarChartRodData(
                          toY: outs[i],
                          color: outColor,
                          width: barW,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Shares: one stacked bar and a ranked list ───────────────────────────────

class _ShareItem {
  final String name;

  /// Used for the bar; never negative.
  final double value;

  /// The figure shown; may be negative (an overdrawn account).
  final double shown;
  final IconData icon;
  final Color color;

  _ShareItem({
    required this.name,
    required this.value,
    double? shown,
    required this.icon,
    required this.color,
  }) : shown = shown ?? value;
}

class _ShareCard extends StatefulWidget {
  final String title;
  final String? subtitle;
  final List<_ShareItem> items;
  final String emptyText;
  final String symbol;
  final bool showPercent;

  const _ShareCard({
    required this.title,
    required this.subtitle,
    required this.items,
    required this.emptyText,
    required this.symbol,
    this.showPercent = true,
  });

  @override
  State<_ShareCard> createState() => _ShareCardState();
}

class _ShareCardState extends State<_ShareCard> {
  static const _firstFew = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final total = items.fold(0.0, (s, i) => s + i.value);
    final visible = _all ? items : items.take(_firstFew).toList();

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(widget.title, subtitle: widget.subtitle),
          const SizedBox(height: 16),
          if (items.isEmpty)
            _EmptyLine(widget.emptyText)
          else ...[
            if (total > 0) ...[
              _StackedBar(items: items, total: total),
              const SizedBox(height: 8),
            ],
            for (final item in visible)
              _ShareRow(
                item: item,
                total: total,
                symbol: widget.symbol,
                showPercent: widget.showPercent,
              ),
            if (items.length > _firstFew)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  style: TextButton.styleFrom(
                    foregroundColor: AppUi.textPrimary(context),
                    minimumSize: const Size(44, 44),
                    padding: EdgeInsets.zero,
                  ),
                  child: Text(
                    _all ? 'Show fewer' : 'Show all ${items.length}',
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StackedBar extends StatelessWidget {
  final List<_ShareItem> items;
  final double total;
  const _StackedBar({required this.items, required this.total});

  @override
  Widget build(BuildContext context) {
    final parts = items.where((i) => i.value > 0).toList();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 12,
          child: Row(
            // Childless boxes take their height from a tight constraint.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < parts.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: math.max(1, (parts[i].value / total * 1000).round()),
                  child: ColoredBox(color: parts[i].color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareRow extends StatelessWidget {
  final _ShareItem item;
  final double total;
  final String symbol;
  final bool showPercent;

  const _ShareRow({
    required this.item,
    required this.total,
    required this.symbol,
    required this.showPercent,
  });

  @override
  Widget build(BuildContext context) {
    final share = total > 0 ? item.value / total : 0.0;
    final pct = '${(share * 100).round()}%';
    final amount = _money(item.shown, symbol);
    return Semantics(
      label: '${item.name}, $amount${showPercent ? ', $pct' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            CategoryBadge(icon: item.icon, color: item.color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AppUi.textPrimary(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        amount,
                        style: _figure(context, 15,
                            color: item.shown < 0
                                ? AppUi.errorText(context)
                                : null),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _ThinBar(value: share, color: item.color),
                      ),
                      if (showPercent) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 40,
                          child: Text(
                            pct,
                            textAlign: TextAlign.right,
                            style: _figure(context, 13,
                                weight: FontWeight.w400,
                                color: AppUi.textSecondary(context)),
                          ),
                        ),
                      ],
                    ],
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

class _ThinBar extends StatelessWidget {
  final double value;
  final Color color;
  const _ThinBar({required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 4,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: AppUi.raised(context))),
            FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              heightFactor: 1,
              child: ColoredBox(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Categories: this month, each against last month ────────────────────────

class _CategoriesTab extends StatelessWidget {
  const _CategoriesTab();

  @override
  Widget build(BuildContext context) {
    final all = context.watch<TransactionProvider>().spendingTransactions;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    context.watch<CategoryProvider>();

    final p = _Period.of(_Range.month, null);
    final now = _within(all, p.start, p.end).where((t) => t.isExpense);
    final before =
        _within(all, p.prevStart, p.prevCut).where((t) => t.isExpense);

    final totals = <String, double>{};
    for (final t in now) {
      totals[t.category] = (totals[t.category] ?? 0) + t.amount;
    }
    final prevTotals = <String, double>{};
    for (final t in before) {
      prevTotals[t.category] = (prevTotals[t.category] ?? 0) + t.amount;
    }
    final spent = totals.values.fold(0.0, (s, v) => s + v);
    final prevSpent = prevTotals.values.fold(0.0, (s, v) => s + v);
    final rows = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (rows.isEmpty) {
      return _EmptyState(
        icon: Icons.donut_large_rounded,
        title: 'No spending in ${p.title} yet',
        body: 'Once you spend this month, each category shows here '
            'next to what it was in ${p.prevName}.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Spent in ${p.title}', style: _secondary(context)),
              const SizedBox(height: 4),
              Text(_money(spent, symbol), style: _figure(context, 28)),
              const SizedBox(height: 4),
              Text(_versus(spent, prevSpent, symbol, p.than),
                  style: _secondary(context)),
              const SizedBox(height: 16),
              _StackedBar(
                items: [
                  for (final r in rows)
                    _ShareItem(
                      name: r.key,
                      value: r.value,
                      icon: Icons.circle,
                      color: _categoryLook(context, r.key, CategoryType.expense)
                          .color,
                    ),
                ],
                total: spent,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                      height: 1,
                      thickness: 1,
                      indent: 52,
                      color: AppUi.border(context)),
                _CategoryMonthRow(
                  name: rows[i].key,
                  amount: rows[i].value,
                  before: prevTotals[rows[i].key] ?? 0,
                  share: spent > 0 ? rows[i].value / spent : 0,
                  than: p.than,
                  symbol: symbol,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryMonthRow extends StatelessWidget {
  final String name;
  final double amount;
  final double before;
  final double share;
  final String than;
  final String symbol;

  const _CategoryMonthRow({
    required this.name,
    required this.amount,
    required this.before,
    required this.share,
    required this.than,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final look = _categoryLook(context, name, CategoryType.expense);
    final change = _versus(amount, before, symbol, than);
    final pct = '${(share * 100).round()}%';
    return Semantics(
      label: '$name, ${_money(amount, symbol)}, $pct of spending. $change',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CategoryBadge(icon: look.icon, color: look.color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AppUi.textPrimary(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(_money(amount, symbol), style: _figure(context, 15)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(change,
                            maxLines: 2, style: _secondary(context, 13)),
                      ),
                      const SizedBox(width: 8),
                      Text(pct,
                          style: _figure(context, 13,
                              weight: FontWeight.w400,
                              color: AppUi.textSecondary(context))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _ThinBar(value: share, color: look.color),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Daily: a ledger, one line per day ───────────────────────────────────────

class _DayTotals {
  double spent = 0;
  double earned = 0;
  int count = 0;
}

class _DailyTab extends StatelessWidget {
  const _DailyTab();

  @override
  Widget build(BuildContext context) {
    final txs = context.watch<TransactionProvider>().allTransactions;
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final byDay = <DateTime, _DayTotals>{today: _DayTotals()};
    for (final t in txs) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      final day = byDay.putIfAbsent(d, _DayTotals.new);
      day.count++;
      if (t.isLoan) continue; // listed, but not spent or earned
      if (t.isExpense) day.spent += t.amount;
      if (t.isIncome) day.earned += t.amount;
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

    final months = <DateTime, List<DateTime>>{};
    for (final d in days) {
      months.putIfAbsent(DateTime(d.year, d.month), () => []).add(d);
    }
    final monthKeys = months.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      itemCount: monthKeys.length,
      itemBuilder: (context, mi) {
        final month = monthKeys[mi];
        final monthDays = months[month]!;
        final monthSpent = monthDays.fold(0.0, (s, d) => s + byDay[d]!.spent);
        return Padding(
          padding: EdgeInsets.only(top: mi == 0 ? 0 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        DateFormat('MMMM yyyy').format(month),
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppUi.textPrimary(context),
                        ),
                      ),
                    ),
                    Text('${_money(monthSpent, symbol)} spent',
                        style: _figure(context, 14,
                            weight: FontWeight.w400,
                            color: AppUi.textSecondary(context))),
                  ],
                ),
              ),
              _Card(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < monthDays.length; i++) ...[
                      if (i > 0)
                        Divider(
                            height: 1,
                            thickness: 1,
                            indent: 76,
                            color: AppUi.border(context)),
                      _DayRow(
                        day: monthDays[i],
                        totals: byDay[monthDays[i]]!,
                        isToday: monthDays[i] == today,
                        symbol: symbol,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DayRow extends StatelessWidget {
  final DateTime day;
  final _DayTotals totals;
  final bool isToday;
  final String symbol;

  const _DayRow({
    required this.day,
    required this.totals,
    required this.isToday,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final isYesterday = day.year == yesterday.year &&
        day.month == yesterday.month &&
        day.day == yesterday.day;
    final note = totals.count == 0
        ? 'Nothing yet'
        : '${totals.count} ${totals.count == 1 ? 'transaction' : 'transactions'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Text('${day.day}', style: _figure(context, 17)),
                Text(DateFormat('EEE').format(day),
                    style: _secondary(context, 13)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isToday || isYesterday)
                  Text(
                    isToday ? 'Today' : 'Yesterday',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                Text(note, style: _secondary(context)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (totals.spent > 0)
                Text(_money(totals.spent, symbol), style: _figure(context, 15)),
              if (totals.earned > 0)
                Text(
                  '+${_money(totals.earned, symbol)}',
                  style: _figure(context, 14,
                      weight: FontWeight.w500, color: _incomeText(context)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Budget ──────────────────────────────────────────────────────────────────

class _BudgetTab extends StatefulWidget {
  final VoidCallback onOpenTips;
  const _BudgetTab({required this.onOpenTips});

  @override
  State<_BudgetTab> createState() => _BudgetTabState();
}

class _BudgetTabState extends State<_BudgetTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BudgetProvider>().loadBudgets();
    });
  }

  Future<void> _createBudget() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const BudgetSetupScreen()),
    );
    if (result == true && mounted) {
      context.read<BudgetProvider>().loadBudgets();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BudgetProvider>();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    context.watch<CategoryProvider>();
    final budget = provider.currentBudget;

    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (budget == null) {
      return _EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: 'No budget yet',
        body: 'Set a limit for the month and see how much is left '
            'every time you spend.',
        action: FilledButton(
          onPressed: _createBudget,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(200, 52),
            shape: const StadiumBorder(),
          ),
          child: Text('Create Budget',
              style:
                  GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
      );
    }

    return _BudgetView(
      budget: budget,
      spent: provider.spentAmount,
      categorySpending: provider.categorySpending,
      symbol: symbol,
      onOpenTips: widget.onOpenTips,
    );
  }
}

class _BudgetView extends StatelessWidget {
  final BudgetModel budget;
  final double spent;
  final Map<String, double> categorySpending;
  final String symbol;
  final VoidCallback onOpenTips;

  const _BudgetView({
    required this.budget,
    required this.spent,
    required this.categorySpending,
    required this.symbol,
    required this.onOpenTips,
  });

  @override
  Widget build(BuildContext context) {
    final total = budget.totalAmount;
    final used = total == 0 ? 0.0 : spent / total;
    final over = spent > total;
    final ringColor = over
        ? AppColors.expense
        : spent >= budget.alertAmount
            ? AppColors.spending
            : AppColors.primary;
    final cats = budget.categories.where((c) => c.allocatedAmount > 0).toList();
    final month = DateFormat('MMMM yyyy').format(budget.startDate);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardTitle('$month budget'),
              const SizedBox(height: 20),
              Row(
                children: [
                  Semantics(
                    label: '${(used * 100).round()} percent of budget used',
                    excludeSemantics: true,
                    child: SizedBox(
                      width: 128,
                      height: 128,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: used.clamp(0.0, 1.0),
                            strokeWidth: 10,
                            strokeCap: StrokeCap.round,
                            backgroundColor: AppUi.raised(context),
                            valueColor: AlwaysStoppedAnimation(ringColor),
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${(used * 100).round()}%',
                                    style: _figure(context, 28)),
                                Text('used', style: _secondary(context, 13)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _MiniFigure(
                            label: 'Budget', value: _money(total, symbol)),
                        const SizedBox(height: 12),
                        _MiniFigure(
                            label: 'Spent', value: _money(spent, symbol)),
                        const SizedBox(height: 12),
                        _MiniFigure(
                          label: over ? 'Over by' : 'Left',
                          value: _money((total - spent).abs(), symbol),
                          valueColor: over ? AppUi.errorText(context) : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (cats.isNotEmpty) ...[
          const SizedBox(height: 16),
          _Card(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CardTitle('By category'),
                const SizedBox(height: 8),
                for (final c in cats)
                  _BudgetCategoryRow(
                    budget: budget,
                    allocation: c,
                    spent: categorySpending[c.categoryName] ?? 0,
                    symbol: symbol,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onOpenTips,
            borderRadius: BorderRadius.circular(AppColors.cardRadius),
            child: _Card(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
              child: Row(
                children: [
                  IconTile(
                    icon: Icons.lightbulb_outline_rounded,
                    color: AppUi.textSecondary(context),
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'See Tips',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text('What stands out in your spending this month',
                            style: _secondary(context, 13)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: AppUi.textSecondary(context)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BudgetCategoryRow extends StatelessWidget {
  final BudgetModel budget;
  final BudgetCategoryAllocation allocation;
  final double spent;
  final String symbol;

  const _BudgetCategoryRow({
    required this.budget,
    required this.allocation,
    required this.spent,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final name = allocation.categoryName;
    final appCat =
        context.read<CategoryProvider>().findByName(name, CategoryType.expense);
    final meta = appCat != null
        ? BudgetCategoryMeta.fromAppCategory(appCat)
        : BudgetCategoryMeta.findByName(name);
    final icon = meta?.icon ?? Icons.more_horiz_rounded;
    final color = meta?.color ?? AppColors.catOther;
    final limit = allocation.allocatedAmount;
    final used = limit == 0 ? 0.0 : spent / limit;
    final over = spent > limit;
    final line = over
        ? 'Over by ${_money(spent - limit, symbol)}'
        : '${_money(spent, symbol)} of ${_money(limit, symbol)}';

    return Semantics(
      button: true,
      label: '$name, ${(used * 100).round()} percent used, $line',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BudgetCategoryDetailScreen(
              budget: budget,
              category: allocation,
              spentAmount: spent,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              CategoryBadge(icon: icon, color: color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppUi.textPrimary(context),
                            ),
                          ),
                        ),
                        Text('${(used * 100).round()}%',
                            style: _figure(context, 15)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: over
                          ? GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppUi.errorText(context))
                          : _secondary(context, 13),
                    ),
                    const SizedBox(height: 8),
                    _ThinBar(
                      value: used,
                      color: over ? AppColors.expense : color,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded,
                  size: 20, color: AppUi.textSecondary(context)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Tips ────────────────────────────────────────────────────────────────────

class _TipsTab extends StatelessWidget {
  const _TipsTab();

  @override
  Widget build(BuildContext context) {
    final txs = context.watch<TransactionProvider>().spendingTransactions;
    final budgets = context.watch<BudgetProvider>();
    final insights = InsightsService.generateInsights(
      txs,
      budgets.categorySpending,
      budgets.currentBudget?.totalAmount,
    );
    final month = DateFormat('MMMM yyyy').format(DateTime.now());

    if (insights.isEmpty) {
      return const _EmptyState(
        icon: Icons.lightbulb_outline_rounded,
        title: 'No tips yet',
        body: 'Add a few transactions this month and what stands out '
            'will show here.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child:
              Text('From your spending in $month', style: _secondary(context)),
        ),
        for (final insight in insights)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _TipCard(insight: insight),
          ),
      ],
    );
  }
}

class _TipCard extends StatelessWidget {
  final FinancialInsight insight;
  const _TipCard({required this.insight});

  static String _label(InsightSeverity s) => switch (s) {
        InsightSeverity.warning => 'Worth a look',
        InsightSeverity.good => 'Going well',
        InsightSeverity.bad => 'Needs attention',
        InsightSeverity.info => 'Good to know',
      };

  @override
  Widget build(BuildContext context) {
    final color = FinancialInsight.severityColors[insight.severity]!;
    return _Card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryBadge(icon: insight.icon, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration:
                          BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Text(_label(insight.severity),
                        style: _secondary(context, 13)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  insight.title,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  insight.description,
                  style: _secondary(context).copyWith(height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
