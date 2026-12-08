import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/preference_keys.dart';
import 'notification_service.dart';

/// Asks for notification permission the first time the main screen opens
/// (after the welcome tour on a new install). Android shows its own dialog on
/// version 13 and later; older versions allow notifications already.
///
/// It asks once. Someone who said no can still turn reminders on from
/// Settings, then Notifications.
class NotificationPermissionPrompt {
  NotificationPermissionPrompt._();

  static Future<void> maybeAsk({NotificationService? service}) async {
    final notifications = service ?? NotificationService.instance;
    if (!notifications.isReady) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(PreferenceKeys.notifPermissionAsked) ?? false) return;

      final allowed = await notifications.isPermitted() ||
          await notifications.requestPermission();
      await prefs.setBool(PreferenceKeys.notifPermissionAsked, true);
      if (allowed) await notifications.replan();
    } catch (_) {
      // Never let a permission question get in the way of opening the app.
    }
  }
}
