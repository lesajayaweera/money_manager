import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import 'ui_kit.dart';

/// Colour and sign for a gain or a loss. The sign and an arrow are always
/// shown too, so the meaning never rests on colour alone.
Color gainColor(BuildContext context, double gain) {
  if (gain.abs() < 0.005) return AppUi.textSecondary(context);
  return gain > 0 ? AppColors.income : AppUi.errorText(context);
}

String signedMoney(double v, String symbol) {
  if (v.abs() < 0.005) return CurrencyFormatter.format(0, symbol: symbol);
  return CurrencyFormatter.formatWithSign(v, symbol: symbol);
}

String signedPercent(double v) {
  final sign = v.abs() < 0.005 ? '' : (v > 0 ? '+' : '-');
  return '$sign${v.abs().toStringAsFixed(2)}%';
}

IconData gainIcon(double gain) {
  if (gain.abs() < 0.005) return Icons.remove_rounded;
  return gain > 0
      ? Icons.arrow_drop_up_rounded
      : Icons.arrow_drop_down_rounded;
}
