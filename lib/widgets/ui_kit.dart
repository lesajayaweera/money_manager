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

  /// Error / warning text with at least 4.5:1 on light and dark surfaces
  /// (the brand expense colour is only 3.2:1 on white).
  static Color errorText(BuildContext context) =>
      isDark(context) ? AppColors.expense : const Color(0xFFB8432B);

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

/// Round chevron back button used in app bars; null when there is nothing
/// to go back to.
Widget? roundBackButton(BuildContext context) {
  if (!Navigator.of(context).canPop()) return null;
  return IconButton(
    tooltip: 'Back',
    style: AppUi.roundIconStyle(context),
    icon: const Icon(Icons.chevron_left_rounded),
    onPressed: () => Navigator.of(context).maybePop(),
  );
}

/// Solid high-contrast pill button (dark on light, light on dark).
class PillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool expand;
  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = ElevatedButton.styleFrom(
      backgroundColor: AppUi.textPrimary(context),
      foregroundColor: AppUi.card(context),
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    );
    final text = Text(label,
        style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w600));
    return SizedBox(
      height: 56,
      width: expand ? double.infinity : null,
      child: icon == null
          ? ElevatedButton(onPressed: onTap, style: style, child: text)
          : ElevatedButton.icon(
              onPressed: onTap,
              style: style,
              icon: Icon(icon, size: 20),
              label: text,
            ),
    );
  }
}

/// Small bordered card with a grey label over a bold value.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const StatTile(
      {super.key, required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                  fontSize: 13, color: AppUi.textSecondary(context))),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: color ?? AppUi.textPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Friendly empty state: big emoji, title, grey explanation and one pill
/// action, with an optional quiet secondary action.
class EmptyHero extends StatelessWidget {
  final String emoji;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const EmptyHero({
    super.key,
    required this.emoji,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(emoji, style: const TextStyle(fontSize: 64)),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppUi.textPrimary(context),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 15,
            height: 1.45,
            color: AppUi.textSecondary(context),
          ),
        ),
        const SizedBox(height: 26),
        PillButton(label: actionLabel, onTap: onAction),
        if (secondaryLabel != null) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: onSecondary,
            child: Text(
              secondaryLabel!,
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: AppUi.textPrimary(context),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The category's icon on a soft tile of its own colour.
class CategoryBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const CategoryBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: AppUi.isDark(context) ? 0.22 : 0.16),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      ),
    );
  }
}
