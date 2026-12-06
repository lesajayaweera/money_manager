import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/investment_model.dart';
import 'package:money_manager/models/lend_borrow_model.dart';
import 'package:money_manager/models/notification_prefs.dart';
import 'package:money_manager/models/transaction_model.dart';
import 'package:money_manager/services/notification_planner.dart';

// Sunday 6 December 2026, mid afternoon.
final _now = DateTime(2026, 12, 6, 15, 0);

String _money(double v) => 'Rs. ${v.round()}';

PlanInput _input({
  DateTime? now,
  NotificationPrefs prefs = const NotificationPrefs(),
  DateTime? lastLogDate,
  WeeklyStats? weekStats,
  BudgetStatus? budget,
  DateTime? lastBudgetPaceAt,
  List<Investment> investments = const [],
  List<LendBorrowModel> lendBorrows = const [],
}) =>
    PlanInput(
      now: now ?? _now,
      prefs: prefs,
      money: _money,
      lastLogDate: lastLogDate,
      weekStats: weekStats,
      budget: budget,
      lastBudgetPaceAt: lastBudgetPaceAt,
      investments: investments,
      lendBorrows: lendBorrows,
    );

NotificationPrefs _only({
  bool daily = false,
  bool budget = false,
  bool weekly = false,
  bool fd = false,
  bool dues = false,
  NotificationPrefs base = const NotificationPrefs(),
}) =>
    base.copyWith(
      dailyEnabled: daily,
      budgetEnabled: budget,
      weeklyEnabled: weekly,
      fdEnabled: fd,
      duesEnabled: dues,
    );

Investment _fd({
  int id = 7,
  String name = 'Sample Bank',
  required DateTime maturity,
  InvestmentType type = InvestmentType.fixedDeposit,
}) =>
    Investment(
      id: id,
      type: type,
      name: name,
      quantity: 1,
      buyPrice: 100000,
      interestRate: 10,
      startDate: DateTime(2026, 6, 20),
      maturityDate: maturity,
      createdAt: DateTime(2026, 6, 20),
    );

LendBorrowModel _loan({
  int id = 3,
  LendBorrowType type = LendBorrowType.lent,
  String person = 'Nimal',
  double amount = 5000,
  double paid = 0,
  required DateTime due,
  LendBorrowStatus status = LendBorrowStatus.pending,
}) =>
    LendBorrowModel(
      id: id,
      type: type,
      personName: person,
      amount: amount,
      date: DateTime(2026, 11, 1),
      dueDate: due,
      status: status,
      createdAt: DateTime(2026, 11, 1),
      accumulatedAmount: paid,
    );

