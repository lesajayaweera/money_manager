import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/constants/app_colors.dart';

/// Small shared building blocks for the calm, flat look used across the app:
/// neutral cards, faint borders and small capital section headings.
class AppUi {
  AppUi._();

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Card / tile background.
  static Color card(BuildContext context) =>
      isDark(context) ? AppColors.darkSurface : AppColors.surface;

  /// Slightly raised fill inside a card (icon tiles, inputs, chips).
  static Color raised(BuildContext context) =>
      isDark(context) ? AppColors.darkSurface2 : AppColors.lightSurface2;

  /// Faint card border.
  static Color border(BuildContext context) =>
      isDark(context) ? AppColors.darkDivider : AppColors.lightDivider;

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? AppColors.darkTextPrimary : AppColors.textPrimary;

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? AppColors.darkTextSecondary : AppColors.textSecondary;

  static Color textHint(BuildContext context) =>
      isDark(context) ? AppColors.darkTextHint : AppColors.textHint;

  /// Round, card-filled icon button (back / close / edit in headers).
  static ButtonStyle roundIconStyle(BuildContext context) =>
      IconButton.styleFrom(
        backgroundColor: card(context),
        foregroundColor: textPrimary(context),
        fixedSize: const Size(44, 44),
        shape: CircleBorder(side: BorderSide(color: border(context))),
      );

  /// Standard flat card decoration.
  static BoxDecoration cardDecoration(BuildContext context) => BoxDecoration(
        color: card(context),
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        border: Border.all(color: border(context)),
      );
}

/// Small, letter-spaced capital heading that separates sections
/// (e.g. "ACCOUNTS", "RECENT TRANSACTIONS").
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final EdgeInsets padding;

  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 28, 4, 12),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
                color: AppUi.textSecondary(context),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Neutral rounded-square tile holding a coloured icon, used in lists
/// instead of bright filled circles.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}
