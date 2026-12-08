import 'package:flutter/foundation.dart';
import '../models/transaction_model.dart';
import '../services/budget_alert_service.dart';
import '../services/database_service.dart';

enum TransactionFilter { all, income, expense, today, thisMonth }

class DashboardSummary {
  final double monthlyIncome;
  final double monthlyExpenses;
  final double remainingBudget;
  final double todaySpending;

  /// This month's budget limit (0 when there is no budget) and what has
  /// been spent against it, for the Home budget card.
  final double budgetLimit;
  final double budgetSpent;

  const DashboardSummary({
    required this.monthlyIncome,
    required this.monthlyExpenses,
    required this.remainingBudget,
    required this.todaySpending,
    this.budgetLimit = 0,
    this.budgetSpent = 0,
  });

  bool get hasBudget => budgetLimit > 0;

  static const DashboardSummary zero = DashboardSummary(
    monthlyIncome: 0,
    monthlyExpenses: 0,
    remainingBudget: 0,
    todaySpending: 0,
  );
}

class TransactionProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  List<TransactionModel> _allTransactions = [];
  List<TransactionModel> _recentTransactions = [];
  DashboardSummary _summary = DashboardSummary.zero;
  bool _isLoading = false;
  String? _error;

  // Filter state
  TransactionFilter _activeFilter = TransactionFilter.all;
  String _searchQuery = '';
  DateTime _selectedMonth = DateTime.now();

  List<TransactionModel> get allTransactions => _allTransactions;
  List<TransactionModel> get recentTransactions => _recentTransactions;

  /// Everything that counts as income or spending: loans are left out.
  List<TransactionModel> get spendingTransactions =>
      _allTransactions.where((t) => !t.isLoan).toList();
  DashboardSummary get summary => _summary;
  bool get isLoading => _isLoading;
  String? get error => _error;
  DateTime get selectedMonth => _selectedMonth;
  TransactionFilter get activeFilter => _activeFilter;
  String get searchQuery => _searchQuery;

  List<TransactionModel> get filteredTransactions {
    var list = _allTransactions;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    switch (_activeFilter) {
      case TransactionFilter.income:
        list = list.where((t) => t.type == TransactionType.income).toList();
        break;
      case TransactionFilter.expense:
        list = list.where((t) => t.type == TransactionType.expense).toList();
        break;
      case TransactionFilter.today:
        list = list
            .where((t) =>
                DateTime(t.date.year, t.date.month, t.date.day) == today)
            .toList();
        break;
      case TransactionFilter.thisMonth:
        list = list
            .where(
                (t) => t.date.year == now.year && t.date.month == now.month)
            .toList();
        break;
      case TransactionFilter.all:
        break;
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list
          .where((t) =>
              t.title.toLowerCase().contains(q) ||
              t.category.toLowerCase().contains(q) ||
              (t.note?.toLowerCase().contains(q) ?? false))
          .toList();
    }
    return list;
  }

  Future<void> loadAll() async {
    _setLoading(true);
    try {
      await Future.wait([
        _loadTransactions(),
        _loadSummary(),
      ]);
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _loadTransactions() async {
    _allTransactions = await _db.getAllTransactions();
    _recentTransactions = _allTransactions.take(5).toList();
    notifyListeners();
  }

  Future<void> _loadSummary() async {
    final now = DateTime.now();
    final results = await Future.wait([
      _db.getMonthlyIncome(now.year, now.month),
      _db.getMonthlyExpenses(now.year, now.month),
      _db.getTodaySpending(),
      _db.getBudgetSpending(now.year, now.month),
    ]);

    // Load this month's budget (budgets repeat until replaced) for the
    // remaining-budget stat, so it matches the Budgets screen.
    final activeBudget = await _db.getEffectiveBudget(now.year, now.month);
    final budgetLimit = activeBudget?.totalAmount ?? 0.0;
    final spentAmount = results[3];
    final remaining = budgetLimit == 0 ? 0.0 : (budgetLimit - spentAmount).clamp(0.0, budgetLimit);

    _summary = DashboardSummary(
      monthlyIncome: results[0],
      monthlyExpenses: results[1],
      remainingBudget: remaining,
      todaySpending: results[2],
      budgetLimit: budgetLimit,
      budgetSpent: spentAmount,
    );
    notifyListeners();
  }


  Future<void> addTransaction(TransactionModel tx) async {
    try {
      final before = await BudgetAlertService.snapshot(tx);
      await _db.insertTransaction(tx);
      await _loadTransactions();
      await _loadSummary();
      // Warn if this expense crossed the budget's alert point or limit.
      await BudgetAlertService.checkAfter(tx, before);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateTransaction(TransactionModel tx) async {
    try {
      await _db.updateTransaction(tx);
      await _loadTransactions();
      await _loadSummary();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteTransaction(int id) async {
    try {
      await _db.deleteTransaction(id);
      await _loadTransactions();
      await _loadSummary();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  void setFilter(TransactionFilter filter) {
    _activeFilter = filter;
    notifyListeners();
  }

  void setFilterType(TransactionType? type) {
    if (type == null) {
      _activeFilter = TransactionFilter.all;
    } else if (type == TransactionType.income) {
      _activeFilter = TransactionFilter.income;
    } else {
      _activeFilter = TransactionFilter.expense;
    }
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSelectedMonth(DateTime month) {
    _selectedMonth = month;
    notifyListeners();
  }

  Future<List<TransactionModel>> getTransactionsByMonth(int year, int month) {
    return _db.getTransactionsByMonth(year, month);
  }

  Future<Map<String, double>> getCategoryBreakdown(
      TransactionType type, int year, int month) {
    return _db.getCategoryTotals(type, year, month);
  }

  Future<List<Map<String, dynamic>>> getLast6MonthsSummary() {
    return _db.getLast6MonthsSummary();
  }

  /// Re-runs only the summary query (balance, income, expenses, budget).
  /// Call this after any budget mutation to keep the Dashboard in sync
  /// without reloading all transactions.
  Future<void> refreshSummary() => _loadSummary();

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  Future<void> clearAllData() async {
    try {
      await _db.clearAllTransactions();
      _allTransactions = [];
      _recentTransactions = [];
      _summary = DashboardSummary.zero;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}


