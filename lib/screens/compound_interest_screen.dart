import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/compound_interest.dart';
import '../core/utils/currency_formatter.dart';
import '../providers/settings_provider.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// See what savings could grow into. Everything is on one page and the result
/// updates as the numbers change, so nothing is saved and nothing has to be
/// submitted.
class CompoundInterestScreen extends StatefulWidget {
  const CompoundInterestScreen({super.key});

  @override
  State<CompoundInterestScreen> createState() => _CompoundInterestScreenState();
}

class _CompoundInterestScreenState extends State<CompoundInterestScreen> {
  static const int _maxYears = 60;
  static const double _maxRate = 100;

  final _start = TextEditingController(text: '100000');
  final _monthly = TextEditingController(text: '10000');
  final _rate = TextEditingController(text: '10');
  final _years = TextEditingController(text: '10');

  Compounding _compounding = Compounding.monthly;
  bool _showYears = false;

  @override
  void dispose() {
    _start.dispose();
    _monthly.dispose();
    _rate.dispose();
    _years.dispose();
    super.dispose();
  }

  double _number(TextEditingController c) => double.tryParse(c.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);

    final rawRate = _number(_rate);
    final rawYears = int.tryParse(_years.text) ?? 0;
    final rateBad = rawRate > _maxRate;
    final yearsBad = rawYears < 1 || rawYears > _maxYears;
    final years = rawYears.clamp(1, _maxYears);

    final result = computeCompound(
      principal: _number(_start),
      monthly: _number(_monthly),
      annualRatePercent: rawRate.clamp(0, _maxRate).toDouble(),
      years: years,
      compounding: _compounding,
    );

