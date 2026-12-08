class PreferenceKeys {
  PreferenceKeys._();

  static const String hasShownInitialSplash = 'hasShownInitialSplash';

  // ─── Notifications ────────────────────────────────────────────────────────
  // Minutes values are minutes after midnight, local time.

  static const String notifDailyEnabled = 'notif_daily_enabled';
  static const String notifDailyMinutes = 'notif_daily_minutes';
  static const String notifBudgetEnabled = 'notif_budget_enabled';
  static const String notifWeeklyEnabled = 'notif_weekly_enabled';
  static const String notifWeeklyMinutes = 'notif_weekly_minutes';

  /// [DateTime.sunday] or [DateTime.monday].
  static const String notifWeeklyDay = 'notif_weekly_day';
  static const String notifFdEnabled = 'notif_fd_enabled';
  static const String notifFdLeadDays = 'notif_fd_lead_days';
  static const String notifDuesEnabled = 'notif_dues_enabled';
  static const String notifDuesLeadDays = 'notif_dues_lead_days';

  /// Time of day for fixed deposit and lend/borrow due reminders.
  static const String notifDueMinutes = 'notif_due_minutes';
  static const String notifQuietEnabled = 'notif_quiet_enabled';
  static const String notifQuietStartMinutes = 'notif_quiet_start_minutes';
  static const String notifQuietEndMinutes = 'notif_quiet_end_minutes';

  /// Notification permission was asked for once on opening the app.
  static const String notifPermissionAsked = 'notif_permission_asked';

  /// When the last spending-pace notice was (or will be) delivered, as an
  /// ISO 8601 string; keeps that notice to about once a week.
  static const String notifLastBudgetPaceAt = 'notif_last_budget_pace_at';
}
