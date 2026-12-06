import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/notification_prefs.dart';
import 'package:money_manager/providers/notification_settings_provider.dart';
import 'package:money_manager/screens/notification_settings_screen.dart';
import 'package:money_manager/services/notification_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for the plugin: records what the screen asks for.
class _FakeService extends NotificationService {
  _FakeService({this.permitted = false}) : super.forTesting();

  bool permitted;
  int permissionRequests = 0;
  int replans = 0;
  int tests = 0;

  @override
  bool get isReady => true;

  @override
  Future<bool> isPermitted() async => permitted;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    permitted = true;
    return true;
  }

  @override
  Future<void> replan() async => replans++;

  @override
  Future<void> showTest() async => tests++;

  @override
  Future<void> openSystemSettings() async {}
}

Future<NotificationSettingsProvider> _pump(
  WidgetTester tester,
  _FakeService service,
) async {
  // Tall enough that the whole list is built at once.
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final provider = NotificationSettingsProvider(service: service);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: provider,
      child: const MaterialApp(home: NotificationSettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return provider;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows every reminder and its time', (tester) async {
    await _pump(tester, _FakeService(permitted: true));
    expect(find.text('Daily reminder'), findsOneWidget);
    expect(find.text('Budget alerts'), findsOneWidget);
    expect(find.text('Weekly summary'), findsOneWidget);
    expect(find.text('Fixed deposit maturity'), findsOneWidget);
    expect(find.text('Lends and borrows'), findsOneWidget);
    expect(find.text('Quiet hours'), findsNWidgets(2)); // heading and row
    expect(find.text('8:00 PM'), findsOneWidget); // daily time
    expect(find.text('Notifications are off for Moneygrow'), findsNothing);
  });

  testWidgets('turning a reminder off is saved and re-plans', (tester) async {
    final service = _FakeService(permitted: true);
    final provider = await _pump(tester, service);
    final before = service.replans;

    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();

    expect(provider.prefs.dailyEnabled, isFalse);
    expect(service.replans, before + 1);
    // Its time row goes away with it.
    expect(find.text('8:00 PM'), findsNothing);
    final saved = await NotificationPrefs.load();
    expect(saved.dailyEnabled, isFalse);
  });

  testWidgets('without permission the card explains and can ask',
      (tester) async {
    final service = _FakeService(permitted: false);
    await _pump(tester, service);

    expect(find.text('Notifications are off for Moneygrow'), findsOneWidget);
    await tester.tap(find.text('Allow notifications'));
    await tester.pumpAndSettle();

    expect(service.permissionRequests, 1);
    expect(find.text('Notifications are off for Moneygrow'), findsNothing);
  });

  testWidgets('turning a reminder on asks for permission when missing',
      (tester) async {
    SharedPreferences.setMockInitialValues({'notif_budget_enabled': false});
    final service = _FakeService(permitted: false);
    final provider = await _pump(tester, service);
    expect(provider.prefs.budgetEnabled, isFalse);

    await tester.tap(find.text('Budget alerts'));
    await tester.pumpAndSettle();

    expect(provider.prefs.budgetEnabled, isTrue);
    expect(service.permissionRequests, 1);
  });

  testWidgets('a reminder time inside quiet hours is called out',
      (tester) async {
    SharedPreferences.setMockInitialValues({'notif_daily_minutes': 23 * 60});
    await _pump(tester, _FakeService(permitted: true));
    expect(find.textContaining('falls inside quiet hours'), findsOneWidget);
    expect(find.textContaining('7:00 AM instead'), findsOneWidget);
  });

  testWidgets('quiet hours can be turned off', (tester) async {
    final provider = await _pump(tester, _FakeService(permitted: true));
    expect(find.text('From'), findsOneWidget);

    await tester.tap(find.text('Nothing is delivered in this window'));
    await tester.pumpAndSettle();

    expect(provider.prefs.quietEnabled, isFalse);
    expect(find.text('From'), findsNothing);
  });

  testWidgets('the weekly summary day can be switched to Monday',
      (tester) async {
    final provider = await _pump(tester, _FakeService(permitted: true));
    await tester.tap(find.text('Monday'));
    await tester.pumpAndSettle();
    expect(provider.prefs.weeklyDay, DateTime.monday);
  });

  testWidgets('the test notification asks the service to show one',
      (tester) async {
    final service = _FakeService(permitted: true);
    await _pump(tester, service);
    await tester.tap(find.text('Send a test notification'));
    await tester.pumpAndSettle();
    expect(service.tests, 1);
  });
}
