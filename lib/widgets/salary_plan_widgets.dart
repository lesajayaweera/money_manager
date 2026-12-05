import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../models/salary_plan_model.dart';
import 'ui_kit.dart';

/// Shared pieces of the Salary Planner: the salary strip (the feature's one
/// signature element), its legend and the status line under it.
///
/// Colour rule for the planner: the four destination colours are used only
/// for graphics (strip segments, dots, icons), never for text, so text keeps
/// its contrast in light and dark. Text is always primary or secondary.
class PlanUi {
  PlanUi._();

  /// Plural label used in the strip legend and group headers.
  static String groupLabel(AllocationType t) {
    switch (t) {
      case AllocationType.category:
        return 'Expenses';
      case AllocationType.savingsGoal:
        return 'Savings';
      case AllocationType.loan:
        return 'Loans';
      case AllocationType.creditCard:
        return 'Card payments';
    }
  }

  /// One-word label used on the type picker.
  static String choiceLabel(AllocationType t) {
    switch (t) {
      case AllocationType.category:
        return 'Expense';
      case AllocationType.savingsGoal:
        return 'Savings';
      case AllocationType.loan:
        return 'Loan';
      case AllocationType.creditCard:
        return 'Card';
    }
  }

  /// Error / over-plan text colour with at least 4.5:1 on light and dark
  /// surfaces (the brand expense colour is only 3.2:1 on white).
  static Color errorText(BuildContext context) => AppUi.errorText(context);

  static Map<AllocationType, double> totals(Iterable<SalaryAllocation> a) {
    final map = {for (final t in AllocationType.values) t: 0.0};
    for (final x in a) {
      map[x.type] = map[x.type]! + x.amount;
    }
    return map;
  }
}

/// A single stacked bar: the salary split into where it goes, with the
/// unplanned part left as an empty track.
class SalaryStrip extends StatelessWidget {
  final double income;
  final Map<AllocationType, double> totals;
  final String symbol;
  final double height;

  const SalaryStrip({
    super.key,
    required this.income,
    required this.totals,
    required this.symbol,
    this.height = 14,
  });

  @override
  Widget build(BuildContext context) {
    final allocated = totals.values.fold(0.0, (a, b) => a + b);
    final base = income > allocated ? income : allocated;
    final parts = <Widget>[];
    final described = <String>[];

    if (base > 0) {
      for (final t in AllocationType.values) {
        final v = totals[t] ?? 0;
        if (v <= 0) continue;
        if (parts.isNotEmpty) {
          parts.add(Container(width: 2, color: AppUi.card(context)));
        }
        parts.add(Expanded(
          flex: (v / base * 1000).round().clamp(1, 1000),
          child: Container(color: t.color),
        ));
        described.add('${PlanUi.groupLabel(t)} '
            '${CurrencyFormatter.format(v, symbol: symbol)}');
      }
      final rest = base - allocated;
      if (rest > 0 && allocated > 0) {
        parts.add(Expanded(
          flex: (rest / base * 1000).round().clamp(1, 1000),
          child: const SizedBox.shrink(),
        ));
      }
    }

    return Semantics(
      label: described.isEmpty
          ? 'Nothing planned yet'
          : 'Salary split: ${described.join(', ')}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: Container(
          height: height,
          color: AppUi.raised(context),
          child: Row(children: parts),
        ),
      ),
    );
  }
}

/// Wrapping legend for [SalaryStrip]: dot, label and amount for every
/// destination that has money, plus what is left.
class SalaryLegend extends StatelessWidget {
  final double income;
  final Map<AllocationType, double> totals;
  final String symbol;

  const SalaryLegend({
    super.key,
    required this.income,
    required this.totals,
    required this.symbol,
  });

  @override
  Widget build(BuildContext context) {
    final allocated = totals.values.fold(0.0, (a, b) => a + b);
    final left = income - allocated;
    final items = <Widget>[
      for (final t in AllocationType.values)
        if ((totals[t] ?? 0) > 0)
          _LegendItem(
            dot: BoxDecoration(
              color: t.color,
              borderRadius: BorderRadius.circular(3),
            ),
            label: PlanUi.groupLabel(t),
            value: CurrencyFormatter.format(totals[t]!, symbol: symbol),
          ),
      if (left > 0.5)
        _LegendItem(
          dot: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: AppUi.textHint(context), width: 1.5),
          ),
          label: 'Left',
          value: CurrencyFormatter.format(left, symbol: symbol),
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: Wrap(spacing: 18, runSpacing: 10, children: items),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final BoxDecoration dot;
  final String label;
  final String value;
  const _LegendItem(
      {required this.dot, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: dot),
        const SizedBox(width: 6),
        Text.rich(
          TextSpan(children: [
            TextSpan(
              text: '$label  ',
              style: GoogleFonts.inter(
                  fontSize: 13, color: AppUi.textSecondary(context)),
            ),
            TextSpan(
              text: value,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppUi.textPrimary(context),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

/// One line that says where the plan stands, with an icon so the state is
/// never carried by colour alone.
class PlanStatusLine extends StatelessWidget {
  final double income;
  final double unallocated;
  final String symbol;
  final double fontSize;

  const PlanStatusLine({
    super.key,
    required this.income,
    required this.unallocated,
    required this.symbol,
    this.fontSize = 15,
  });

  @override
  Widget build(BuildContext context) {
    if (income <= 0) return const SizedBox.shrink();
    final IconData icon;
    final Color iconColor;
    final String text;
    if (unallocated > 0.5) {
      icon = Icons.donut_large_rounded;
      iconColor = AppUi.textSecondary(context);
      text = '${CurrencyFormatter.format(unallocated, symbol: symbol)} '
          'left to plan';
    } else if (unallocated < -0.5) {
      icon = Icons.error_rounded;
      iconColor = AppColors.expense;
      text = '${CurrencyFormatter.format(-unallocated, symbol: symbol)} '
          'more than your salary';
    } else {
      icon = Icons.check_circle_rounded;
      iconColor = AppColors.income;
      text = 'Every rupee has a job';
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: fontSize + 3, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.inter(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: unallocated < -0.5
                  ? PlanUi.errorText(context)
                  : AppUi.textPrimary(context),
            ),
          ),
        ),
      ],
    );
  }
}
