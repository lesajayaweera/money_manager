import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/constants/preference_keys.dart';
import '../core/utils/currency_formatter.dart';
import '../models/investment_model.dart';
import '../models/lend_borrow_model.dart';
import '../models/notification_prefs.dart';
import 'database_service.dart';
import 'notification_planner.dart';

/// Lets code outside the widget tree (a tapped notification) open a screen.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// Local reminders: no server, nothing leaves the phone. Plans what should be
/// delivered with [NotificationPlanner] and hands it to Android's alarm
/// manager through flutter_local_notifications.
///
/// Every method is safe to call when the plugin is missing (tests, other
/// platforms): they do nothing instead of throwing.
class NotificationService {
  NotificationService._();

  /// For tests that stand in for the plugin by overriding the public methods.
  @visibleForTesting
  NotificationService.forTesting();

  static final NotificationService instance = NotificationService._();

  /// SettingsProvider's key for the currency symbol, read so reminders speak
  /// in the user's currency.
  static const String _currencyKey = 'currency_symbol';

  static const int _testId = 3999;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;
  Future<void> _queue = Future.value();
  String? _pendingPayload;

  bool get isReady => _ready;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  // ─── Start-up ──────────────────────────────────────────────────────────────

  /// Sets up channels and the time zone, and remembers the notification that
  /// launched the app, if one did. Never throws.
  Future<void> init() async {
    if (_ready || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      tzdata.initializeTimeZones();
      try {
        final zone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zone.identifier));
      } catch (_) {
        // Reminders are scheduled as exact instants, so a wrong zone name
        // here does not move them.
      }

      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_reminder'),
        ),
        onDidReceiveNotificationResponse: (r) => _onTap(r.payload),
      );

      final android = _android;
      for (final c in _channels) {
        await android?.createNotificationChannel(c);
      }

      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _pendingPayload = launch!.notificationResponse?.payload;
      }
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  static const List<AndroidNotificationChannel> _channels = [
    AndroidNotificationChannel(
      'reminders',
      'Daily reminder',
      description: 'A nudge to log the day\'s spending.',
    ),
    AndroidNotificationChannel(
      'budget',
      'Budget alerts',
      description: 'When spending is close to or past your budget.',
      importance: Importance.high,
    ),
    AndroidNotificationChannel(
      'summary',
      'Weekly summary',
      description: 'A short look back at your week.',
      importance: Importance.low,
    ),
    AndroidNotificationChannel(
      'dues',
      'Due dates',
      description: 'Fixed deposit maturity and lend or borrow due dates.',
      importance: Importance.high,
    ),
  ];

  // ─── Permission ────────────────────────────────────────────────────────────

  Future<bool> isPermitted() async {
    if (!_ready) return false;
    try {
      return await _android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows the Android 13+ permission dialog (nothing to ask on older
  /// versions) and returns whether notifications are now allowed.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      return await _android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openSystemSettings() async {
    if (!_ready) return;
    try {
      await _plugin.openAppNotificationSettings();
    } catch (_) {}
  }

  // ─── Planning and scheduling ───────────────────────────────────────────────

  /// Replaces every pending reminder with a fresh plan from the saved choices
  /// and current data. Calls queue up so two never interleave.
  Future<void> replan() {
    _queue = _queue.then((_) => _replan()).catchError((Object e) {
      debugPrint('Reminder planning failed: $e');
    });
    return _queue;
  }

  Future<void> _replan() async {
    if (!_ready) return;
    final prefs = await NotificationPrefs.load();
    // A budget alert waiting for quiet hours to end is not part of the plan.
    final waiting = (await _plugin.pendingNotificationRequests())
        .where((p) => p.id == NotificationPlanner.budgetAlertId)
        .firstOrNull;
    await _plugin.cancelAllPendingNotifications();
    if (!prefs.anyEnabled || !await isPermitted()) return;
    if (waiting != null && prefs.budgetEnabled) {
      await _restoreBudgetAlert(waiting, prefs);
    }

    final sp = await SharedPreferences.getInstance();
    final symbol = sp.getString(_currencyKey) ?? 'Rs.';
    final input = await _gather(
      now: DateTime.now(),
      prefs: prefs,
      sp: sp,
      money: (v) => CurrencyFormatter.format(v, symbol: symbol),
    );
    final plan = NotificationPlanner.plan(input);

    for (final n in plan) {
      try {
        await _plugin.zonedSchedule(
          id: n.id,
          title: n.title,
          body: n.body,
          scheduledDate: tz.TZDateTime.from(n.at, tz.local),
          notificationDetails: _details(n.kind, n.body),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: n.payload,
        );
      } catch (e) {
        debugPrint('Could not schedule ${n.id}: $e');
      }
    }

    // Remember when the spending-pace notice is due so it is not repeated.
    final pace =
        plan.where((n) => n.kind == NotificationKind.budget).firstOrNull;
    if (pace != null) {
      await sp.setString(
          PreferenceKeys.notifLastBudgetPaceAt, pace.at.toIso8601String());
    } else {
      final last = DateTime.tryParse(
          sp.getString(PreferenceKeys.notifLastBudgetPaceAt) ?? '');
      if (last != null && last.isAfter(DateTime.now())) {
        await sp.remove(PreferenceKeys.notifLastBudgetPaceAt);
      }
    }
  }

  Future<void> _restoreBudgetAlert(
      PendingNotificationRequest alert, NotificationPrefs prefs) async {
    try {
      final now = DateTime.now();
      // Nothing to warn about once the budget is gone.
      if (await DatabaseService.instance
              .getEffectiveBudget(now.year, now.month) ==
          null) {
        return;
      }
      var when = NotificationPlanner.applyQuietHours(now, prefs);
      if (!when.isAfter(now)) when = now.add(const Duration(minutes: 1));
      await _plugin.zonedSchedule(
        id: alert.id,
        title: alert.title,
        body: alert.body,
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: _details(NotificationKind.budget, alert.body ?? ''),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: alert.payload,
      );
    } catch (e) {
      debugPrint('Could not keep the budget alert: $e');
    }
  }

  Future<PlanInput> _gather({
    required DateTime now,
    required NotificationPrefs prefs,
    required SharedPreferences sp,
    required String Function(double) money,
  }) async {
    final db = DatabaseService.instance;

    DateTime? lastLog;
    try {
      final recent = await db.getRecentTransactions(limit: 1);
      if (recent.isNotEmpty) lastLog = recent.first.date;
    } catch (_) {}

    WeeklyStats? week;
    if (prefs.weeklyEnabled) {
      try {
        final first = NotificationPlanner.nextWeekdays(
                now, prefs.weeklyDay, prefs.weeklyMinutes, 1)
            .firstOrNull;
        if (first != null) {
          final day = NotificationPlanner.dateOnly(first);
          // A Sunday summary covers the week ending that day; a Monday one
          // covers the week that has just ended.
          final end = prefs.weeklyDay == DateTime.monday
              ? DateTime(day.year, day.month, day.day - 1, 23, 59, 59)
              : DateTime(day.year, day.month, day.day, 23, 59, 59);
          final start = DateTime(end.year, end.month, end.day - 6);
          week = WeeklyStats.fromTransactions(
              await db.getTransactionsByDateRange(start, end));
        }
      } catch (_) {}
    }

    BudgetStatus? budget;
    if (prefs.budgetEnabled) {
      try {
        final b = await db.getEffectiveBudget(now.year, now.month);
        if (b != null && b.totalAmount > 0) {
          budget = BudgetStatus(
            total: b.totalAmount,
            spent: await db.getBudgetSpending(now.year, now.month),
            alertAmount: b.alertAmount,
          );
        }
      } catch (_) {}
    }

    var investments = const <Investment>[];
    var lendBorrows = const <LendBorrowModel>[];
    try {
      if (prefs.fdEnabled) investments = await db.getAllInvestments();
      if (prefs.duesEnabled) lendBorrows = await db.getAllLendBorrow();
    } catch (_) {}

    return PlanInput(
      now: now,
      prefs: prefs,
      money: money,
      lastLogDate: lastLog,
      weekStats: week,
      budget: budget,
      lastBudgetPaceAt: DateTime.tryParse(
          sp.getString(PreferenceKeys.notifLastBudgetPaceAt) ?? ''),
      investments: investments,
      lendBorrows: lendBorrows,
    );
  }

  NotificationDetails _details(NotificationKind kind, String body) {
    final channel = _channels.firstWhere((c) => c.id == kind.channelId);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        icon: 'ic_stat_reminder',
        importance: channel.importance,
        priority: channel.importance == Importance.high
            ? Priority.high
            : Priority.defaultPriority,
        styleInformation: BigTextStyleInformation(body),
      ),
    );
  }

  // ─── Immediate notifications ───────────────────────────────────────────────

  /// Tells the user their budget is nearly used or exceeded, when the app is
  /// not on screen (on screen, the snack bar already says it). During quiet
  /// hours it waits until they end.
  Future<void> showBudgetAlert({
    required bool over,
    required String body,
  }) async {
    if (!_ready) return;
    try {
      final prefs = await NotificationPrefs.load();
      if (!prefs.budgetEnabled || !await isPermitted()) return;
      final foreground = WidgetsBinding.instance.lifecycleState ==
          AppLifecycleState.resumed;
      if (foreground) return;

      final title = NotificationPlanner.budgetAlertTitle(over: over);
      final payload = NotificationTarget.payload(NotificationKind.budget);
      final now = DateTime.now();
      final when = NotificationPlanner.applyQuietHours(now, prefs);
      if (when.isAfter(now)) {
        await _plugin.zonedSchedule(
          id: NotificationPlanner.budgetAlertId,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(when, tz.local),
          notificationDetails: _details(NotificationKind.budget, body),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      } else {
        await _plugin.show(
          id: NotificationPlanner.budgetAlertId,
          title: title,
          body: body,
          notificationDetails: _details(NotificationKind.budget, body),
          payload: payload,
        );
      }
    } catch (e) {
      debugPrint('Budget notification failed: $e');
    }
  }

  /// Shows a sample reminder now, so the user can see what they look like.
  Future<void> showTest() async {
    if (!_ready) return;
    const body = 'Reminders from Moneygrow will look like this.';
    try {
      await _plugin.show(
        id: _testId,
        title: 'Test reminder',
        body: body,
        notificationDetails: _details(NotificationKind.daily, body),
        payload: NotificationTarget.payload(NotificationKind.daily),
      );
    } catch (_) {}
  }

  // ─── Taps ──────────────────────────────────────────────────────────────────

  void _onTap(String? payload) {
    _pendingPayload = payload;
    unawaited(openPending());
  }

  /// Opens the screen for the notification that was tapped, once the app's
  /// screens are up. Called on tap and again when the main screen first shows.
  Future<void> openPending() async {
    final target = NotificationTarget.parse(_pendingPayload);
    if (target == null) {
      _pendingPayload = null;
      return;
    }
    if (rootNavigatorKey.currentState == null) return; // not up yet
    _pendingPayload = null;
    final handler = onOpenTarget;
    if (handler != null) await handler(target);
  }

  /// Set by the app to open a screen for a tapped notification; kept as a
  /// hook so this service does not depend on any screen.
  Future<void> Function(NotificationTarget target)? onOpenTarget;

  @visibleForTesting
  void debugSetPendingPayload(String? payload) => _pendingPayload = payload;
}
