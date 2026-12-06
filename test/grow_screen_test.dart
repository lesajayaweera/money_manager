import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/investment_model.dart';
import 'package:money_manager/providers/investment_provider.dart';
import 'package:money_manager/providers/settings_provider.dart';
import 'package:money_manager/screens/add_investment_screen.dart';
import 'package:money_manager/screens/grow_screen.dart';
import 'package:money_manager/services/cse_service.dart';
import 'package:provider/provider.dart';

Widget _app(InvestmentProvider investments, Widget home) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider.value(value: investments),
      ],
      child: MaterialApp(home: home),
    );

InvestmentProvider _offline() =>
    InvestmentProvider(cse: CseService(post: (_) async => throw const CseException('No internet connection')));

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(720, 1600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('with nothing added it offers each kind of holding',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(_offline(), const GrowScreen()));
    await tester.pump();

    expect(find.text('Keep track of what you invest in'), findsOneWidget);
    for (final t in InvestmentType.values) {
      expect(find.text(t.singular), findsOneWidget);
    }
  });

  testWidgets('shows the total, gain and groups for what is held',
      (tester) async {
    _phone(tester);
    final provider = _offline()
      ..seed([
        Investment(
          id: 1,
          type: InvestmentType.gold,
          name: 'Gold',
          quantity: 8,
          buyPrice: 52000,
          currentPrice: 55000,
          startDate: DateTime(2026, 2, 3),
          createdAt: DateTime(2026, 2, 3),
        ),
        Investment(
          id: 2,
          type: InvestmentType.stock,
          name: 'L O L C HOLDINGS PLC',
          symbol: 'LOLC.N0000',
          quantity: 100,
          buyPrice: 400,
          currentPrice: 450,
          startDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        ),
      ]);
    await tester.pumpWidget(_app(provider, const GrowScreen()));
    await tester.pump();
    await tester.pump();

    // 8 g worth 55,000 a gram plus 100 shares at 450.
    expect(find.text('Rs. 4,85,000'), findsOneWidget);
    expect(find.textContaining('+Rs. 29,000'), findsOneWidget);
    expect(find.text('Stocks'), findsOneWidget);
    expect(find.text('Gold'), findsWidgets);
    expect(find.text('LOLC'), findsOneWidget);
    // The offline exchange is reported without breaking the page.
    expect(find.textContaining("Couldn't update stock prices"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a holding can only be saved once it is filled in',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(
      _offline(),
      const AddInvestmentScreen(type: InvestmentType.gold),
    ));
    await tester.pump();

    bool enabled() =>
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed !=
        null;

    expect(enabled(), isFalse);
    // Fields: name, weight, buy price, price today, note.
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '8');
    await tester.pump();
    expect(enabled(), isFalse);
    await tester.enterText(fields.at(2), '52000');
    await tester.pump();
    expect(enabled(), isTrue);
    expect(find.text('You put in Rs. 4,16,000'), findsOneWidget);
  });

  testWidgets('a deposit whose maturity is before its start is rejected',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(
      _offline(),
      AddInvestmentScreen(
        type: InvestmentType.fixedDeposit,
        existing: Investment(
          id: 3,
          type: InvestmentType.fixedDeposit,
          name: 'Sample Bank',
          quantity: 1,
          buyPrice: 100000,
          interestRate: 9,
          startDate: DateTime(2026, 3, 1),
          maturityDate: DateTime(2026, 2, 1),
          createdAt: DateTime(2026, 3, 1),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('The maturity date has to be after the start date'),
        findsOneWidget);
    expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
}
