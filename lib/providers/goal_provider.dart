import 'package:flutter/foundation.dart';
import '../models/goal_model.dart';
import '../models/transaction_model.dart';
import '../services/database_service.dart';

class GoalProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  List<GoalModel> _goals = [];
  bool _isLoading = false;
  String? _error;

  GoalProvider() {
    _db.balanceRevision.addListener(_reloadSaved);
  }

  @override
  void dispose() {
    _db.balanceRevision.removeListener(_reloadSaved);
    super.dispose();
  }

  /// A savings transaction edited or deleted elsewhere changes a goal's total.
  Future<void> _reloadSaved() async {
    try {
      _goals = await _db.getAllGoals();
      notifyListeners();
    } catch (e) {
      debugPrint('Could not reload goals: $e');
    }
  }

  List<GoalModel> get goals => _goals;
  bool get isLoading => _isLoading;
  String? get error => _error;

  int get activeGoalCount => _goals.where((g) => !g.isCompleted).length;

  double get totalSaved => _goals.fold(0.0, (s, g) => s + g.savedAmount);

  Future<void> loadGoals() async {
    _setLoading(true);
    try {
      _goals = await _db.getAllGoals();
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addGoal(GoalModel goal) async {
    try {
      final id = await _db.insertGoal(goal);
      _goals.insert(0, goal.copyWith(id: id));
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateGoal(GoalModel goal) async {
    try {
      await _db.updateGoal(goal);
      final index = _goals.indexWhere((g) => g.id == goal.id);
      if (index != -1) {
        _goals[index] = goal;
        notifyListeners();
      }
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// How much of the goal's savings can be put back into accounts.
  Future<double> returnableSavings(int id) => _db.getGoalLinkedTotal(id);

  /// With [returnSavings], the goal's savings transactions are removed too,
  /// putting the money back; otherwise they stay as money spent.
  Future<void> deleteGoal(int id, {bool returnSavings = false}) async {
    try {
      if (returnSavings) await _db.deleteTransactionsByGoalId(id);
      await _db.deleteGoal(id);
      _goals.removeWhere((g) => g.id == id);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Adds savings to a goal and records the expense transaction for it, which
  /// takes the money out of [walletName] when one is given.
  Future<void> addSavings(
    GoalSavingsEntry entry, {
    String goalName = 'Goal',
    String? walletName,
  }) async {
    try {
      // 1. Record the goal savings entry
      await _db.addGoalSavings(entry);

      // 2. Record the expense, linked to the goal
      await _db.insertTransaction(
        TransactionModel(
          title: 'Savings – $goalName',
          amount: entry.amount,
          type: TransactionType.expense,
          category: 'Goals',
          date: entry.date,
          note: entry.note ?? 'Added to goal: $goalName',
          walletName: walletName ?? '',
        ),
        goalId: entry.goalId,
      );

      // 3. Refresh goals from DB to get updated saved_amount
      _goals = await _db.getAllGoals();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<List<GoalSavingsEntry>> getSavingsHistory(int goalId) {
    return _db.getGoalSavings(goalId);
  }

  Future<void> clearAllData() async {
    try {
      await _db.clearAllGoals();
      _goals = [];
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
