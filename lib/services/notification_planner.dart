import 'package:intl/intl.dart';

import '../models/investment_model.dart';
import '../models/lend_borrow_model.dart';
import '../models/notification_prefs.dart';
import '../models/transaction_model.dart';

/// The kinds of reminder the app can send. Each has its own Android channel
/// so the user can also tune it from the system settings.
enum NotificationKind {
  daily('daily', 'reminders'),
  weekly('weekly', 'summary'),
  budget('budget', 'budget'),
  fixedDeposit('fd', 'dues'),
  due('due', 'dues');

  /// First part of the tap payload.
  final String tag;
  final String channelId;
  const NotificationKind(this.tag, this.channelId);
}

/// What tapping a notification should open, read from its payload.
class NotificationTarget {
  final NotificationKind kind;

  /// Investment or lend/borrow id for [NotificationKind.fixedDeposit] and
  /// [NotificationKind.due].
  final int? id;
  const NotificationTarget(this.kind, [this.id]);

  static String payload(NotificationKind kind, [int? id]) =>
      id == null ? kind.tag : '${kind.tag}|$id';

  /// Null for a payload this version does not know.
  static NotificationTarget? parse(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    final parts = payload.split('|');
    for (final kind in NotificationKind.values) {
      if (kind.tag == parts.first) {
        final id = parts.length > 1 ? int.tryParse(parts[1]) : null;
        return NotificationTarget(kind, id);
      }
    }
    return null;
  }
}

/// One notification to hand to the operating system.
class PlannedNotification {
  final int id;
  final NotificationKind kind;
  final DateTime at;
  final String title;
  final String body;
  final String payload;

  const PlannedNotification({
    required this.id,
    required this.kind,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });

  @override
  String toString() => '$kind@$at "$title"';
}

/// Spending for the week a summary covers.
class WeeklyStats {
  final double spent;
  final int entries;
  final String? topCategory;
  const WeeklyStats(
      {required this.spent, required this.entries, this.topCategory});

  /// Spending only: income and money lent or borrowed are not "spent".
  factory WeeklyStats.fromTransactions(List<TransactionModel> transactions) {
    var spent = 0.0;
    var entries = 0;
    final byCategory = <String, double>{};
    for (final t in transactions) {
      if (!t.isExpense ||
          t.lendBorrowId != null ||
          t.category == 'Lent' ||
          t.category == 'Borrowed') {
        continue;
      }
      spent += t.amount;
      entries++;
      byCategory[t.category] = (byCategory[t.category] ?? 0) + t.amount;
    }
    String? top;
    var best = 0.0;
    byCategory.forEach((category, total) {
      if (total > best) {
        best = total;
        top = category;
      }
    });
    return WeeklyStats(spent: spent, entries: entries, topCategory: top);
  }
}

/// This month's budget and what has been spent against it so far.
class BudgetStatus {
  final double total;
  final double spent;
  final double alertAmount;
  const BudgetStatus(
      {required this.total, required this.spent, required this.alertAmount});
}

/// Everything the planner needs. All plain data, so the plan can be tested
/// without a phone, a database or the notification plugin.
class PlanInput {
  final DateTime now;
  final NotificationPrefs prefs;

  /// The latest day the user logged anything; null if they never have.
  final DateTime? lastLogDate;

  /// Spending for the week of the first summary; later summaries use plain
  /// wording because their week has not happened yet.
  final WeeklyStats? weekStats;
  final BudgetStatus? budget;

  /// When the last spending-pace notice was or will be delivered.
  final DateTime? lastBudgetPaceAt;
  final List<Investment> investments;
  final List<LendBorrowModel> lendBorrows;
  final String Function(double) money;

  const PlanInput({
    required this.now,
    required this.prefs,
    required this.money,
    this.lastLogDate,
    this.weekStats,
    this.budget,
    this.lastBudgetPaceAt,
    this.investments = const [],
    this.lendBorrows = const [],
  });
}

/// Decides which reminders should exist and when, from the user's choices and
/// current data. The result is a rolling window: the service replaces every
/// pending reminder with a fresh plan whenever the app opens or closes, so the
/// wording stays close to the user's real numbers.
class NotificationPlanner {
  NotificationPlanner._();

