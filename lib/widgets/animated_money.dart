import 'package:flutter/material.dart';

import '../core/utils/currency_formatter.dart';

/// The one easing curve and the length of a number change, shared by the
/// Grow screens.
const Curve growEase = Cubic(0.22, 1, 0.36, 1);
const Duration growTween = Duration(milliseconds: 300);

/// An amount of money that counts from its old value to its new one when it
/// changes, so a price update is seen rather than only appearing. The first
/// time it is shown it just appears.
class AnimatedMoney extends StatelessWidget {
  final double value;
  final String symbol;
  final TextStyle style;
  final int maxLines;

  const AnimatedMoney({
    super.key,
    required this.value,
    required this.symbol,
    required this.style,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: growTween,
      curve: growEase,
      builder: (context, v, _) => Text(
        CurrencyFormatter.format(v, symbol: symbol),
        maxLines: maxLines,
        style: style,
      ),
    );
  }
}
