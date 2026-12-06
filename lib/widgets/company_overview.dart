import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../providers/investment_provider.dart';
import '../providers/settings_provider.dart';
import '../services/cse_service.dart';
import 'company_logo.dart';
import 'gain_style.dart';
import 'ui_kit.dart';

/// What the exchange publishes about one company: who it is, what it does,
/// how its share is trading today and how it sits in its 12-month range.
/// Fetches on its own and keeps itself current through the provider.
class CompanyOverview extends StatefulWidget {
  final String symbol;

  /// Shown until the exchange answers.
  final String name;
  final String? logoPath;

  const CompanyOverview({
    super.key,
    required this.symbol,
    required this.name,
    this.logoPath,
  });

  @override
  State<CompanyOverview> createState() => _CompanyOverviewState();
}

class _CompanyOverviewState extends State<CompanyOverview> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CompanyOverview old) {
    super.didUpdateWidget(old);
    if (old.symbol != widget.symbol) {
      _expanded = false;
      _load();
    }
  }

  void _load({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context
          .read<InvestmentProvider>()
          .loadCompany(widget.symbol, force: force);
    });
  }

  static String _compact(double v) {
    if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(2)} bn';
    if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(2)} mn';
    return NumberFormat.decimalPattern('en_IN').format(v.round());
  }

  static String? _listedOn(String? raw) {
    if (raw == null) return null;
    try {
      return DateFormat('d MMM yyyy')
          .format(DateFormat('d/MMM/yyyy').parse(raw));
    } on FormatException {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InvestmentProvider>();
    final symbolText = context.watch<SettingsProvider>().currencySymbol;
    final c = provider.company(widget.symbol);
    final loading = provider.companyLoading(widget.symbol);
    final error = provider.companyError(widget.symbol);
    String money(double v) => CurrencyFormatter.format(v, symbol: symbolText);

    final name = c?.name ?? widget.name;
    final ticker = widget.symbol.split('.').first;
    final subtitle = [
      ticker,
      if (c?.sector != null) c!.sector!,
    ].join('  ·  ');

    final facts = <(String, String)>[
      if (c?.marketCap != null)
        ('Market value', '$symbolText ${_compact(c!.marketCap!)}'),
      if (c?.sharesIssued != null)
        ('Shares in issue', _compact(c!.sharesIssued!)),
      if (c?.sharesTradedToday != null && c!.sharesTradedToday! > 0)
        (
          'Traded today',
          '${NumberFormat.decimalPattern('en_IN').format(c.sharesTradedToday!.round())} shares'
        ),
      if (c?.allTimeHigh != null) ('Highest ever', money(c!.allTimeHigh!)),
      if (_listedOn(c?.listedOn) != null)
        ('Listed on the exchange', _listedOn(c?.listedOn)!),
      if (c?.established != null) ('Founded', c!.established!),
      if (c?.boardType != null) ('Board', c!.boardType!),
    ];

    final contact = <(String, String)>[
      if (c?.website != null) ('Website', c!.website!),
      if (c?.phone != null) ('Phone', c!.phone!),
      if (c?.email != null) ('Email', c!.email!),
      if (c?.address != null) ('Office', c!.address!),
    ];

    final summary = c?.summary;
    final long = summary != null && summary.length > 220;

    return Container(
      decoration: AppUi.cardDecoration(context),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CompanyLogo(
                  path: c?.logoPath ?? widget.logoPath,
                  ticker: ticker,
                  size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: AppUi.textPrimary(context))),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppUi.textSecondary(context))),
                  ],
                ),
              ),
            ],
          ),
          if (c == null && loading)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Row(
                children: [
                  const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Text('Getting company details',
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppUi.textSecondary(context))),
                ],
              ),
            ),
          if (c == null && !loading && error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text("Couldn't get company details. $error. ",
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppUi.textSecondary(context))),
                  InkWell(
                    onTap: () => _load(force: true),
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(minHeight: 44, minWidth: 44),
                      child: Center(
                        widthFactor: 1,
                        child: Text('Try again',
                            style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppUi.textPrimary(context))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (c != null) ...[
            if (c.price != null) ...[
              const SizedBox(height: 20),
              _PriceLine(company: c, symbol: symbolText),
            ],
            if (c.low12 != null && c.high12 != null && c.price != null) ...[
              const SizedBox(height: 16),
              _RangeBar(
                low: c.low12!,
                high: c.high12!,
                value: c.price!,
                format: money,
              ),
            ],
            if (summary != null) ...[
              const SizedBox(height: 24),
              const _Heading('About'),
              const SizedBox(height: 8),
              Text(
                summary,
                maxLines: _expanded || !long ? null : 4,
                overflow: TextOverflow.fade,
                style: GoogleFonts.inter(
                    fontSize: 15,
                    height: 1.45,
                    color: AppUi.textPrimary(context)),
              ),
              if (long)
                InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(_expanded ? 'Show less' : 'Show more',
                          style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppUi.textPrimary(context))),
                    ),
                  ),
                ),
            ],
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (var i = 0; i < facts.length; i++)
                _FactRow(
                    label: facts[i].$1, value: facts[i].$2, divider: i > 0),
            ],
            if (c.leaders.isNotEmpty) ...[
              const SizedBox(height: 24),
              const _Heading('Leadership'),
              const SizedBox(height: 4),
              for (var i = 0; i < c.leaders.length; i++)
                _FactRow(
                  label: c.leaders[i].role.isEmpty
                      ? 'Director'
                      : c.leaders[i].role,
                  value: c.leaders[i].name,
                  divider: i > 0,
                ),
              if (c.directorCount > 0)
                _FactRow(
                    label: 'Board',
                    value: '${c.directorCount} directors',
                    divider: true),
            ],
            if (contact.isNotEmpty) ...[
              const SizedBox(height: 24),
              const _Heading('Contact'),
              const SizedBox(height: 4),
              for (var i = 0; i < contact.length; i++)
                _FactRow(
                    label: contact[i].$1,
                    value: contact[i].$2,
                    divider: i > 0,
                    selectable: true),
            ],
            if (!c.hasProfile) ...[
              const SizedBox(height: 16),
              Text("The exchange's company profile isn't available right now.",
                  style: GoogleFonts.inter(
                      fontSize: 13, color: AppUi.textSecondary(context))),
            ],
            const SizedBox(height: 16),
            Text('From the Colombo Stock Exchange',
                style: GoogleFonts.inter(
                    fontSize: 12, color: AppUi.textHint(context))),
          ],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Text(text,
      style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppUi.textPrimary(context)));
}