    final muted = AppUi.textSecondary(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Center(child: roundBackButton(context)),
        title: Text(
          'Compound Interest',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        centerTitle: true,
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _Hero(
              years: years,
              total: money(result.balance),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: _Figure(
                      label: 'You put in',
                      value: money(result.invested),
                      dot: _investedColor(context),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _Figure(
                      label: 'Interest earned',
                      value: money(result.interest),
                      dot: AppColors.income,
                      alignEnd: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Divider(height: 1, color: AppUi.border(context)),
            FormInputRow(
              icon: Icons.savings_outlined,
              label: 'Starting amount',
              controller: _start,
              prefix: symbol,
              maxLength: 10,
              onChanged: () => setState(() {}),
            ),
            Divider(height: 1, indent: 20, color: AppUi.border(context)),
            FormInputRow(
              icon: Icons.event_repeat_rounded,
              label: 'Added each month',
              controller: _monthly,
              prefix: symbol,
              maxLength: 10,
              onChanged: () => setState(() {}),
            ),
            Divider(height: 1, indent: 20, color: AppUi.border(context)),
            FormInputRow(
              icon: Icons.percent_rounded,
              label: 'Return per year',
              controller: _rate,
              suffix: '%',
              maxLength: 6,
              onChanged: () => setState(() {}),
            ),
            if (rateBad)
              FormErrorText('Enter a return between 0 and ${_maxRate.toInt()}%',
                  padding: const EdgeInsets.fromLTRB(92, 0, 20, 12)),
            Divider(height: 1, indent: 20, color: AppUi.border(context)),
            FormInputRow(
              icon: Icons.hourglass_bottom_rounded,
              label: 'Years',
              controller: _years,
              suffix: years == 1 ? 'year' : 'years',
              maxLength: 2,
              wholeNumber: true,
              onChanged: () => setState(() {}),
            ),
            if (yearsBad)
              const FormErrorText('Choose between 1 and $_maxYears years',
                  padding: EdgeInsets.fromLTRB(92, 0, 20, 12)),
            Divider(height: 1, color: AppUi.border(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Text('Interest is added',
                  style: GoogleFonts.inter(fontSize: 14, color: muted)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: FormSegmented<Compounding>(
                options: const [
                  (Compounding.monthly, 'Every month'),
                  (Compounding.yearly, 'Once a year'),
                ],
                selected: _compounding,
                onChanged: (v) => setState(() => _compounding = v),
              ),
            ),
            FormHintText(
              _compounding == Compounding.monthly
                  ? 'Each month earns a twelfth of the yearly return on the whole balance.'
                  : 'Interest builds up through the year and joins the balance at year end.',
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            ),
            const SectionHeader('Growth',
                padding: EdgeInsets.fromLTRB(24, 32, 24, 12)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _GrowthChart(result: result, money: money),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _YearTable(
                result: result,
                money: money,
                expanded: _showYears,
                onToggle: () => setState(() => _showYears = !_showYears),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Text(
                'An estimate only. Real returns vary from year to year and are not guaranteed. Tax and inflation are not included.',
                style: GoogleFonts.inter(
                    fontSize: 13, height: 1.4, color: AppUi.textHint(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _investedColor(BuildContext context) =>
    AppUi.isDark(context) ? const Color(0xFF8E8E93) : const Color(0xFF9A9AA0);

class _Hero extends StatelessWidget {
  final int years;
  final String total;
  const _Hero({required this.years, required this.total});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
      child: Column(
        children: [
          Text(
            'In $years ${years == 1 ? 'year' : 'years'} you could have',
            style: GoogleFonts.inter(
                fontSize: 15, color: AppUi.textSecondary(context)),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            label: 'You could have $total',
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  total,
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
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled amount with a colour dot that matches the chart.
class _Figure extends StatelessWidget {
  final String label;
  final String value;
  final Color dot;
  final bool alignEnd;
  const _Figure({
    required this.label,
    required this.value,
    required this.dot,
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
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 14, color: AppUi.textSecondary(context))),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AppUi.textPrimary(context),
              fontFeatures: const [ui.FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Two lines over time: what was put in, and what it is worth. Drag across it
/// to read any month.
class _GrowthChart extends StatefulWidget {
  final CompoundResult result;
  final String Function(double) money;
  const _GrowthChart({required this.result, required this.money});

  @override
  State<_GrowthChart> createState() => _GrowthChartState();
}

class _GrowthChartState extends State<_GrowthChart> {
  int? _scrub;

  void _setScrub(double dx, double width) {
    final points = widget.result.points;
    final i = ((dx / width) * (points.length - 1))
        .round()
        .clamp(0, points.length - 1);
    if (i != _scrub) setState(() => _scrub = i);
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.result.points;
    final shown = points[(_scrub ?? points.length - 1).clamp(0, points.length - 1)];
    final years = shown.month ~/ 12;
    final extra = shown.month % 12;
    final when = shown.month == 0
        ? 'Now'
        : [
            if (years > 0) '$years ${years == 1 ? 'year' : 'years'}',
            if (extra > 0) '$extra ${extra == 1 ? 'month' : 'months'}',
          ].join(' ');
    final muted = AppUi.textSecondary(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(when,
                    style: GoogleFonts.inter(fontSize: 14, color: muted)),
              ),
              Text(
                widget.money(shown.balance),
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppUi.textPrimary(context),
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            return Semantics(
              label:
                  'Chart of what you put in against what it is worth. Drag to read a month.',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (d) =>
                    _setScrub(d.localPosition.dx, c.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _setScrub(d.localPosition.dx, c.maxWidth),
                onHorizontalDragEnd: (_) => setState(() => _scrub = null),
                onTapDown: (d) => _setScrub(d.localPosition.dx, c.maxWidth),
                onTapUp: (_) => setState(() => _scrub = null),
                child: SizedBox(
                  height: 200,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _ChartPainter(
                      points: points,
                      scrub: _scrub,
                      investedColor: _investedColor(context),
                      interestColor: AppColors.income,
                      grid: AppUi.border(context),
                      surface: AppUi.card(context),
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Now',
                  style: GoogleFonts.inter(
                      fontSize: 13, color: AppUi.textHint(context))),
              Text(
                'Year ${widget.result.years}',
                style: GoogleFonts.inter(
                    fontSize: 13, color: AppUi.textHint(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<CompoundPoint> points;
  final int? scrub;
  final Color investedColor;
  final Color interestColor;
  final Color grid;
  final Color surface;

  _ChartPainter({
    required this.points,
    required this.scrub,
    required this.investedColor,
    required this.interestColor,
    required this.grid,
    required this.surface,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const top = 6.0;
    final h = size.height - top;
    final maxY = points.last.balance <= 0 ? 1.0 : points.last.balance;

    double x(int i) => size.width * i / (points.length - 1);
    double y(double v) => top + h - h * (v / maxY);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var k = 0; k <= 3; k++) {
      final gy = top + h * k / 3;
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
    }

    Path line(double Function(CompoundPoint) pick) {
      final p = Path()..moveTo(0, y(pick(points.first)));
      for (var i = 1; i < points.length; i++) {
        p.lineTo(x(i), y(pick(points[i])));
      }
      return p;
    }

    Path area(Path l) => Path.from(l)
      ..lineTo(size.width, top + h)
      ..lineTo(0, top + h)
      ..close();

    final balanceLine = line((p) => p.balance);
    final investedLine = line((p) => p.invested);

    // Interest fills between the two lines, what was put in fills below.
    canvas.drawPath(
      area(balanceLine),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, top),
          Offset(0, top + h),
          [
            interestColor.withValues(alpha: 0.30),
            interestColor.withValues(alpha: 0.04),
          ],
        ),
    );
    canvas.drawPath(
      area(investedLine),
      Paint()..color = investedColor.withValues(alpha: 0.22),
    );

    canvas.drawPath(
      investedLine,
      Paint()
        ..color = investedColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      balanceLine,
      Paint()
        ..color = interestColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    final s = scrub;
    if (s != null && s >= 0 && s < points.length) {
      final sx = x(s);
      canvas.drawLine(
        Offset(sx, top),
        Offset(sx, top + h),
        Paint()
          ..color = investedColor
          ..strokeWidth = 1,
      );
      for (final (v, c) in [
        (points[s].invested, investedColor),
        (points[s].balance, interestColor),
      ]) {
        canvas.drawCircle(Offset(sx, y(v)), 5.5, Paint()..color = surface);
        canvas.drawCircle(Offset(sx, y(v)), 4, Paint()..color = c);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points ||
      old.scrub != scrub ||
      old.investedColor != investedColor ||
      old.grid != grid ||
      old.surface != surface;
}

/// Collapsible list of where things stand at the end of each year.
class _YearTable extends StatelessWidget {
  final CompoundResult result;
  final String Function(double) money;
  final bool expanded;
  final VoidCallback onToggle;

  const _YearTable({
    required this.result,
    required this.money,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppUi.textPrimary(context);
    final muted = AppUi.textSecondary(context);
    return Container(
      decoration: AppUi.cardDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Year by year',
                          style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: primary)),
                    ),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (expanded)
            for (var y = 1; y <= result.years; y++)
              _YearRow(
                year: y,
                point: result.atYear(y),
                money: money,
              ),
        ],
      ),
    );
  }
}

class _YearRow extends StatelessWidget {
  final int year;
  final CompoundPoint point;
  final String Function(double) money;
  const _YearRow({
    required this.year,
    required this.point,
    required this.money,
  });

  @override
  Widget build(BuildContext context) {
    const tab = [ui.FontFeature.tabularFigures()];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppUi.border(context))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text('Year $year',
                style: GoogleFonts.inter(
                    fontSize: 14, color: AppUi.textSecondary(context))),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money(point.balance),
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                    fontFeatures: tab,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${money(point.invested)} in  ·  ${money(point.interest)} interest',
                  textAlign: TextAlign.end,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppUi.textHint(context),
                    fontFeatures: tab,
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
