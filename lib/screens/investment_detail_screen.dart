import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/utils/currency_formatter.dart';
import '../models/investment_model.dart';
import '../providers/investment_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/animated_money.dart';
import '../widgets/company_logo.dart';
import '../widgets/company_overview.dart';
import '../widgets/form_rows.dart';
import '../widgets/gain_style.dart';
import '../widgets/ui_kit.dart';
import 'add_investment_screen.dart';

/// One holding: what it is worth, how it got there, and the actions on it.
class InvestmentDetailScreen extends StatelessWidget {
  final int id;
  const InvestmentDetailScreen({super.key, required this.id});

  Future<void> _delete(BuildContext context, Investment item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${item.name}?',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(
          'It will be taken out of Grow. This can\'t be undone.',
          style: GoogleFonts.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
                foregroundColor: AppUi.errorText(dialogContext)),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await context.read<InvestmentProvider>().delete(item.id!);
    if (context.mounted) Navigator.of(context).pop();
  }

  Future<void> _setPrice(BuildContext context, Investment item) async {
    final symbol = context.read<SettingsProvider>().currencySymbol;
    final controller = TextEditingController(
        text: item.currentPrice == null
            ? ''
            : (item.currentPrice! == item.currentPrice!.truncateToDouble()
                ? item.currentPrice!.toInt().toString()
                : item.currentPrice.toString()));
    final unit = item.type == InvestmentType.gold ? 'gram' : 'unit';
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Price per $unit today',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}')),
            LengthLimitingTextInputFormatter(12),
          ],
          decoration: InputDecoration(prefixText: '$symbol '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final v = double.tryParse(controller.text.trim());
              if (v != null && v > 0) Navigator.pop(dialogContext, v);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !context.mounted) return;
    await context.read<InvestmentProvider>().update(
          item.copyWith(currentPrice: value, priceUpdatedAt: DateTime.now()),
        );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InvestmentProvider>();
    final symbol = context.watch<SettingsProvider>().currencySymbol;
    final matches = provider.items.where((i) => i.id == id);
    if (matches.isEmpty) {
      // Removed while this screen was open.
      return Scaffold(
        appBar: AppBar(
          leadingWidth: 64,
          leading: Center(child: roundBackButton(context)),
        ),
        body: const SizedBox.shrink(),
      );
    }
    final item = matches.first;
    final now = DateTime.now();
    String money(double v) => CurrencyFormatter.format(v, symbol: symbol);
    String qty(double v) =>
        v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
    String day(DateTime d) => DateFormat('d MMM yyyy').format(d);

    final gain = item.gainAt(now);
    final color = gainColor(context, gain);
    final isStock = item.type == InvestmentType.stock;
    final waiting = isStock && !item.hasLivePrice;

    final facts = <(String, String)>[];
    switch (item.type) {
      case InvestmentType.stock:
        facts.addAll([
          ('Symbol', item.symbol ?? ''),
          ('Shares', qty(item.quantity)),
          ('Bought at', money(item.buyPrice)),
          (
            'Price today',
            item.currentPrice == null ? 'Not yet' : money(item.currentPrice!)
          ),
        ]);
      case InvestmentType.fixedDeposit:
        facts.addAll([
          ('Deposited', money(item.invested)),
          ('Interest', '${qty(item.interestRate ?? 0)}% a year'),
          ('Started', day(item.startDate)),
          if (item.maturityDate != null) ('Matures', day(item.maturityDate!)),
          ('Earned so far', money(item.accruedInterest(now))),
          if (item.maturityValue != null)
            ('Pays at maturity', money(item.maturityValue!)),
        ]);
      case InvestmentType.gold:
        facts.addAll([
          ('Weight', '${qty(item.quantity)} g'),
          ('Bought at', '${money(item.buyPrice)} per gram'),
          (
            'Price today',
            item.currentPrice == null
                ? 'Not set'
                : '${money(item.currentPrice!)} per gram'
          ),
        ]);
      case InvestmentType.unitTrust:
        facts.addAll([
          ('Units', qty(item.quantity)),
          ('Bought at', '${money(item.buyPrice)} per unit'),
          (
            'Price today',
            item.currentPrice == null
                ? 'Not set'
                : '${money(item.currentPrice!)} per unit'
          ),
        ]);
    }
    if (item.type != InvestmentType.fixedDeposit) {
      facts.insert(facts.length - 1, ('Put in', money(item.invested)));
      facts.add(('Bought on', day(item.startDate)));
    }

    String? status;
    if (item.type == InvestmentType.fixedDeposit && item.maturityDate != null) {
      final left = item.maturityDate!.difference(now).inDays;
      status = left < 0
          ? 'Matured ${-left} ${-left == 1 ? 'day' : 'days'} ago'
          : left == 0
              ? 'Matures today'
              : '$left ${left == 1 ? 'day' : 'days'} to maturity';
    } else if (isStock && item.priceUpdatedAt != null) {
      status =
          'Price updated ${DateFormat('d MMM, h:mm a').format(item.priceUpdatedAt!)}';
    } else if (item.type.manualPrice && item.priceUpdatedAt != null) {
      status =
          'Price set ${DateFormat('d MMM yyyy').format(item.priceUpdatedAt!)}';
    }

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
          item.type.singular,
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit',
            style: AppUi.roundIconStyle(context),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) =>
                  AddInvestmentScreen(type: item.type, existing: item),
            )),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Remove',
              style: AppUi.roundIconStyle(context),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(context, item),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              children: [
                if (isStock && item.symbol != null) ...[
                  CompanyLogo(
                      path: item.logoPath,
                      ticker: item.symbol!.split('.').first,
                      size: 64),
                  const SizedBox(height: 12),
                ],
                Text(
                  isStock && item.symbol != null
                      ? '${item.symbol!.split('.').first}  ·  ${item.name}'
                      : item.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 15, color: AppUi.textSecondary(context)),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedMoney(
                    value: item.valueAt(now),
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
                if (waiting)
                  Text('Waiting for today\'s price',
                      style: GoogleFonts.inter(
                          fontSize: 15, color: AppUi.textSecondary(context)))
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(gainIcon(gain), color: color, size: 26),
                      Flexible(
                        child: Text(
                          '${signedMoney(gain, symbol)}  (${signedPercent(item.gainPercentAt(now))})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: color,
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures()
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                if (status != null) ...[
                  const SizedBox(height: 8),
                  Text(status,
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppUi.textSecondary(context))),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              decoration: AppUi.cardDecoration(context),
              child: Column(
                children: [
                  for (var i = 0; i < facts.length; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1, indent: 16, color: AppUi.border(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Text(facts[i].$1,
                              style: GoogleFonts.inter(
                                  fontSize: 15,
                                  color: AppUi.textSecondary(context))),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              facts[i].$2,
                              textAlign: TextAlign.end,
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: AppUi.textPrimary(context),
                                fontFeatures: const [
                                  ui.FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (isStock && item.symbol != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: CompanyOverview(
                symbol: item.symbol!,
                name: item.name,
                logoPath: item.logoPath,
              ),
            ),
          if (item.type.manualPrice)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: PillButton(
                label: 'Update today\'s price',
                icon: Icons.trending_up_rounded,
                expand: true,
                onTap: () => _setPrice(context, item),
              ),
            ),
          if (item.note != null && item.note!.isNotEmpty)
            FormHintText(
              item.note!,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            ),
        ],
      ),
    );
  }
}
