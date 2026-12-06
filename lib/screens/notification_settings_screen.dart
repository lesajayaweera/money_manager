import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_colors.dart';
import '../models/notification_prefs.dart';
import '../providers/notification_settings_provider.dart';
import '../services/notification_planner.dart';
import '../widgets/form_rows.dart';
import '../widgets/settings_rows.dart';
import '../widgets/ui_kit.dart';

/// Which reminders Moneygrow sends, when, and when it stays quiet.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<NotificationSettingsProvider>().load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the system settings: pick up a changed permission.
    if (state == AppLifecycleState.resumed) {
      context.read<NotificationSettingsProvider>().refreshPermission();
    }
  }

  Future<void> _pickTime(
    int current,
    ValueChanged<int> onPicked,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null) onPicked(picked.hour * 60 + picked.minute);
  }

  Future<void> _pickLead({
    required String title,
    required List<int> choices,
    required int current,
    required String Function(int) label,
    required ValueChanged<int> onPicked,
  }) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FormSheet(
        title: title,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in choices)
              FormSheetOption(
                icon: Icons.schedule_rounded,
                color: AppColors.primary,
                title: label(c),
                selected: c == current,
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onPicked(picked);
  }

  static String _fdLead(int d) => d == 1 ? '1 day before' : '$d days before';
  static String _dueLead(int d) => d == 0
      ? 'On the day'
      : (d == 1 ? '1 day before' : '$d days before');

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationSettingsProvider>();
    final p = provider.prefs;
    void set(NotificationPrefs next) => provider.update(next);

    final quietNotes = <String>[
      if (p.dailyEnabled && NotificationPlanner.isQuiet(
          NotificationPlanner.atMinutes(DateTime(2026), p.dailyMinutes), p))
        'The daily reminder',
      if (p.weeklyEnabled && NotificationPlanner.isQuiet(
          NotificationPlanner.atMinutes(DateTime(2026), p.weeklyMinutes), p))
        'The weekly summary',
      if ((p.fdEnabled || p.duesEnabled) && NotificationPlanner.isQuiet(
          NotificationPlanner.atMinutes(DateTime(2026), p.dueMinutes), p))
        'Due date reminders',
    ];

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
          'Notifications',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppUi.textPrimary(context),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 48),
        children: [
          if (provider.loaded && provider.supported && !provider.permitted)
            _PermissionCard(provider: provider),

          const SettingsGroupLabel('Reminders'),
          SettingsGroup(children: [
            SettingsSwitchRow(
              icon: Icons.edit_note_rounded,
              label: 'Daily reminder',
              subtitle: "A nudge to log the day's spending",
              value: p.dailyEnabled,
              onChanged: (v) => set(p.copyWith(dailyEnabled: v)),
            ),
            if (p.dailyEnabled)
              SettingsRow(
                icon: Icons.schedule_rounded,
                label: 'Time',
                value: NotificationPrefs.formatMinutes(p.dailyMinutes),
                onTap: () => _pickTime(p.dailyMinutes,
                    (m) => set(p.copyWith(dailyMinutes: m))),
              ),
            SettingsSwitchRow(
              icon: Icons.pie_chart_outline_rounded,
              label: 'Budget alerts',
              subtitle: 'When spending is close to, or past, your budget',
              value: p.budgetEnabled,
              onChanged: (v) => set(p.copyWith(budgetEnabled: v)),
            ),
            SettingsSwitchRow(
              icon: Icons.insights_rounded,
              label: 'Weekly summary',
              subtitle: 'A short look back at your week',
              value: p.weeklyEnabled,
              onChanged: (v) => set(p.copyWith(weeklyEnabled: v)),
            ),
            if (p.weeklyEnabled)
              SettingsRow(
                icon: Icons.schedule_rounded,
                label: 'Time',
                value: NotificationPrefs.formatMinutes(p.weeklyMinutes),
                onTap: () => _pickTime(p.weeklyMinutes,
                    (m) => set(p.copyWith(weeklyMinutes: m))),
              ),
          ]),
          if (p.weeklyEnabled) ...[
            const SizedBox(height: 12),
            FormSegmented<int>(
              options: const [
                (DateTime.sunday, 'Sunday'),
                (DateTime.monday, 'Monday'),
              ],
              selected: p.weeklyDay,
              onChanged: (d) => set(p.copyWith(weeklyDay: d)),
            ),
            const FormHintText(
              'Sunday covers the week that is ending. Monday looks back at '
              'the week that has just ended.',
              padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
            ),
          ],

          const SettingsGroupLabel('Due dates'),
          SettingsGroup(children: [
            SettingsSwitchRow(
              icon: Icons.savings_outlined,
              label: 'Fixed deposit maturity',
              subtitle: 'Before and on the day a deposit matures',
              value: p.fdEnabled,
              onChanged: (v) => set(p.copyWith(fdEnabled: v)),
            ),
            if (p.fdEnabled)
              SettingsRow(
                icon: Icons.event_outlined,
                label: 'First reminder',
                value: _fdLead(p.fdLeadDays),
                onTap: () => _pickLead(
                  title: 'Fixed deposit reminder',
                  choices: NotificationPrefs.fdLeadChoices,
                  current: p.fdLeadDays,
                  label: _fdLead,
                  onPicked: (d) => set(p.copyWith(fdLeadDays: d)),
                ),
              ),
            SettingsSwitchRow(
              icon: Icons.handshake_outlined,
              label: 'Lends and borrows',
              subtitle: 'Before and on the day money is due back',
              value: p.duesEnabled,
              onChanged: (v) => set(p.copyWith(duesEnabled: v)),
            ),
            if (p.duesEnabled)
              SettingsRow(
                icon: Icons.event_outlined,
                label: 'First reminder',
                value: _dueLead(p.duesLeadDays),
                onTap: () => _pickLead(
                  title: 'Lend and borrow reminder',
                  choices: NotificationPrefs.duesLeadChoices,
                  current: p.duesLeadDays,
                  label: _dueLead,
                  onPicked: (d) => set(p.copyWith(duesLeadDays: d)),
                ),
              ),
            if (p.fdEnabled || p.duesEnabled)
              SettingsRow(
                icon: Icons.schedule_rounded,
                label: 'Time',
                value: NotificationPrefs.formatMinutes(p.dueMinutes),
                onTap: () => _pickTime(
                    p.dueMinutes, (m) => set(p.copyWith(dueMinutes: m))),
              ),
          ]),

          const SettingsGroupLabel('Quiet hours'),
          SettingsGroup(children: [
            SettingsSwitchRow(
              icon: Icons.bedtime_outlined,
              label: 'Quiet hours',
              subtitle: 'Nothing is delivered in this window',
              value: p.quietEnabled,
              onChanged: (v) => set(p.copyWith(quietEnabled: v)),
            ),
            if (p.quietEnabled) ...[
              SettingsRow(
                icon: Icons.nights_stay_outlined,
                label: 'From',
                value: NotificationPrefs.formatMinutes(p.quietStartMinutes),
                onTap: () => _pickTime(p.quietStartMinutes,
                    (m) => set(p.copyWith(quietStartMinutes: m))),
              ),
              SettingsRow(
                icon: Icons.wb_sunny_outlined,
                label: 'Until',
                value: NotificationPrefs.formatMinutes(p.quietEndMinutes),
                onTap: () => _pickTime(p.quietEndMinutes,
                    (m) => set(p.copyWith(quietEndMinutes: m))),
              ),
            ],
          ]),
          if (p.quietEnabled && quietNotes.isNotEmpty)
            FormHintText(
              '${quietNotes.join(', ')} ${quietNotes.length == 1 ? 'falls' : 'fall'} '
              'inside quiet hours, so '
              '${quietNotes.length == 1 ? 'it arrives' : 'they arrive'} at '
              '${NotificationPrefs.formatMinutes(p.quietEndMinutes)} instead.',
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            ),

          if (provider.supported) ...[
            const SettingsGroupLabel('More'),
            SettingsGroup(children: [
              SettingsRow(
                icon: Icons.notifications_active_outlined,
                label: 'Send a test notification',
                onTap: provider.permitted
                    ? provider.sendTest
                    : () => _needPermission(provider),
              ),
              SettingsRow(
                icon: Icons.tune_rounded,
                label: 'System notification settings',
                onTap: provider.openSystemSettings,
              ),
            ]),
          ],
          const FormHintText(
            'Reminders are created on this phone from your own data. '
            'Nothing is sent to a server.',
            padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
          ),
        ],
      ),
    );
  }

  void _needPermission(NotificationSettingsProvider provider) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Allow notifications first',
            style: GoogleFonts.inter(fontSize: 13)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Shown while Android does not let Moneygrow post notifications.
class _PermissionCard extends StatelessWidget {
  final NotificationSettingsProvider provider;
  const _PermissionCard({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: AppUi.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_off_outlined,
                  size: 22, color: AppUi.textSecondary(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Notifications are off for Moneygrow',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppUi.textPrimary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Your choices below are saved, but nothing will arrive until '
            'notifications are allowed.',
            style: GoogleFonts.inter(
                fontSize: 14,
                height: 1.4,
                color: AppUi.textSecondary(context)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton(
                onPressed: provider.requestPermission,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
                child: Text('Allow notifications',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: provider.openSystemSettings,
                child: Text('Open settings',
                    style: GoogleFonts.inter(
                        color: AppUi.textSecondary(context))),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