void main() {
  group('quiet hours', () {
    const p = NotificationPrefs(); // 10 PM to 7 AM
    test('an overnight window covers late evening and early morning', () {
      expect(NotificationPlanner.isQuiet(DateTime(2026, 12, 6, 23), p), isTrue);
      expect(NotificationPlanner.isQuiet(DateTime(2026, 12, 6, 22), p), isTrue);
      expect(
          NotificationPlanner.isQuiet(DateTime(2026, 12, 7, 6, 59), p), isTrue);
      expect(NotificationPlanner.isQuiet(DateTime(2026, 12, 7, 7), p), isFalse);
      expect(
          NotificationPlanner.isQuiet(DateTime(2026, 12, 6, 21, 59), p), isFalse);
    });

    test('a time before midnight waits for tomorrow morning', () {
      expect(NotificationPlanner.applyQuietHours(DateTime(2026, 12, 6, 23, 30), p),
          DateTime(2026, 12, 7, 7));
    });

    test('a time after midnight waits for the same morning', () {
      expect(NotificationPlanner.applyQuietHours(DateTime(2026, 12, 7, 3), p),
          DateTime(2026, 12, 7, 7));
    });

    test('a time outside the window is left alone', () {
      final t = DateTime(2026, 12, 6, 20);
      expect(NotificationPlanner.applyQuietHours(t, p), t);
    });

    test('a same-day window ends the same day', () {
      final day = p.copyWith(
          quietStartMinutes: 13 * 60, quietEndMinutes: 15 * 60);
      expect(NotificationPlanner.applyQuietHours(DateTime(2026, 12, 6, 14), day),
          DateTime(2026, 12, 6, 15));
      expect(NotificationPlanner.isQuiet(DateTime(2026, 12, 6, 15), day), isFalse);
    });

    test('turned off, or with equal start and end, nothing is quiet', () {
      final t = DateTime(2026, 12, 6, 23);
      expect(NotificationPlanner.isQuiet(t, p.copyWith(quietEnabled: false)),
          isFalse);
      expect(
          NotificationPlanner.isQuiet(
              t, p.copyWith(quietStartMinutes: 0, quietEndMinutes: 0)),
          isFalse);
    });
  });

  group('daily reminder', () {
    test('plans today and the next 13 days when today is not logged yet', () {
      final plan = NotificationPlanner.plan(_input(prefs: _only(daily: true)));
      expect(plan.length, NotificationPlanner.dailyHorizonDays);
      expect(plan.first.at, DateTime(2026, 12, 6, 20));
      expect(plan.last.at, DateTime(2026, 12, 19, 20));
      expect(plan.every((n) => n.kind == NotificationKind.daily), isTrue);
      expect(plan.every((n) => n.payload == 'daily'), isTrue);
    });

    test('skips today once something has been logged today', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(daily: true),
        lastLogDate: DateTime(2026, 12, 6, 9),
      ));
      expect(plan.first.at, DateTime(2026, 12, 7, 20));
      expect(plan.length, NotificationPlanner.dailyHorizonDays - 1);
    });

    test('skips today when the reminder time has already passed', () {
      final plan = NotificationPlanner.plan(
          _input(now: DateTime(2026, 12, 6, 21), prefs: _only(daily: true)));
      expect(plan.first.at, DateTime(2026, 12, 7, 20));
    });

    test('a reminder time inside quiet hours arrives when they end', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(daily: true).copyWith(dailyMinutes: 23 * 60),
      ));
      expect(plan.first.at, DateTime(2026, 12, 7, 7));
      // One per day, no two on the same day.
      final days = plan.map((n) => n.at.day).toSet();
      expect(days.length, plan.length);
    });

    test('after a few quiet days the wording says how long it has been', () {
      final (title, body) =
          NotificationPlanner.dailyCopy(DateTime(2026, 12, 10), DateTime(2026, 12, 6));
      expect(title, 'Pick up where you left off');
      expect(body, contains('4 days ago'));
    });

    test('with a recent entry the wording is the plain daily nudge', () {
      final (title, _) =
          NotificationPlanner.dailyCopy(DateTime(2026, 12, 8), DateTime(2026, 12, 7));
      expect(title, isNot('Pick up where you left off'));
    });

    test('off means nothing is planned', () {
      expect(NotificationPlanner.plan(_input(prefs: _only())), isEmpty);
    });
  });

  group('weekly summary', () {
    test('finds the next three Sundays, skipping one whose time has passed', () {
      final times = NotificationPlanner.nextWeekdays(
          DateTime(2026, 12, 6, 19), DateTime.sunday, 18 * 60, 3);
      expect(times, [
        DateTime(2026, 12, 13, 18),
        DateTime(2026, 12, 20, 18),
        DateTime(2026, 12, 27, 18),
      ]);
    });

    test('today counts when the time is still ahead', () {
      final times = NotificationPlanner.nextWeekdays(
          _now, DateTime.sunday, 18 * 60, 3);
      expect(times.first, DateTime(2026, 12, 6, 18));
      expect(times.length, 3);
    });

    test('Monday summaries land on Mondays', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(weekly: true).copyWith(weeklyDay: DateTime.monday),
      ));
      expect(plan.map((n) => n.at.weekday).toSet(), {DateTime.monday});
      expect(plan.first.at, DateTime(2026, 12, 7, 18));
    });

    test('the first summary quotes the week, later ones stay general', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(weekly: true),
        weekStats: const WeeklyStats(
            spent: 12300, entries: 18, topCategory: 'Food'),
      ));
      expect(plan.length, NotificationPlanner.weeklyCount);
      expect(plan.first.body,
          'You spent Rs. 12300 across 18 entries this week. Most of it went to Food.');
      expect(plan[1].body, isNot(contains('Rs.')));
      expect(plan.every((n) => n.payload == 'weekly'), isTrue);
    });

    test('a Monday summary talks about last week', () {
      final (_, body) = NotificationPlanner.weeklyCopy(
        stats: const WeeklyStats(spent: 500, entries: 1),
        lastWeek: true,
        money: _money,
      );
      expect(body, 'You spent Rs. 500 across 1 entry last week.');
    });

    test('an empty week is described without blame', () {
      final (_, body) = NotificationPlanner.weeklyCopy(
        stats: const WeeklyStats(spent: 0, entries: 0),
        lastWeek: false,
        money: _money,
      );
      expect(body, startsWith('Nothing logged this week so far.'));
    });

    test('weekly stats count spending only', () {
      TransactionModel tx(double a, String c,
              {TransactionType type = TransactionType.expense, int? lb}) =>
          TransactionModel(
            title: 't',
            amount: a,
            type: type,
            category: c,
            date: DateTime(2026, 12, 3),
            lendBorrowId: lb,
          );
      final stats = WeeklyStats.fromTransactions([
        tx(100, 'Food'),
        tx(300, 'Transport'),
        tx(50, 'Food'),
        tx(9000, 'Salary', type: TransactionType.income),
        tx(2000, 'Lent'),
        tx(700, 'Food', lb: 4),
      ]);
      expect(stats.spent, 450);
      expect(stats.entries, 3);
      expect(stats.topCategory, 'Transport');
    });
  });

  group('budget pace', () {
    final mid = DateTime(2026, 12, 16, 12); // day 16 of 31
    const total = 30000.0;
    const alert = 24000.0;

    List<PlannedNotification> run(double spent,
        {DateTime? now, DateTime? last, bool enabled = true}) {
      return NotificationPlanner.plan(_input(
        now: now ?? mid,
        prefs: _only(budget: enabled),
        budget: BudgetStatus(total: total, spent: spent, alertAmount: alert),
        lastBudgetPaceAt: last,
      ));
    }

    test('stays quiet when spending is on pace', () {
      expect(run(15000), isEmpty);
    });

    test('speaks up tomorrow evening when the pace runs past the budget', () {
      final plan = run(18000);
      expect(plan, hasLength(1));
      expect(plan.first.kind, NotificationKind.budget);
      expect(plan.first.at, DateTime(2026, 12, 17, 20));
      expect(plan.first.body, contains('116%'));
      expect(plan.first.body, contains('Rs. 12000 is left for the next 15 days'));
      expect(plan.first.payload, 'budget');
    });

    test('leaves the alert point to the immediate alert', () {
      expect(run(25000), isEmpty);
    });

    test('waits until some of the month has gone', () {
      expect(run(29000, now: DateTime(2026, 12, 3, 12)), isEmpty);
    });

    test('does not plan across the end of the month', () {
      expect(run(23000, now: DateTime(2026, 12, 31, 12)), isEmpty);
    });

    test('at most once a week', () {
      expect(run(18000, last: DateTime(2026, 12, 12, 20)), isEmpty);
      expect(run(18000, last: DateTime(2026, 12, 5, 20)), hasLength(1));
    });

    test('a notice already waiting keeps its day', () {
      final plan = run(18000, last: DateTime(2026, 12, 19, 20));
      expect(plan.single.at, DateTime(2026, 12, 19, 20));
    });

    test('off means off', () {
      expect(run(18000, enabled: false), isEmpty);
    });
  });

  group('fixed deposit maturity', () {
    test('reminds before and on the day, with the expected payout', () {
      final deposit = _fd(maturity: DateTime(2026, 12, 20));
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(fd: true),
        investments: [deposit],
      ));
      expect(plan.map((n) => n.at), [
        DateTime(2026, 12, 17, 9),
        DateTime(2026, 12, 20, 9),
      ]);
      expect(plan.first.title, 'Sample Bank deposit matures in 3 days');
      expect(plan.last.title, 'Sample Bank deposit matures today');
      expect(plan.first.body,
          contains('Expected payout Rs. ${deposit.maturityValue!.round()}'));
      expect(plan.first.body, contains('20 Dec'));
      expect(plan.every((n) => n.payload == 'fd|7'), isTrue);
    });

    test('a one day lead says tomorrow', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(fd: true).copyWith(fdLeadDays: 1),
        investments: [_fd(maturity: DateTime(2026, 12, 20))],
      ));
      expect(plan.first.title, 'Sample Bank deposit matures tomorrow');
    });

    test('a reminder date already gone is dropped, the day itself stays', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(fd: true),
        investments: [_fd(maturity: DateTime(2026, 12, 8))],
      ));
      expect(plan.single.at, DateTime(2026, 12, 8, 9));
    });

    test('a matured deposit and other holdings are ignored', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(fd: true),
        investments: [
          _fd(maturity: DateTime(2026, 11, 30)),
          _fd(id: 8, maturity: DateTime(2026, 12, 20), type: InvestmentType.gold),
        ],
      ));
      expect(plan, isEmpty);
    });

    test('a morning time inside quiet hours is moved to their end', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(fd: true).copyWith(dueMinutes: 6 * 60),
        investments: [_fd(maturity: DateTime(2026, 12, 20))],
      ));
      expect(plan.last.at, DateTime(2026, 12, 20, 7));
    });
  });

  group('lend and borrow due dates', () {
    test('a lend reminds before, on the day and once after', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(dues: true),
        lendBorrows: [_loan(paid: 1000, due: DateTime(2026, 12, 10))],
      ));
      expect(plan.map((n) => n.at), [
        DateTime(2026, 12, 9, 9),
        DateTime(2026, 12, 10, 9),
        DateTime(2026, 12, 11, 9),
      ]);
      // Only what is still owed is mentioned.
      expect(plan.first.body, contains('Rs. 4000'));
      expect(plan.first.body, contains('Nimal is due to pay you back'));
      expect(plan.first.body, contains('10 Dec'));
      expect(plan.last.title, 'Nimal has not paid back yet');
      expect(plan.every((n) => n.payload == 'due|3'), isTrue);
    });

    test('a borrow words it as a repayment', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(dues: true),
        lendBorrows: [
          _loan(type: LendBorrowType.borrowed, due: DateTime(2026, 12, 10))
        ],
      ));
      expect(plan.first.body,
          'Your repayment of Rs. 5000 to Nimal is due on 10 Dec.');
      expect(plan[1].title, 'Repayment is due today');
    });

    test('lead of zero keeps only the day itself and the follow up', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(dues: true).copyWith(duesLeadDays: 0),
        lendBorrows: [_loan(due: DateTime(2026, 12, 10))],
      ));
      expect(plan.map((n) => n.at),
          [DateTime(2026, 12, 10, 9), DateTime(2026, 12, 11, 9)]);
    });

    test('settled entries are left out', () {
      final plan = NotificationPlanner.plan(_input(
        prefs: _only(dues: true),
        lendBorrows: [
          _loan(due: DateTime(2026, 12, 10), status: LendBorrowStatus.paid),
          _loan(id: 4, due: DateTime(2026, 12, 10), paid: 5000),
        ],
      ));
      expect(plan, isEmpty);
    });
  });

  group('whole plan', () {
    final everything = NotificationPlanner.plan(_input(
      prefs: const NotificationPrefs(),
      lastLogDate: DateTime(2026, 11, 20),
      weekStats:
          const WeeklyStats(spent: 8000, entries: 5, topCategory: 'Food'),
      budget: const BudgetStatus(
          total: 30000, spent: 14000, alertAmount: 24000),
      investments: [_fd(maturity: DateTime(2026, 12, 20))],
      lendBorrows: [
        _loan(due: DateTime(2026, 12, 10)),
        _loan(id: 5, type: LendBorrowType.borrowed, due: DateTime(2026, 12, 12)),
      ],
    ));

    test('is in time order with unique ids, all still ahead', () {
      for (var i = 1; i < everything.length; i++) {
        expect(everything[i].at.isBefore(everything[i - 1].at), isFalse);
      }
      expect(everything.map((n) => n.id).toSet().length, everything.length);
      expect(everything.every((n) => n.at.isAfter(_now)), isTrue);
    });

    test('nothing lands inside quiet hours', () {
      const p = NotificationPrefs();
      expect(everything.any((n) => NotificationPlanner.isQuiet(n.at, p)), isFalse);
    });

    test('copy is calm: no exclamation marks and no blame', () {
      for (final n in everything) {
        final text = '${n.title} ${n.body}';
        expect(text, isNot(contains('!')), reason: text);
        expect(text, isNot(matches(RegExp(r'forgot|forget|missed|behind|failed|lazy', caseSensitive: false))),
            reason: text);
      }
    });
  });

  group('tap payloads', () {
    test('round trip for every kind', () {
      for (final kind in NotificationKind.values) {
        final t = NotificationTarget.parse(NotificationTarget.payload(kind, 12));
        expect(t?.kind, kind);
        expect(t?.id, 12);
        final bare = NotificationTarget.parse(NotificationTarget.payload(kind));
        expect(bare?.kind, kind);
        expect(bare?.id, isNull);
      }
    });

    test('unknown or empty payloads open nothing', () {
      expect(NotificationTarget.parse(null), isNull);
      expect(NotificationTarget.parse(''), isNull);
      expect(NotificationTarget.parse('mystery|3'), isNull);
    });
  });
}
