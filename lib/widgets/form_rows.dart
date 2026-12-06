import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/constants/app_colors.dart';
import 'ui_kit.dart';

/// Shared pieces of the full-screen add / edit forms (accounts, lends and
/// borrows): divider-separated rows with a round icon, picker rows that open
/// a bottom sheet, and the sheet itself.

/// A plain text field look: no box, fill or outline from the app theme.
InputDecoration bareInput({
  String? hintText,
  TextStyle? hintStyle,
  String? counterText,
}) =>
    InputDecoration(
      isCollapsed: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
      hintText: hintText,
      hintStyle: hintStyle,
      counterText: counterText,
    );

/// Neutral round icon at the start of a form row.
class FormRowIcon extends StatelessWidget {
  final IconData icon;
  const FormRowIcon(this.icon, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: AppUi.textSecondary(context), size: 24),
    );
  }
}

/// A row that shows a label and the current value, and opens a picker.
class FormPickerRow extends StatelessWidget {
  final IconData leading;
  final String label;
  final String value;
  final bool muted;
  final VoidCallback onTap;

  const FormPickerRow({
    super.key,
    required this.leading,
    required this.label,
    required this.value,
    required this.onTap,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              FormRowIcon(leading),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: GoogleFonts.inter(
                            fontSize: 14, color: AppUi.textSecondary(context))),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        color: muted
                            ? AppUi.textHint(context)
                            : AppUi.textPrimary(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more_rounded,
                  color: AppUi.textSecondary(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small explanatory text under a row.
class FormHintText extends StatelessWidget {
  final String text;
  final EdgeInsets padding;
  const FormHintText(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 14),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(text,
          style: GoogleFonts.inter(
              fontSize: 13, height: 1.4, color: AppUi.textSecondary(context))),
    );
  }
}

/// Inline validation message with an icon, so it never relies on colour.
class FormErrorText extends StatelessWidget {
  final String text;
  final EdgeInsets padding;
  const FormErrorText(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 14),
  });

  @override
  Widget build(BuildContext context) {
    final color = AppUi.errorText(context);
    return Padding(
      padding: padding,
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.error_rounded, size: 16, color: color),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text,
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet frame with a grabber and a title.
class FormSheet extends StatelessWidget {
  final String title;
  final Widget child;
  const FormSheet({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      decoration: BoxDecoration(
        color: AppUi.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppUi.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppUi.textPrimary(context),
                ),
              ),
            ),
            child,
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// One choice in a [FormSheet].
class FormSheetOption extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  /// Replaces the round icon, for example with a company logo.
  final Widget? leading;

  const FormSheetOption({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              leading ??
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppUi.textPrimary(context))),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!,
                          style: GoogleFonts.inter(
                              fontSize: 13,
                              color: AppUi.textSecondary(context))),
                    ],
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_rounded, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom action button shared by the add / edit forms.
class FormSaveButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool busy;
  final VoidCallback onPressed;

  const FormSaveButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: SizedBox(
        height: 56,
        child: FilledButton(
          // While saving, stay in the enabled look so the spinner is visible,
          // but ignore further taps.
          onPressed: enabled ? (busy ? () {} : onPressed) : null,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppUi.raised(context),
            disabledForegroundColor: AppUi.textHint(context),
            shape: const StadiumBorder(),
          ),
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2),
                )
              : Text(
                  label,
                  style: GoogleFonts.inter(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
        ),
      ),
    );
  }
}

/// Rounded choice chip with a 44pt target. Selection is shown with a
/// border and a check, not colour alone.
class FormPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const FormPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final fg = AppUi.textPrimary(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: AppUi.raised(context),
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? fg : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(Icons.check_rounded, size: 18, color: fg),
                    )
                  else if (icon != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(icon,
                          size: 18, color: AppUi.textSecondary(context)),
                    ),
                  Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two or three equal segments, text only. The selection is shown by a
/// raised thumb and weight, not by colour.
class FormSegmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  const FormSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppUi.isDark(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final index = options.indexWhere((o) => o.$1 == selected);
    final n = options.length;
    final x = n == 1 ? 0.0 : -1.0 + 2.0 * (index < 0 ? 0 : index) / (n - 1);

    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppUi.card(context) : AppUi.raised(context),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment(x, 0),
              child: FractionallySizedBox(
                widthFactor: 1 / n,
                heightFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: dark ? AppUi.raised(context) : AppUi.card(context),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: dark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                for (final o in options)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: o.$1 == selected,
                      label: o.$2,
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (o.$1 == selected) return;
                          HapticFeedback.selectionClick();
                          onChanged(o.$1);
                        },
                        child: Center(
                          child: Text(
                            o.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: o.$1 == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: o.$1 == selected
                                  ? AppUi.textPrimary(context)
                                  : AppUi.textSecondary(context),
                            ),
                          ),
                        ),
                      ),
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

/// A form row with a round icon, a small label and an editable number (or
/// text) beside it. Used where the value is typed straight into the row.
class FormInputRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final TextEditingController controller;
  final VoidCallback? onChanged;
  final String? prefix;
  final String? suffix;
  final String hint;
  final int maxLength;

  /// Digits only, no decimal point.
  final bool wholeNumber;

  /// Free text instead of a number.
  final bool text;
  final TextInputAction textInputAction;

  const FormInputRow({
    super.key,
    required this.icon,
    required this.label,
    required this.controller,
    this.onChanged,
    this.prefix,
    this.suffix,
    this.hint = '0',
    this.maxLength = 12,
    this.wholeNumber = false,
    this.text = false,
    this.textInputAction = TextInputAction.next,
  });

  @override
  Widget build(BuildContext context) {
    final valueStyle = GoogleFonts.inter(
      fontSize: 18,
      color: AppUi.textPrimary(context),
      fontFeatures: text ? null : const [ui.FontFeature.tabularFigures()],
    );
    final affix =
        GoogleFonts.inter(fontSize: 18, color: AppUi.textHint(context));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          FormRowIcon(icon),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 14, color: AppUi.textSecondary(context))),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (prefix != null) ...[
                      ExcludeSemantics(child: Text(prefix!, style: affix)),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Semantics(
                        label: label,
                        child: TextField(
                          controller: controller,
                          style: valueStyle,
                          keyboardType: text
                              ? TextInputType.text
                              : TextInputType.numberWithOptions(
                                  decimal: !wholeNumber),
                          textCapitalization: text
                              ? TextCapitalization.words
                              : TextCapitalization.none,
                          textInputAction: textInputAction,
                          inputFormatters: [
                            if (!text)
                              FilteringTextInputFormatter.allow(wholeNumber
                                  ? RegExp(r'^\d*')
                                  : RegExp(r'^\d*\.?\d{0,4}')),
                            LengthLimitingTextInputFormatter(maxLength),
                          ],
                          onChanged: onChanged == null ? null : (_) => onChanged!(),
                          decoration:
                              bareInput(hintText: hint, hintStyle: affix),
                        ),
                      ),
                    ),
                    if (suffix != null)
                      ExcludeSemantics(child: Text(suffix!, style: affix)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
