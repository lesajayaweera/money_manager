import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/constants/preference_keys.dart';
import 'package:money_manager/models/notification_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a fresh install gets the gentle defaults', () async {
    final p = await NotificationPrefs.load();
    expect(p.dailyEnabled, isTrue);
    expect(p.dailyMinutes, 20 * 60);
    expect(p.weeklyDay, DateTime.sunday);
    expect(p.fdLeadDays, 3);
    expect(p.duesLeadDays, 1);
    expect(p.quietEnabled, isTrue);
    expect(p.quietStartMinutes, 22 * 60);
    expect(p.quietEndMinutes, 7 * 60);
  });

  test('saved choices come back', () async {
    final saved = const NotificationPrefs().copyWith(
      dailyEnabled: false,
      dailyMinutes: 8 * 60 + 30,
      weeklyDay: DateTime.monday,
      fdLeadDays: 14,
      duesLeadDays: 0,
      dueMinutes: 10 * 60,
      quietEnabled: false,
      quietStartMinutes: 23 * 60,
      quietEndMinutes: 6 * 60 + 15,
    );
    await saved.save();
    final p = await NotificationPrefs.load();
    expect(p.dailyEnabled, isFalse);
    expect(p.dailyMinutes, 8 * 60 + 30);
    expect(p.weeklyDay, DateTime.monday);
    expect(p.fdLeadDays, 14);
    expect(p.duesLeadDays, 0);
    expect(p.dueMinutes, 10 * 60);
    expect(p.quietEnabled, isFalse);
    expect(p.quietStartMinutes, 23 * 60);
    expect(p.quietEndMinutes, 6 * 60 + 15);
  });

  test('stored values that make no sense fall back to the defaults', () async {
    SharedPreferences.setMockInitialValues({
      PreferenceKeys.notifDailyMinutes: 5000,
      PreferenceKeys.notifWeeklyDay: 3,
      PreferenceKeys.notifFdLeadDays: 5,
      PreferenceKeys.notifDuesLeadDays: -1,
    });
    final p = await NotificationPrefs.load();
    expect(p.dailyMinutes, 20 * 60);
    expect(p.weeklyDay, DateTime.sunday);
    expect(p.fdLeadDays, 3);
    expect(p.duesLeadDays, 1);
  });

  test('anyEnabled follows the five switches', () {
    const off = NotificationPrefs(
      dailyEnabled: false,
      budgetEnabled: false,
      weeklyEnabled: false,
      fdEnabled: false,
      duesEnabled: false,
    );
    expect(off.anyEnabled, isFalse);
    expect(off.copyWith(fdEnabled: true).anyEnabled, isTrue);
  });

  test('times read as a clock', () {
    expect(NotificationPrefs.formatMinutes(0), '12:00 AM');
    expect(NotificationPrefs.formatMinutes(9 * 60 + 5), '9:05 AM');
    expect(NotificationPrefs.formatMinutes(12 * 60), '12:00 PM');
    expect(NotificationPrefs.formatMinutes(20 * 60), '8:00 PM');
  });
}
