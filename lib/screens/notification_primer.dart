import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/preference_keys.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';
import '../widgets/form_rows.dart';
import '../widgets/ui_kit.dart';

/// A one-time, plain-language ask before the system permission dialog, shown
/// once the user has logged something so the reminders have a point.
class NotificationPrimer {
  NotificationPrimer._();

  static Future<void> maybeShow(BuildContext context) async {
    final service = NotificationService.instance;
    if (!service.isReady) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(PreferenceKeys.notifPrimerShown) ?? false) return;

      if (await service.isPermitted()) {
        await prefs.setBool(PreferenceKeys.notifPrimerShown, true);
        await service.replan();
        return;
      }
      // Wait until there is something worth reminding about.
      final recent =
          await DatabaseService.instance.getRecentTransactions(limit: 1);
      if (recent.isEmpty || !context.mounted) return;

      await prefs.setBool(PreferenceKeys.notifPrimerShown, true);
      if (!context.mounted) return;
      final turnOn = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (_) => const _PrimerSheet(),
      );
      if (turnOn == true) {
        if (await service.requestPermission()) await service.replan();
      }
    } catch (_) {
      // Never let a reminder prompt get in the way of opening the app.
    }
  }
}

class _PrimerSheet extends StatelessWidget {
  const _PrimerSheet();

  @override
  Widget build(BuildContext context) {
    return FormSheet(
      title: 'Gentle reminders',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Moneygrow can remind you to log your spending, and let you '
              'know before a fixed deposit matures or a repayment is due. '
              'Reminders are made on this phone and never leave it. You can '
              'change them or turn them off any time in Settings.',
              style: GoogleFonts.inter(
                  fontSize: 15,
                  height: 1.45,
                  color: AppUi.textSecondary(context)),
            ),
          ),
          FormSaveButton(
            label: 'Turn on reminders',
            enabled: true,
            busy: false,
            onPressed: () => Navigator.pop(context, true),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Not now',
                style: GoogleFonts.inter(
                    fontSize: 15, color: AppUi.textSecondary(context))),
          ),
        ],
      ),
    );
  }
}
