import 'package:flutter/foundation.dart';

import '../models/notification_prefs.dart';
import '../services/notification_service.dart';

/// Holds the user's reminder choices for the settings screen. Saving a change
/// also asks for notification permission when something is turned on, and
/// re-plans the reminders.
class NotificationSettingsProvider extends ChangeNotifier {
  NotificationSettingsProvider({NotificationService? service})
      : _service = service ?? NotificationService.instance;

  final NotificationService _service;

  NotificationPrefs _prefs = const NotificationPrefs();
  bool _permitted = false;
  bool _loaded = false;

  NotificationPrefs get prefs => _prefs;

  /// Whether Android currently lets Moneygrow show notifications.
  bool get permitted => _permitted;
  bool get loaded => _loaded;

  /// False where reminders cannot work at all (tests, other platforms).
  bool get supported => _service.isReady;

  Future<void> load() async {
    _prefs = await NotificationPrefs.load();
    _permitted = await _service.isPermitted();
    _loaded = true;
    notifyListeners();
  }

  /// Re-reads the permission, for when the user comes back from the system
  /// settings.
  Future<void> refreshPermission() async {
    final now = await _service.isPermitted();
    if (now != _permitted) {
      _permitted = now;
      notifyListeners();
    }
    if (now) await _service.replan();
  }

  Future<void> update(NotificationPrefs next) async {
    final turnedOn = (next.dailyEnabled && !_prefs.dailyEnabled) ||
        (next.budgetEnabled && !_prefs.budgetEnabled) ||
        (next.weeklyEnabled && !_prefs.weeklyEnabled) ||
        (next.fdEnabled && !_prefs.fdEnabled) ||
        (next.duesEnabled && !_prefs.duesEnabled);
    _prefs = next;
    notifyListeners();
    await next.save();
    if (turnedOn && !_permitted) {
      _permitted = await _service.requestPermission();
      notifyListeners();
    }
    await _service.replan();
  }

  /// Asks for permission; returns whether it was given.
  Future<bool> requestPermission() async {
    _permitted = await _service.requestPermission();
    notifyListeners();
    if (_permitted) await _service.replan();
    return _permitted;
  }

  Future<void> openSystemSettings() => _service.openSystemSettings();

  Future<void> sendTest() => _service.showTest();
}
