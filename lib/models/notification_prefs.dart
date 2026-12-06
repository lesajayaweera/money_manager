import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/preference_keys.dart';

/// The user's choices for reminders: which ones are on, when they arrive and
/// the quiet hours in which nothing is delivered. Immutable; the settings
/// screen swaps in a changed copy.
class NotificationPrefs {
  final bool dailyEnabled;
  final int dailyMinutes;
  final bool budgetEnabled;
  final bool weeklyEnabled;
  final int weeklyMinutes;

  /// [DateTime.sunday] (this week's summary) or [DateTime.monday] (last
  /// week's summary).
  final int weeklyDay;
  final bool fdEnabled;
  final int fdLeadDays;
  final bool duesEnabled;
  final int duesLeadDays;
  final int dueMinutes;
  final bool quietEnabled;
  final int quietStartMinutes;
  final int quietEndMinutes;

  const NotificationPrefs({
    this.dailyEnabled = true,
    this.dailyMinutes = 20 * 60,
    this.budgetEnabled = true,
    this.weeklyEnabled = true,
    this.weeklyMinutes = 18 * 60,
    this.weeklyDay = DateTime.sunday,
    this.fdEnabled = true,
    this.fdLeadDays = 3,
    this.duesEnabled = true,
    this.duesLeadDays = 1,
    this.dueMinutes = 9 * 60,
    this.quietEnabled = true,
    this.quietStartMinutes = 22 * 60,
    this.quietEndMinutes = 7 * 60,
  });

  /// Days ahead the user can ask to be told about a maturity or due date.
  static const List<int> fdLeadChoices = [1, 3, 7, 14];
  static const List<int> duesLeadChoices = [0, 1, 3, 7];

  bool get anyEnabled =>
      dailyEnabled ||
      budgetEnabled ||
      weeklyEnabled ||
      fdEnabled ||
      duesEnabled;

  NotificationPrefs copyWith({
    bool? dailyEnabled,
    int? dailyMinutes,
    bool? budgetEnabled,
    bool? weeklyEnabled,
    int? weeklyMinutes,
    int? weeklyDay,
    bool? fdEnabled,
    int? fdLeadDays,
    bool? duesEnabled,
    int? duesLeadDays,
    int? dueMinutes,
    bool? quietEnabled,
    int? quietStartMinutes,
    int? quietEndMinutes,
  }) =>
      NotificationPrefs(
        dailyEnabled: dailyEnabled ?? this.dailyEnabled,
        dailyMinutes: dailyMinutes ?? this.dailyMinutes,
        budgetEnabled: budgetEnabled ?? this.budgetEnabled,
        weeklyEnabled: weeklyEnabled ?? this.weeklyEnabled,
        weeklyMinutes: weeklyMinutes ?? this.weeklyMinutes,
        weeklyDay: weeklyDay ?? this.weeklyDay,
        fdEnabled: fdEnabled ?? this.fdEnabled,
        fdLeadDays: fdLeadDays ?? this.fdLeadDays,
        duesEnabled: duesEnabled ?? this.duesEnabled,
        duesLeadDays: duesLeadDays ?? this.duesLeadDays,
        dueMinutes: dueMinutes ?? this.dueMinutes,
        quietEnabled: quietEnabled ?? this.quietEnabled,
        quietStartMinutes: quietStartMinutes ?? this.quietStartMinutes,
        quietEndMinutes: quietEndMinutes ?? this.quietEndMinutes,
      );

  static Future<NotificationPrefs> load([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    const d = NotificationPrefs();
    return NotificationPrefs(
      dailyEnabled:
          p.getBool(PreferenceKeys.notifDailyEnabled) ?? d.dailyEnabled,
      dailyMinutes: _minutes(
          p.getInt(PreferenceKeys.notifDailyMinutes), d.dailyMinutes),
      budgetEnabled:
          p.getBool(PreferenceKeys.notifBudgetEnabled) ?? d.budgetEnabled,
      weeklyEnabled:
          p.getBool(PreferenceKeys.notifWeeklyEnabled) ?? d.weeklyEnabled,
      weeklyMinutes: _minutes(
          p.getInt(PreferenceKeys.notifWeeklyMinutes), d.weeklyMinutes),
      weeklyDay: p.getInt(PreferenceKeys.notifWeeklyDay) == DateTime.monday
          ? DateTime.monday
          : DateTime.sunday,
      fdEnabled: p.getBool(PreferenceKeys.notifFdEnabled) ?? d.fdEnabled,
      fdLeadDays: _choice(p.getInt(PreferenceKeys.notifFdLeadDays),
          fdLeadChoices, d.fdLeadDays),
      duesEnabled:
          p.getBool(PreferenceKeys.notifDuesEnabled) ?? d.duesEnabled,
      duesLeadDays: _choice(p.getInt(PreferenceKeys.notifDuesLeadDays),
          duesLeadChoices, d.duesLeadDays),
      dueMinutes:
          _minutes(p.getInt(PreferenceKeys.notifDueMinutes), d.dueMinutes),
      quietEnabled:
          p.getBool(PreferenceKeys.notifQuietEnabled) ?? d.quietEnabled,
      quietStartMinutes: _minutes(
          p.getInt(PreferenceKeys.notifQuietStartMinutes),
          d.quietStartMinutes),
      quietEndMinutes: _minutes(
          p.getInt(PreferenceKeys.notifQuietEndMinutes), d.quietEndMinutes),
    );
  }

  Future<void> save([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setBool(PreferenceKeys.notifDailyEnabled, dailyEnabled);
    await p.setInt(PreferenceKeys.notifDailyMinutes, dailyMinutes);
    await p.setBool(PreferenceKeys.notifBudgetEnabled, budgetEnabled);
    await p.setBool(PreferenceKeys.notifWeeklyEnabled, weeklyEnabled);
    await p.setInt(PreferenceKeys.notifWeeklyMinutes, weeklyMinutes);
    await p.setInt(PreferenceKeys.notifWeeklyDay, weeklyDay);
    await p.setBool(PreferenceKeys.notifFdEnabled, fdEnabled);
    await p.setInt(PreferenceKeys.notifFdLeadDays, fdLeadDays);
    await p.setBool(PreferenceKeys.notifDuesEnabled, duesEnabled);
    await p.setInt(PreferenceKeys.notifDuesLeadDays, duesLeadDays);
    await p.setInt(PreferenceKeys.notifDueMinutes, dueMinutes);
    await p.setBool(PreferenceKeys.notifQuietEnabled, quietEnabled);
    await p.setInt(PreferenceKeys.notifQuietStartMinutes, quietStartMinutes);
    await p.setInt(PreferenceKeys.notifQuietEndMinutes, quietEndMinutes);
  }

  static int _minutes(int? v, int fallback) =>
      v != null && v >= 0 && v < 24 * 60 ? v : fallback;

  static int _choice(int? v, List<int> choices, int fallback) =>
      v != null && choices.contains(v) ? v : fallback;

  /// "8:00 PM" from minutes after midnight.
  static String formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    final suffix = h < 12 ? 'AM' : 'PM';
    return '$hour12:${m.toString().padLeft(2, '0')} $suffix';
  }
}