  /// How many days of daily reminders are scheduled ahead.
  static const int dailyHorizonDays = 14;
  static const int weeklyCount = 3;

  /// Spending is judged against pace only once this much of the month is gone.
  static const int paceMinDay = 5;
  static const Duration paceGap = Duration(days: 7);

  static const int _dailyBase = 1000;
  static const int _weeklyBase = 2000;
  static const int _paceId = 3000;
  static const int _fdBase = 10000;
  static const int _dueBase = 20000;

  /// Id of the immediate budget alert, so a new one replaces the old.
  static const int budgetAlertId = 3001;

  static List<PlannedNotification> plan(PlanInput input) {
    final out = <PlannedNotification>[
      if (input.prefs.dailyEnabled) ..._daily(input),
      if (input.prefs.weeklyEnabled) ..._weekly(input),
      if (input.prefs.budgetEnabled) ..._pace(input),
      if (input.prefs.fdEnabled) ..._fixedDeposits(input),
      if (input.prefs.duesEnabled) ..._dues(input),
    ];
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  // ─── Quiet hours ───────────────────────────────────────────────────────────

  static bool isQuiet(DateTime t, NotificationPrefs p) {
    if (!p.quietEnabled || p.quietStartMinutes == p.quietEndMinutes) {
      return false;
    }
    final m = t.hour * 60 + t.minute;
    final s = p.quietStartMinutes;
    final e = p.quietEndMinutes;
    return s < e ? (m >= s && m < e) : (m >= s || m < e);
  }

  /// Moves [t] to the end of the quiet hours if it falls inside them.
  static DateTime applyQuietHours(DateTime t, NotificationPrefs p) {
    if (!isQuiet(t, p)) return t;
    final e = p.quietEndMinutes;
    final m = t.hour * 60 + t.minute;
    final endsToday = p.quietStartMinutes < e || m < e;
    final day = endsToday ? t : DateTime(t.year, t.month, t.day + 1);
    return DateTime(day.year, day.month, day.day, e ~/ 60, e % 60);
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Local time [minutes] after midnight on [day]; day arithmetic goes through
  /// the date constructor so daylight saving never shifts the clock time.
  static DateTime atMinutes(DateTime day, int minutes) =>
      DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

  static DateTime _addDays(DateTime d, int n) =>
      DateTime(d.year, d.month, d.day + n);

  static String _short(DateTime d) => DateFormat('d MMM').format(d);

  /// Adds [n] to a plan only when its time is still ahead, after quiet hours.
  static PlannedNotification? _make({
    required int id,
    required NotificationKind kind,
    required DateTime at,
    required String title,
    required String body,
    required PlanInput input,
    int? targetId,
  }) {
    final when = applyQuietHours(at, input.prefs);
    if (!when.isAfter(input.now)) return null;
    return PlannedNotification(
      id: id,
      kind: kind,
      at: when,
      title: title,
      body: body,
      payload: NotificationTarget.payload(kind, targetId),
    );
  }

  // ─── Daily reminder ────────────────────────────────────────────────────────

  static const _dailyVariants = <(String, String)>[
    (
      'Anything to log today?',
      "A quick entry now keeps this month's totals accurate."
    ),
    (
      "A minute for today's spending",
      'Add what you spent today while you still remember it.'
    ),
    (
      'Evening check-in',
      "Log today's spending to keep your budget picture current."
    ),
  ];

  /// Title and body for the reminder on [day], given the last day with an
  /// entry. A gap of a few days gets wording that says so, plainly.
  static (String, String) dailyCopy(DateTime day, DateTime? lastLogDate) {
    if (lastLogDate != null) {
      final gap = dateOnly(day).difference(dateOnly(lastLogDate)).inDays;
      if (gap >= 3) {
        return (
          'Pick up where you left off',
          'Your last entry was $gap days ago. Add what you remember '
              'spending since.'
        );
      }
    }
    return _dailyVariants[day.weekday % _dailyVariants.length];
  }

  static List<PlannedNotification> _daily(PlanInput input) {
    final today = dateOnly(input.now);
    final last = input.lastLogDate == null
        ? null
        : dateOnly(input.lastLogDate!);
    final out = <PlannedNotification>[];
    for (var i = 0; i < dailyHorizonDays; i++) {
      final day = _addDays(today, i);
      // Nothing to remind about on a day that already has an entry.
      if (i == 0 && last != null && !last.isBefore(today)) continue;
      final (title, body) = dailyCopy(day, last);
      final n = _make(
        id: _dailyBase + i,
        kind: NotificationKind.daily,
        at: atMinutes(day, input.prefs.dailyMinutes),
        title: title,
        body: body,
        input: input,
      );
      if (n != null) out.add(n);
    }
    return out;
  }

  // ─── Weekly summary ────────────────────────────────────────────────────────

  /// The next [count] dates of [weekday] on or after today, at [minutes].
  static List<DateTime> nextWeekdays(
      DateTime now, int weekday, int minutes, int count) {
    var day = dateOnly(now);
    while (day.weekday != weekday) {
      day = _addDays(day, 1);
    }
    final out = <DateTime>[];
    for (var i = 0; i < count + 1 && out.length < count; i++) {
      final at = atMinutes(_addDays(day, 7 * i), minutes);
      if (at.isAfter(now)) out.add(at);
    }
    return out;
  }

  static List<PlannedNotification> _weekly(PlanInput input) {
    final p = input.prefs;
    final lastWeek = p.weeklyDay == DateTime.monday;
    final times =
        nextWeekdays(input.now, p.weeklyDay, p.weeklyMinutes, weeklyCount);
    final out = <PlannedNotification>[];
    for (var i = 0; i < times.length; i++) {
      final (title, body) = weeklyCopy(
        stats: i == 0 ? input.weekStats : null,
        lastWeek: lastWeek,
        money: input.money,
      );
      final n = _make(
        id: _weeklyBase + i,
        kind: NotificationKind.weekly,
        at: times[i],
        title: title,
        body: body,
        input: input,
      );
      if (n != null) out.add(n);
    }
    return out;
  }

  static (String, String) weeklyCopy({
    required WeeklyStats? stats,
    required bool lastWeek,
    required String Function(double) money,
  }) {
    final week = lastWeek ? 'last week' : 'this week';
    if (stats == null) {
      return (
        'Your weekly summary',
        'See where $week went in Insights, and add anything that is missing.'
      );
    }
    if (stats.entries == 0) {
      return (
        'Your weekly summary',
        'Nothing logged $week so far. Open Insights to review, or add '
            'anything that is missing.'
      );
    }
    final entries = stats.entries == 1 ? '1 entry' : '${stats.entries} entries';
    final top = stats.topCategory == null
        ? ''
        : ' Most of it went to ${stats.topCategory}.';
    return (
      'Your weekly summary',
      'You spent ${money(stats.spent)} across $entries $week.$top'
    );
  }

  // ─── Budget pace ───────────────────────────────────────────────────────────

  /// A single notice when spending is running ahead of the month's budget but
  /// has not reached its alert point. Reaching the alert point or the limit is
  /// announced at once by `NotificationService.showBudgetAlert`.
  static List<PlannedNotification> _pace(PlanInput input) {
    final budget = input.budget;
    if (budget == null || budget.total <= 0) return const [];
    final now = input.now;
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final tomorrow = _addDays(dateOnly(now), 1);
    if (tomorrow.month != now.month) return const [];
    if (now.day < paceMinDay) return const [];
    if (budget.spent >= budget.alertAmount) return const [];

    final projected = budget.spent / now.day * daysInMonth;
    if (projected <= budget.total) return const [];

    // Once a week at most; a notice already waiting is kept as it is.
    final last = input.lastBudgetPaceAt;
    DateTime day = tomorrow;
    if (last != null) {
      if (last.isAfter(now)) {
        day = dateOnly(last);
      } else if (now.difference(last) < paceGap) {
        return const [];
      }
    }
    if (day.month != now.month) return const [];

    final daysLeft = daysInMonth - day.day + 1;
    final pct = (projected / budget.total * 100).round();
    final n = _make(
      id: _paceId,
      kind: NotificationKind.budget,
      at: atMinutes(day, input.prefs.dailyMinutes),
      title: 'Spending is ahead of your budget',
      body: 'At this pace you would reach about $pct% of your monthly budget '
          'by month end. ${input.money(budget.total - budget.spent)} is left '
          'for the next $daysLeft days.',
      input: input,
    );
    return n == null ? const [] : [n];
  }

  // ─── Fixed deposits ────────────────────────────────────────────────────────

  static List<PlannedNotification> _fixedDeposits(PlanInput input) {
    final p = input.prefs;
    final out = <PlannedNotification>[];
    var seq = 0;
    for (final inv in input.investments) {
      final maturity = inv.maturityDate;
      final id = inv.id;
      if (inv.type != InvestmentType.fixedDeposit ||
          maturity == null ||
          id == null) {
        continue;
      }
      final day = dateOnly(maturity);
      final payout = inv.maturityValue ?? inv.invested;
      final detail = 'Expected payout ${input.money(payout)}.';

      if (p.fdLeadDays > 0) {
        final lead = p.fdLeadDays;
        final n = _make(
          id: _fdBase + seq++,
          kind: NotificationKind.fixedDeposit,
          at: atMinutes(_addDays(day, -lead), p.dueMinutes),
          title: lead == 1
              ? '${inv.name} deposit matures tomorrow'
              : '${inv.name} deposit matures in $lead days',
          body: '$detail It matures on ${_short(day)}. Decide whether to '
              'renew or withdraw.',
          input: input,
          targetId: id,
        );
        if (n != null) out.add(n);
      }
      final n = _make(
        id: _fdBase + seq++,
        kind: NotificationKind.fixedDeposit,
        at: atMinutes(day, p.dueMinutes),
        title: '${inv.name} deposit matures today',
        body: '$detail Decide whether to renew or withdraw.',
        input: input,
        targetId: id,
      );
      if (n != null) out.add(n);
    }
    return out;
  }

  // ─── Lend and borrow due dates ─────────────────────────────────────────────

  static List<PlannedNotification> _dues(PlanInput input) {
    final p = input.prefs;
    final out = <PlannedNotification>[];
    var seq = 0;
    for (final e in input.lendBorrows) {
      final id = e.id;
      final remaining = e.amount - e.accumulatedAmount;
      if (id == null ||
          e.status == LendBorrowStatus.paid ||
          remaining <= 0) {
        continue;
      }
      final day = dateOnly(e.dueDate);
      final amount = input.money(remaining);
      final person = e.personName;
      final owed = e.isLent
          ? '$person is due to pay you back $amount'
          : 'Your repayment of $amount to $person is due';

      void add(DateTime at, String title, String body) {
        final n = _make(
          id: _dueBase + seq++,
          kind: NotificationKind.due,
          at: at,
          title: title,
          body: body,
          input: input,
          targetId: id,
        );
        if (n != null) out.add(n);
      }

      final lead = p.duesLeadDays;
      if (lead > 0) {
        add(
          atMinutes(_addDays(day, -lead), p.dueMinutes),
          e.isLent ? 'Payback from $person is coming up' : 'Repayment is coming up',
          '$owed on ${_short(day)}.',
        );
      }
      add(
        atMinutes(day, p.dueMinutes),
        e.isLent ? 'Payback from $person is due today' : 'Repayment is due today',
        '$owed today.',
      );
      add(
        atMinutes(_addDays(day, 1), p.dueMinutes),
        e.isLent ? '$person has not paid back yet' : 'A repayment is overdue',
        e.isLent
            ? '$amount was due on ${_short(day)}. A short message may be all '
                'it takes.'
            : '$amount to $person was due on ${_short(day)}. You can mark it '
                'paid once it is settled.',
      );
    }
    return out;
  }

  // ─── Immediate budget alert ────────────────────────────────────────────────

  /// Title for a budget alert, from how bad it is.
  static String budgetAlertTitle({required bool over}) =>
      over ? 'Over budget' : 'Budget nearly used';
}
