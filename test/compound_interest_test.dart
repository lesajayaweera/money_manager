import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/utils/compound_interest.dart';

void main() {
  test('monthly compounding matches the closed-form answer', () {
    final r = computeCompound(
      principal: 100000,
      monthly: 10000,
      annualRatePercent: 12,
      years: 10,
    );
    // 100,000 at 1% a month for 120 months, plus 10,000 at the end of each.
    expect(r.invested, 1300000);
    expect(r.balance.round(), 2630426);
    expect(r.interest.round(), 1330426);
    expect(r.points.length, 121);
    expect(r.years, 10);
  });

  test('yearly compounding on a lump sum is the classic formula', () {
    final r = computeCompound(
      principal: 100000,
      monthly: 0,
      annualRatePercent: 10,
      years: 3,
      compounding: Compounding.yearly,
    );
    expect(r.balance, closeTo(133100, 0.001));
    expect(r.atYear(1).balance, closeTo(110000, 0.001));
    expect(r.atYear(2).balance, closeTo(121000, 0.001));
  });

  test('yearly compounding gives simple interest on part-year deposits', () {
    final r = computeCompound(
      principal: 0,
      monthly: 1200,
      annualRatePercent: 12,
      years: 1,
      compounding: Compounding.yearly,
    );
    // Deposit k (end of month k) earns 1% a month for the 12 - k months left.
    // 1200 * (11 + 10 + ... + 0) / 100 = 1200 * 66 / 100 = 792.
    expect(r.invested, 14400);
    expect(r.interest, closeTo(792, 0.001));
  });

  test('a bigger compounding gap never pays more than monthly', () {
    final monthly = computeCompound(
      principal: 50000,
      monthly: 5000,
      annualRatePercent: 9,
      years: 15,
    );
    final yearly = computeCompound(
      principal: 50000,
      monthly: 5000,
      annualRatePercent: 9,
      years: 15,
      compounding: Compounding.yearly,
    );
    expect(monthly.balance, greaterThan(yearly.balance));
    expect(monthly.invested, yearly.invested);
  });

  test('no return means the balance is just what was put in', () {
    for (final c in Compounding.values) {
      final r = computeCompound(
        principal: 20000,
        monthly: 1000,
        annualRatePercent: 0,
        years: 5,
        compounding: c,
      );
      expect(r.balance, r.invested);
      expect(r.interest, 0);
    }
  });

  test('zero years is just the starting amount', () {
    final r = computeCompound(
      principal: 5000,
      monthly: 100,
      annualRatePercent: 8,
      years: 0,
    );
    expect(r.points.length, 1);
    expect(r.balance, 5000);
  });

  test('the balance never goes down month to month', () {
    final r = computeCompound(
      principal: 1000,
      monthly: 0,
      annualRatePercent: 7,
      years: 6,
      compounding: Compounding.yearly,
    );
    for (var i = 1; i < r.points.length; i++) {
      expect(r.points[i].balance, greaterThanOrEqualTo(r.points[i - 1].balance));
    }
  });
}