class _PriceLine extends StatelessWidget {
  final CseCompany company;
  final String symbol;
  const _PriceLine({required this.company, required this.symbol});

  @override
  Widget build(BuildContext context) {
    final change = company.change ?? 0;
    final color = gainColor(context, change);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            CurrencyFormatter.format(company.price!, symbol: symbol),
            maxLines: 1,
            style: GoogleFonts.inter(
              fontSize: 28,
              fontWeight: FontWeight.w500,
              color: AppUi.textPrimary(context),
              fontFeatures: const [ui.FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (company.change != null)
          Row(
            children: [
              Icon(gainIcon(change), color: color, size: 22),
              Flexible(
                child: Text(
                  '${signedMoney(change, symbol)}  (${signedPercent(company.changePercent ?? 0)}) today',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: color,
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Where today's price sits between the lowest and highest of the last year.
class _RangeBar extends StatelessWidget {
  final double low;
  final double high;
  final double value;
  final String Function(double) format;
  const _RangeBar({
    required this.low,
    required this.high,
    required this.value,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    final span = high - low;
    final at = span <= 0 ? 0.5 : ((value - low) / span).clamp(0.0, 1.0);
    final small = GoogleFonts.inter(
      fontSize: 13,
      color: AppUi.textSecondary(context),
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );
    return Semantics(
      label:
          '12-month range, low ${format(low)}, high ${format(high)}, now ${format(value)}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('12-month range',
              style: GoogleFonts.inter(
                  fontSize: 13, color: AppUi.textSecondary(context))),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, box) {
            const dot = 14.0;
            final x = at * (box.maxWidth - dot);
            return SizedBox(
              height: dot,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppUi.raised(context),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Positioned(
                    left: x,
                    child: Container(
                      width: dot,
                      height: dot,
                      decoration: BoxDecoration(
                        color: AppUi.textPrimary(context),
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: AppUi.card(context), width: 2),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(format(low), style: small),
              Text(format(high), style: small),
            ],
          ),
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  final String label;
  final String value;
  final bool divider;
  final bool selectable;
  const _FactRow({
    required this.label,
    required this.value,
    required this.divider,
    this.selectable = false,
  });

  @override
  Widget build(BuildContext context) {
    final valueStyle = GoogleFonts.inter(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: AppUi.textPrimary(context),
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );
    return Column(
      children: [
        if (divider) Divider(height: 1, color: AppUi.border(context)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: selectable
                    ? SelectableText(value,
                        textAlign: TextAlign.end, style: valueStyle)
                    : Text(value, textAlign: TextAlign.end, style: valueStyle),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
