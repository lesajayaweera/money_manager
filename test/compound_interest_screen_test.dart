import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/providers/settings_provider.dart';
import 'package:money_manager/screens/compound_interest_screen.dart';
import 'package:provider/provider.dart';

Widget _app() => ChangeNotifierProvider(
      create: (_) => SettingsProvider(),
      child: const MaterialApp(home: CompoundInterestScreen()),
    );

void main() {
  testWidgets('shows a result and updates it when a number changes',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();

    expect(find.text('In 10 years you could have'), findsOneWidget);
    // 100,000 + 10,000 a month at 10% for 10 years.
    expect(find.text('Rs. 23,19,154'), findsOneWidget);
    expect(find.text('Rs. 13,00,000'), findsOneWidget);
    expect(find.text('Rs. 10,19,154'), findsOneWidget);

    // Fields in order: start, monthly, return, years.
    await tester.enterText(find.byType(TextField).at(3), '1');
    await tester.pump();
    expect(find.text('In 1 year you could have'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('flags a return above 100 percent', (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    // The rate field is the one that starts at "10" after the money fields;
    // enter an out-of-range value in it.
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(2), '150');
    await tester.pump();
    expect(find.textContaining('between 0 and 100'), findsOneWidget);
  });

  testWidgets('year by year opens and lists every year', (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump();
    await tester.tap(find.text('Year by year'));
    await tester.pump();
    expect(find.text('Year 1'), findsOneWidget);
    expect(find.text('Year 10'), findsWidgets);
  });
}
