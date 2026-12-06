import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/constants/app_colors.dart';
import 'ui_kit.dart';

/// Grouped settings rows in the same look as the Settings screen: a quiet
/// label, then one flat card of rows separated by hairlines.

class SettingsGroupLabel extends StatelessWidget {
  final String text;
  const SettingsGroupLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppUi.textSecondary(context),
        ),
      ),
    );
  }
}

/// One card of rows separated by hairlines that start at the label column.
class SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const SettingsGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppUi.cardDecoration(context),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 56,
                color: AppUi.border(context),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _RowFrame extends StatelessWidget {
  final IconData icon;
  final Widget body;
  final Widget? end;
  const _RowFrame({required this.icon, required this.body, this.end});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Icon(icon, size: 22, color: AppUi.textSecondary(context)),
            ),
            const SizedBox(width: 16),
            Expanded(child: body),
            if (end != null) end!,
          ],
        ),
      ),
    );
  }
}

/// A row that opens something; shows its current [value] and a chevron.
class SettingsRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;

  const SettingsRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: value == null ? label : '$label, $value',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: _RowFrame(
          icon: icon,
          body: Text(label,
              style: GoogleFonts.inter(
                  fontSize: 16, color: AppUi.textPrimary(context))),
          end: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (value != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        fontSize: 15, color: AppUi.textSecondary(context)),
                  ),
                ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  size: 20, color: AppUi.textHint(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row with an on/off switch and an optional line of explanation.
class SettingsSwitchRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SettingsSwitchRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: _RowFrame(
          icon: icon,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: GoogleFonts.inter(
                      fontSize: 16, color: AppUi.textPrimary(context))),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!,
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        height: 1.3,
                        color: AppUi.textSecondary(context))),
              ],
            ],
          ),
          end: Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
