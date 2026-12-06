import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/investment_model.dart';
import 'package:money_manager/providers/investment_provider.dart';
import 'package:money_manager/providers/settings_provider.dart';
import 'package:money_manager/services/cse_service.dart';
import 'package:money_manager/widgets/company_overview.dart';
import 'package:provider/provider.dart';

const _info = '''
{"reqSymbolBetaInfo":{"securityId":508,"betaValueSPSL":0.68},
 "reqTagsLogo":null,
 "reqLogo":{"id":3567,"path":"upload_logo/jkh.jpeg","secId":508},
 "reqSymbolInfo":{"id":297,"symbol":"JKH.N0000","name":"JOHN KEELLS HOLDINGS PLC",
  "issueDate":"23/OCT/1986","quantityIssued":17742162059,"parValue":1.0,
  "lastTradedPrice":18.6,"p12HiPrice":23.4,"p12LowPrice":17.5,"allHiPrice":430.25,
  "allLowPrice":8.75,"tdyShareVolume":1629730,"tdyTradeVolume":307,
  "previousClose":18.4,"closingPrice":18.6,"marketCap":3.300042142974E11,
  "change":0.2,"changePercentage":1.0869565217391304,"isin":"LK0092N00003"}}''';

const _profile = '''
{"infoCompanyDirector":[
  {"firstName":"A.(Non Independent Non-Executive Director) ","lastName":"Cabraal"},
  {"firstName":"S. A. (Independent Non-Executive Director)","lastName":"Coorey"}],
 "reqComSumInfo":[{"registerOffice":"117, Sir Chittampalam A Gardiner Mawatha, Colombo 02.",
  "tel1":"011- 2306000","email1":"jkh@keells.com","web":"www.keells.com",
  "established":"1979","auditors":"Messrs. Ernst & Young,","sector":"Capital Goods",
  "boardType":"Main Board"}],
 "topPosts":[{"firstName":"K. (Chief Executive Officer/Executive Director)",
  "lastName":"Balendra","designationOther":"Chairman "}],
 "infoCompanyBusinessSummary":[{"title":" ","body":"Travel & tourism,   stock broking, banking   "}]}''';

String _router(String endpoint, Map<String, String>? form) {
  switch (endpoint) {
    case 'tradeSummary':
      return jsonEncode({
        'reqTradeSummery': [
          {
            'symbol': 'JKH.N0000',
            'name': 'JOHN KEELLS HOLDINGS PLC',
            'price': 19.5,
            'change': 0.9,
            'percentageChange': 4.8,
            'previousClose': 18.6,
            'logoUrl': 'upload_logo/jkh.jpeg',
            'marketCap': 3.3e11,
          },
        ],
      });
    case 'companyInfoSummery':
      return _info;
    case 'companyProfile':
      return _profile;
  }
  throw StateError('unexpected $endpoint');
}

InvestmentProvider _provider({
  Future<String> Function(String, Map<String, String>?)? route,
}) =>
    InvestmentProvider(
        cse: CseService(post: (e, [f]) async => (route ?? _asyncRouter)(e, f)));

Future<String> _asyncRouter(String e, Map<String, String>? f) async =>
    _router(e, f);

