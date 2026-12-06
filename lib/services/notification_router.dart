import 'package:flutter/material.dart';

import '../main_scaffold.dart';
import '../models/lend_borrow_model.dart';
import '../models/transaction_model.dart';
import '../screens/add_transaction_screen.dart';
import '../screens/budgets_screen.dart';
import '../screens/grow_screen.dart';
import '../screens/investment_detail_screen.dart';
import '../screens/lend_borrow_detail_screen.dart';
import '../screens/lends_borrowed_screen.dart';
import 'database_service.dart';
import 'notification_planner.dart';
import 'notification_service.dart';

/// Opens the screen a tapped notification is about.
class NotificationRouter {
  NotificationRouter._();

  /// Connects tapped notifications to screens. Call once at start-up.
  static void install() {
    NotificationService.instance.onOpenTarget = open;
  }

  static Future<void> open(NotificationTarget target) async {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;
    // Start from the main screen so back always lands somewhere familiar.
    nav.popUntil((route) => route.isFirst);

    switch (target.kind) {
      case NotificationKind.daily:
        await nav.push(MaterialPageRoute(
          builder: (_) =>
              const AddTransactionScreen(initialType: TransactionType.expense),
        ));
      case NotificationKind.weekly:
        MainScaffoldState.current?.setTab(MainScaffoldState.insightsTab);
      case NotificationKind.budget:
        await nav.push(
            MaterialPageRoute(builder: (_) => const BudgetsScreen()));
      case NotificationKind.fixedDeposit:
        final id = target.id;
        await nav.push(MaterialPageRoute(
          builder: (_) => id == null
              ? const GrowScreen()
              : InvestmentDetailScreen(id: id),
        ));
      case NotificationKind.due:
        final entry = await _findDue(target.id);
        if (entry == null) {
          await nav.push(
              MaterialPageRoute(builder: (_) => const LendsBorrowedScreen()));
        } else {
          await nav.push(MaterialPageRoute(
              builder: (_) => LendBorrowDetailScreen(entry: entry)));
        }
    }
  }

  static Future<LendBorrowModel?> _findDue(int? id) async {
    if (id == null) return null;
    try {
      final all = await DatabaseService.instance.getAllLendBorrow();
      for (final e in all) {
        if (e.id == id) return e;
      }
    } catch (_) {}
    return null;
  }
}
