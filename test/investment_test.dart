import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/investment_model.dart';
import 'package:money_manager/services/cse_service.dart';

Investment _stock({double? price}) => Investment(
      type: InvestmentType.stock,
      name: 'LOLC Holdings',
      symbol: 'LOLC.N0000',
      quantity: 100,
      buyPrice: 400,
      currentPrice: price,
      startDate: DateTime(2026, 1, 1),
      createdAt: DateTime(2026, 1, 1),
    );

void main() {
  group('Investment', () {
    test('a stock is worth shares times the latest price', () {
      final s = _stock(price: 450);
      final now = DateTime(2026, 6, 1);
      expect(s.invested, 40000);
      expect(s.valueAt(now), 45000);
      expect(s.gainAt(now), 5000);
      expect(s.gainPercentAt(now), closeTo(12.5, 1e-9));
    });

    test('with no price yet it is valued at what was paid', () {
      final s = _stock();
      expect(s.valueAt(DateTime(2026, 6, 1)), 40000);
      expect(s.gainAt(DateTime(2026, 6, 1)), 0);
      expect(s.hasLivePrice, isFalse);
    });

    test('a fixed deposit earns simple interest by the day', () {
      final fd = Investment(
        type: InvestmentType.fixedDeposit,
        name: 'Sample Bank',
        quantity: 1,
        buyPrice: 100000,
        interestRate: 10,
        startDate: DateTime(2026, 1, 1),
        maturityDate: DateTime(2027, 1, 1),
        createdAt: DateTime(2026, 1, 1),
      );
      // 365 days at 10% on 100,000.
      expect(fd.accruedInterest(DateTime(2027, 1, 1)), closeTo(10000, 1e-6));
      expect(fd.maturityValue, closeTo(110000, 1e-6));
      // Half way: 182 days.
      expect(fd.accruedInterest(DateTime(2026, 7, 2)),
          closeTo(100000 * 0.10 * 182 / 365, 1e-6));
      // Nothing before it starts.
      expect(fd.accruedInterest(DateTime(2025, 12, 1)), 0);
    });

    test('a fixed deposit stops earning at maturity', () {
      final fd = Investment(
        type: InvestmentType.fixedDeposit,
        name: 'Sample Bank',
        quantity: 1,
        buyPrice: 50000,
        interestRate: 8,
        startDate: DateTime(2026, 1, 1),
        maturityDate: DateTime(2026, 7, 1),
        createdAt: DateTime(2026, 1, 1),
      );
      final atMaturity = fd.valueAt(DateTime(2026, 7, 1));
      expect(fd.valueAt(DateTime(2030, 1, 1)), atMaturity);
    });

    test('it comes back from the database unchanged', () {
      final original = Investment(
        id: 4,
        type: InvestmentType.gold,
        name: 'Gold',
        quantity: 8,
        buyPrice: 52000,
        currentPrice: 55000,
        priceUpdatedAt: DateTime(2026, 5, 5),
        startDate: DateTime(2026, 2, 3),
        note: 'Bought as jewellery',
        createdAt: DateTime(2026, 2, 3, 10),
      );
      final back = Investment.fromMap(original.toMap());
      expect(back.id, 4);
      expect(back.type, InvestmentType.gold);
      expect(back.quantity, 8);
      expect(back.buyPrice, 52000);
      expect(back.currentPrice, 55000);
      expect(back.priceUpdatedAt, DateTime(2026, 5, 5));
      expect(back.note, 'Bought as jewellery');
      expect(back.maturityDate, isNull);
    });
  });

  group('CseService.parseTradeSummary', () {
    const body = '''
{"reqTradeSummery":[
 {"symbol":"ABAN.N0000","name":"ABANS ELECTRICALS PLC","price":981.25,"change":-4.25,"percentageChange":-0.43,"previousClose":985.5,"closingPrice":981.25},
 {"symbol":"NOTRADE.N0000","name":"QUIET PLC","price":0,"change":0,"percentageChange":0,"previousClose":12.5,"closingPrice":0},
 {"symbol":"DEAD.N0000","name":"NO PRICE PLC","price":0,"previousClose":0,"closingPrice":0},
 {"name":"No symbol","price":5},
 "junk"
]}''';

    test('reads prices and skips rows it cannot use', () {
      final quotes = CseService.parseTradeSummary(body);
      expect(quotes.map((q) => q.symbol), ['ABAN.N0000', 'NOTRADE.N0000']);
      expect(quotes.first.price, 981.25);
      expect(quotes.first.ticker, 'ABAN');
      expect(quotes.first.change, -4.25);
    });

    test('a stock that has not traded uses its previous close', () {
      final quotes = CseService.parseTradeSummary(body);
      expect(quotes.last.price, 12.5);
    });

    test('a changed format is reported, not crashed on', () {
      expect(() => CseService.parseTradeSummary('not json'),
          throwsA(isA<CseException>()));
      expect(() => CseService.parseTradeSummary('{"other":[]}'),
          throwsA(isA<CseException>()));
      expect(() => CseService.parseTradeSummary('{"reqTradeSummery":[]}'),
          throwsA(isA<CseException>()));
    });

    test('fetchAll goes through the injected poster', () async {
      String? asked;
      final service = CseService(post: (endpoint, [form]) async {
        asked = endpoint;
        return body;
      });
      final quotes = await service.fetchAll();
      expect(asked, 'tradeSummary');
      expect(quotes, hasLength(2));
    });

    test('market status is null when it cannot be read', () async {
      final service = CseService(post: (_, [__]) async => throw Exception('down'));
      expect(await service.marketStatus(), isNull);
      final ok = CseService(post: (_, [__]) async => '{"status":"Market Closed"}');
      expect(await ok.marketStatus(), 'Market Closed');
    });
  });
}