void main() {
  group('company details', () {
    test('reads trading figures and profile', () {
      final c = CseService.parseCompany(_info, _profile, symbol: 'JKH.N0000');
      expect(c.name, 'JOHN KEELLS HOLDINGS PLC');
      expect(c.ticker, 'JKH');
      expect(c.price, 18.6);
      expect(c.change, 0.2);
      expect(c.high12, 23.4);
      expect(c.low12, 17.5);
      expect(c.marketCap, closeTo(3.300042e11, 1e6));
      expect(c.logoPath, 'upload_logo/jkh.jpeg');
      expect(CseService.logoUrl(c.logoPath),
          'https://cdn.cse.lk/cmt/upload_logo/jkh.jpeg');
      expect(c.sector, 'Capital Goods');
      expect(c.boardType, 'Main Board');
      expect(c.established, '1979');
      expect(c.auditors, 'Messrs. Ernst & Young');
      expect(c.address, startsWith('117, Sir Chittampalam'));
      expect(c.summary, 'Travel & tourism, stock broking, banking');
      expect(c.directorCount, 2);
      expect(c.leaders.single.name, 'K. Balendra');
      expect(c.leaders.single.role, 'Chairman');
      expect(c.hasProfile, isTrue);
    });

    test('works without a profile', () {
      final c = CseService.parseCompany(_info, null, symbol: 'JKH.N0000');
      expect(c.price, 18.6);
      expect(c.summary, isNull);
      expect(c.hasProfile, isFalse);
    });

    test('an unknown company is reported, not crashed on', () {
      expect(() => CseService.parseCompany('{}', null, symbol: 'NOPE.N0000'),
          throwsA(isA<CseException>()));
      expect(() => CseService.parseCompany('not json', null, symbol: 'X'),
          throwsA(isA<CseException>()));
    });

    test('a failing profile does not fail the company', () async {
      final service = CseService(post: (endpoint, [form]) async {
        if (endpoint == 'companyProfile') throw Exception('down');
        expect(form, {'symbol': 'JKH.N0000'});
        return _info;
      });
      final c = await service.fetchCompany('JKH.N0000');
      expect(c.name, 'JOHN KEELLS HOLDINGS PLC');
      expect(c.hasProfile, isFalse);
    });

    test('the price list carries each company logo', () {
      final q =
          CseService.parseTradeSummary(_router('tradeSummary', null)).single;
      expect(q.logoPath, 'upload_logo/jkh.jpeg');
      expect(q.marketCap, 3.3e11);
      expect(CseService.logoUrl(null), isNull);
      expect(CseService.logoUrl('  '), isNull);
    });
  });

  group('InvestmentProvider', () {
    Investment held({int? id = 1}) => Investment(
          id: id,
          type: InvestmentType.stock,
          name: 'JOHN KEELLS HOLDINGS PLC',
          symbol: 'JKH.N0000',
          quantity: 100,
          buyPrice: 18,
          startDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        );

    test('a price refresh updates the price and the logo on screen', () async {
      final p = _provider()..seed([held()]);
      var notified = 0;
      p.addListener(() => notified++);
      expect(await p.refreshPrices(), isTrue);
      expect(p.items.single.currentPrice, 19.5);
      expect(p.items.single.logoPath, 'upload_logo/jkh.jpeg');
      expect(p.listings, hasLength(1));
      expect(notified, greaterThan(1));
    });

    test('asking again during a refresh runs one more straight after',
        () async {
      var calls = 0;
      final p = _provider(route: (e, f) async {
        if (e == 'tradeSummary') calls++;
        return _router(e, f);
      })
        ..seed([held()]);
      final first = p.refreshPrices();
      final second = await p.refreshPrices();
      expect(second, isFalse);
      await first;
      await pumpEventQueue();
      expect(calls, 2);
      expect(p.refreshing, isFalse);
    });

    test('refreshIfStale leaves fresh prices alone', () async {
      var calls = 0;
      final p = _provider(route: (e, f) async {
        if (e == 'tradeSummary') calls++;
        return _router(e, f);
      })
        ..seed([held()]);
      await p.refreshIfStale();
      await p.refreshIfStale();
      expect(calls, 1);
      await p.refreshIfStale(maxAge: Duration.zero);
      expect(calls, 2);
    });

    test('company details are fetched once and then reused', () async {
      var calls = 0;
      final p = _provider(route: (e, f) async {
        if (e == 'companyInfoSummery') calls++;
        return _router(e, f);
      });
      await p.loadCompany('JKH.N0000');
      await p.loadCompany('JKH.N0000');
      expect(calls, 1);
      expect(p.company('JKH.N0000')!.sector, 'Capital Goods');
      await p.loadCompany('JKH.N0000', force: true);
      expect(calls, 2);
    });

    test('a failed company lookup is reported and can be retried', () async {
      var fail = true;
      final p = _provider(route: (e, f) async {
        if (fail) throw const CseException('No internet connection');
        return _router(e, f);
      });
      await p.loadCompany('JKH.N0000');
      expect(p.company('JKH.N0000'), isNull);
      expect(p.companyError('JKH.N0000'), 'No internet connection');
      fail = false;
      await p.loadCompany('JKH.N0000');
      expect(p.companyError('JKH.N0000'), isNull);
      expect(p.company('JKH.N0000'), isNotNull);
    });
  });

  group('Investment', () {
    test('keeps its logo through the database map', () {
      final i = Investment(
        type: InvestmentType.stock,
        name: 'X',
        symbol: 'X.N0000',
        quantity: 1,
        buyPrice: 1,
        startDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        logoPath: 'upload_logo/x.jpeg',
      );
      expect(Investment.fromMap(i.toMap()).logoPath, 'upload_logo/x.jpeg');
      expect(i.copyWith(currentPrice: 2).logoPath, 'upload_logo/x.jpeg');
    });
  });

  testWidgets('the overview shows the company once it has loaded',
      (tester) async {
    tester.view.physicalSize = const Size(720, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final provider = _provider();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider.value(value: provider),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CompanyOverview(
                symbol: 'JKH.N0000', name: 'JOHN KEELLS HOLDINGS PLC'),
          ),
        ),
      ),
    ));
    expect(find.text('JOHN KEELLS HOLDINGS PLC'), findsOneWidget);
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('JKH  ·  Capital Goods'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(
        find.text('Travel & tourism, stock broking, banking'), findsOneWidget);
    expect(find.text('Market value'), findsOneWidget);
    expect(find.text('Rs. 330.00 bn'), findsOneWidget);
    expect(find.text('Chairman'), findsOneWidget);
    expect(find.text('K. Balendra'), findsOneWidget);
    expect(find.text('12-month range'), findsOneWidget);
    expect(find.text('From the Colombo Stock Exchange'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the overview offers a retry when the exchange is unreachable',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final provider = _provider(
        route: (e, f) async =>
            throw const CseException('No internet connection'));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider.value(value: provider),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: CompanyOverview(symbol: 'JKH.N0000', name: 'JKH'),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.textContaining("Couldn't get company details"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
