import 'package:flutter/widgets.dart';

import 'notification_service.dart';

/// Re-plans the reminders whenever the app opens or goes to the background,
/// so their wording follows what the user last did. Leaving the app is the
/// moment that matters most: everything entered during the visit is saved.
class NotificationLifecycleHost extends StatefulWidget {
  final Widget child;
  const NotificationLifecycleHost({super.key, required this.child});

  @override
  State<NotificationLifecycleHost> createState() =>
      _NotificationLifecycleHostState();
}

class _NotificationLifecycleHostState extends State<NotificationLifecycleHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.replan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      NotificationService.instance.replan();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
