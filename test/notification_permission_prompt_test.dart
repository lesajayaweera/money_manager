import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/services/notification_permission_prompt.dart';
import 'package:money_manager/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeService extends NotificationService {
  _FakeService({this.ready = true, this.permitted = false, this.answer = true})
      : super.forTesting();

  final bool ready;
  bool permitted;

  /// What the user taps in the system dialog.
  final bool answer;
  int requests = 0;
  int replans = 0;

  @override
  bool get isReady => ready;

  @override
  Future<bool> isPermitted() async => permitted;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return permitted = answer;
  }

  @override
  Future<void> replan() async => replans++;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a new install is asked straight away, with nothing logged', () async {
    final service = _FakeService();
    await NotificationPermissionPrompt.maybeAsk(service: service);
    expect(service.requests, 1);
    expect(service.replans, 1);
  });

  test('it asks only once, even after a no', () async {
    final service = _FakeService(answer: false);
    await NotificationPermissionPrompt.maybeAsk(service: service);
    await NotificationPermissionPrompt.maybeAsk(service: service);
    expect(service.requests, 1);
    expect(service.replans, 0);
  });

  test('already allowed means no dialog, just planning', () async {
    final service = _FakeService(permitted: true);
    await NotificationPermissionPrompt.maybeAsk(service: service);
    expect(service.requests, 0);
    expect(service.replans, 1);
  });

  test('having seen the earlier prompt does not stop the question', () async {
    SharedPreferences.setMockInitialValues({'notif_primer_shown': true});
    final service = _FakeService();
    await NotificationPermissionPrompt.maybeAsk(service: service);
    expect(service.requests, 1);
  });

  test('nothing happens where notifications cannot work', () async {
    final service = _FakeService(ready: false);
    await NotificationPermissionPrompt.maybeAsk(service: service);
    expect(service.requests, 0);
    // Not marked as asked, so a working build still asks later.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notif_permission_asked'), isNull);
  });
}
