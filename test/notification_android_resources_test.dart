import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Release builds drop any Android resource nothing in Java or XML points at.
/// Icons named from Dart must be listed in res/raw/keep.xml, or reminders
/// silently stop working in release only.
void main() {
  test('every icon the reminder service names survives resource shrinking', () {
    final service =
        File('lib/services/notification_service.dart').readAsStringSync();
    final keep =
        File('android/app/src/main/res/raw/keep.xml').readAsStringSync();

    final icons = RegExp(r"'(ic_[a-z0-9_]+)'")
        .allMatches(service)
        .map((m) => m.group(1)!)
        .toSet();

    expect(icons, isNotEmpty);
    for (final icon in icons) {
      expect(File('android/app/src/main/res/drawable/$icon.xml').existsSync(),
          isTrue,
          reason: '$icon has no drawable');
      expect(keep, contains('@drawable/$icon'),
          reason: '$icon would be removed from the release APK');
    }
  });
}
