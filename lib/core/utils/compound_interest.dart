/// How often earned interest is added to the balance.
enum Compounding { monthly, yearly }

/// The position at the end of one month.
class CompoundPoint {
  /// Months since the start (0 is the starting amount).
  final int month;

  /// Money put in so far: the starting amount plus every monthly deposit.
  final double invested;

  /// Everything the pot is worth now. With yearly compounding this includes
  /// interest earned so far this year that has not been added yet.
  final double balance;

  const CompoundPoint({
    required this.month,
    required this.invested,
    required this.balance,
  });

  double get interest => balance - invested;
}

class CompoundResult {
  final List<CompoundPoint> points;
  const CompoundResult(this.points);

  CompoundPoint get last => points.last;
  double get balance => last.balance;
  double get invested => last.invested;
  double get interest => last.interest;

  /// Whole years covered (the last month, rounded down).
  int get years => last.month ~/ 12;

  /// The point at the end of [year]; year 0 is the start.
  CompoundPoint atYear(int year) => points[year * 12];
}

/// Grows [principal] with [monthly] added at the end of every month.
///
/// * [annualRatePercent] is the yearly rate, e.g. 12 for 12%.
/// * Monthly compounding earns a twelfth of the rate each month on the whole
///   balance.
/// * Yearly compounding adds the interest once, at the end of each year. A
///   deposit made part-way through a year earns simple interest for the
///   months it has been in, and that is added with the rest at year end.
///
/// Returns one point per month, starting with month 0, so a chart can be
/// drawn smoothly and any year can be read straight off.
CompoundResult computeCompound({
  required double principal,
  required double monthly,
  required double annualRatePercent,
  required int years,
  Compounding compounding = Compounding.monthly,
}) {
  assert(principal >= 0 && monthly >= 0 && annualRatePercent >= 0);
  final safeYears = years < 0 ? 0 : years;
  final rate = annualRatePercent / 100;
  final points = <CompoundPoint>[
    CompoundPoint(month: 0, invested: principal, balance: principal),
  ];

  if (compounding == Compounding.monthly) {
    final monthlyRate = rate / 12;
    var balance = principal;
    for (var m = 1; m <= safeYears * 12; m++) {
      balance = balance * (1 + monthlyRate) + monthly;
      points.add(CompoundPoint(
        month: m,
        invested: principal + monthly * m,
        balance: balance,
      ));
    }
  } else {
    // Balance as of the last year end, and the simple interest earned since.
    var yearStart = principal;
    var accrued = 0.0;
    var depositsThisYear = 0.0;
    for (var m = 1; m <= safeYears * 12; m++) {
      final inYear = ((m - 1) % 12) + 1; // 1..12
      // Interest this month on the year-start balance and on each deposit
      // already in. Deposits land at the end of a month, so this month's does
      // not earn until the next one.
      accrued += (yearStart + depositsThisYear) * rate / 12;
      depositsThisYear += monthly;
      if (inYear == 12) {
        yearStart = yearStart + depositsThisYear + accrued;
        accrued = 0;
        depositsThisYear = 0;
        points.add(CompoundPoint(
          month: m,
          invested: principal + monthly * m,
          balance: yearStart,
        ));
      } else {
        points.add(CompoundPoint(
          month: m,
          invested: principal + monthly * m,
          balance: yearStart + depositsThisYear + accrued,
        ));
      }
    }
  }
  return CompoundResult(points);
}
