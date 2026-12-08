import 'package:flutter/foundation.dart';
import '../models/budget_model.dart';
import '../services/database_service.dart';

class BudgetProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  BudgetModel? _currentBudget;
  List<BudgetModel> _allBudgets = [];
  bool _isLoading = false;

  /// The calendar month currently being viewed in the Budget screen.
  DateTime _selectedMonth =
      DateTime(DateTime.now().year, DateTime.now().month, 1);

  /// Total real spending for [_selectedMonth].
  double _spentAmount = 0;

  /// Per-category real spending for [_selectedMonth].
  Map<String, double> _categorySpending = {};

  // ── Public getters ──────────────────────────────────────────────────────────

  BudgetModel? get currentBudget => _currentBudget;
  List<BudgetModel> get allBudgets => _allBudgets;
  bool get isLoading => _isLoading;
  DateTime get selectedMonth => _selectedMonth;

  /// Actual money spent in [_selectedMonth] (for the viewed budget).
  double get spentAmount => _spentAmount;

  /// Per-category actual spending in [_selectedMonth].
  Map<String, double> get categorySpending => _categorySpending;

  /// Remaining = limit − actual; never goes below 0 here — callers can show
  /// "over by X" when spentAmount > currentBudget.totalAmount.
  double get remainingAmount =>
      _currentBudget == null ? 0 : (_currentBudget!.totalAmount - _spentAmount);

  /// True when the user has spent more than their budget limit.
  bool get isOverBudget =>
      _currentBudget != null && _spentAmount > _currentBudget!.totalAmount;

  /// How much over budget (positive = overspent).
  double get overBudgetAmount => isOverBudget
      ? _spentAmount - _currentBudget!.totalAmount
      : 0;

  /// True when [currentBudget] started in an earlier month and is being
  /// repeated for [selectedMonth] (no budget of its own this month).
  bool get isRepeatedBudget =>
      _currentBudget != null &&
      (_currentBudget!.startDate.year != _selectedMonth.year ||
          _currentBudget!.startDate.month != _selectedMonth.month);

  /// Spending has reached the alert threshold but not the limit yet.
  bool get isNearLimit =>
      _currentBudget != null &&
      !isOverBudget &&
      _currentBudget!.totalAmount > 0 &&
      _spentAmount >= _currentBudget!.alertAmount;

  /// Category names whose spending reached the alert threshold (including
  /// those already over their limit).
  List<String> get categoriesNearLimit {
    final budget = _currentBudget;
    if (budget == null) return const [];
    return [
      for (final c in budget.categories)
        if (c.allocatedAmount > 0 &&
            (_categorySpending[c.categoryName] ?? 0) >=
                c.allocatedAmount * budget.alertPercent / 100)
          c.categoryName,
    ];
  }

  // ── Month navigation ────────────────────────────────────────────────────────

  Future<void> setSelectedMonth(DateTime month) async {
    _selectedMonth = DateTime(month.year, month.month, 1);
    await _loadBudgetForMonth();
  }

  // ── Load ────────────────────────────────────────────────────────────────────

  Future<void> loadBudgets() async {
    _isLoading = true;
    notifyListeners();
    try {
      _allBudgets = await _db.getAllBudgets();
      await _loadBudgetForMonth();
    } catch (_) {}
    _isLoading = false;
    notifyListeners();
  }

  Future<void> _loadBudgetForMonth() async {
    // Budgets repeat: use this month's own budget, else the latest earlier one.
    _currentBudget = await _db.getEffectiveBudget(
        _selectedMonth.year, _selectedMonth.month);
    await _loadSpending();
    notifyListeners();
  }

  /// Loads actual spending figures for [_selectedMonth].
  Future<void> _loadSpending() async {
    final budget = _currentBudget;
    if (budget == null) {
      _spentAmount = 0;
      _categorySpending = {};
      return;
    }
    _spentAmount =
        await _db.getBudgetSpendingForMonth(_selectedMonth.year, _selectedMonth.month);
    _categorySpending =
        await _db.getBudgetCategorySpendingForMonth(_selectedMonth.year, _selectedMonth.month);
  }

  // ── Save / Update ───────────────────────────────────────────────────────────

  /// Saves a budget, preventing duplicates for the same calendar month.
  ///
  /// If a budget already exists for the budget's start_date month, it is
  /// updated in-place rather than creating a second record.
  Future<void> saveBudget(BudgetModel budget) async {
    _isLoading = true;
    notifyListeners();
    try {
      final existing = await _db.getBudgetByMonth(
          budget.startDate.year, budget.startDate.month);
      if (existing != null) {
        // Update: preserve same id, refresh total + categories
        final updated = BudgetModel(
          id: existing.id,
          totalAmount: budget.totalAmount,
          startDate: existing.startDate,
          categories: budget.categories
              .map((c) => BudgetCategoryAllocation(
                    id: null,
                    budgetId: existing.id!,
                    categoryName: c.categoryName,
                    allocatedAmount: c.allocatedAmount,
                  ))
              .toList(),
          createdAt: existing.createdAt,
          alertPercent: budget.alertPercent,
        );
        await _db.updateBudget(updated);
      } else {
        await _db.insertBudget(budget);
      }
      await loadBudgets();
    } catch (_) {
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateBudget(BudgetModel budget) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _db.updateBudget(budget);
      await loadBudgets();
    } catch (_) {
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  // ── Simple per-limit editing (Create Budget flow) ───────────────────────────

  /// The budget to edit for [_selectedMonth]: this month's own budget, a
  /// copy of a repeating earlier one (so earlier months keep their limits),
  /// or a new empty budget.
  Future<BudgetModel> _editableBudget() async {
    final y = _selectedMonth.year, m = _selectedMonth.month;
    final current = await _db.getEffectiveBudget(y, m);
    if (current == null) {
      return BudgetModel(
        totalAmount: 0,
        startDate: DateTime(y, m, 1),
        categories: const [],
        createdAt: DateTime.now().toIso8601String(),
      );
    }
    final ownMonth =
        current.startDate.year == y && current.startDate.month == m;
    return ownMonth ? current : current.asNewBudgetFor(_selectedMonth);
  }

  /// Sets (or with [amount] <= 0, removes) the limit for one category.
  /// The overall limit grows to cover all category limits when needed.
  /// Returns the saved budget.
  Future<BudgetModel?> setCategoryLimit(String category, double amount) async {
    final b = await _editableBudget();
    final cats = [
      for (final c in b.categories)
        if (c.categoryName != category) c,
      if (amount > 0)
        BudgetCategoryAllocation(
          budgetId: b.id ?? 0,
          categoryName: category,
          allocatedAmount: amount,
        ),
    ];
    final sum = cats.fold<double>(0, (s, c) => s + c.allocatedAmount);
    return _saveEdited(b, cats, total: b.totalAmount < sum ? sum : b.totalAmount);
  }

  /// Sets the overall monthly limit and the alert point.
  Future<BudgetModel?> setOverallLimit(double amount, {int? alertPercent}) async {
    final b = await _editableBudget();
    return _saveEdited(b, b.categories,
        total: amount, alertPercent: alertPercent ?? b.alertPercent);
  }

  Future<BudgetModel?> _saveEdited(
    BudgetModel b,
    List<BudgetCategoryAllocation> cats, {
    required double total,
    int? alertPercent,
  }) async {
    final y = _selectedMonth.year, m = _selectedMonth.month;
    if (total <= 0 && cats.isEmpty) {
      // Nothing left: remove this month's own budget if it has one.
      final own = await _db.getBudgetByMonth(y, m);
      if (own != null) await _db.deleteBudget(own.id!);
      // An earlier budget would repeat into this month again, so record
      // that from this month there is none.
      if (await _db.getEffectiveBudget(y, m) != null) {
        await _db.insertBudget(BudgetModel(
          totalAmount: 0,
          startDate: DateTime(y, m, 1),
          categories: const [],
          createdAt: DateTime.now().toIso8601String(),
        ));
      }
      await loadBudgets();
      return null;
    }
    await saveBudget(BudgetModel(
      id: b.id,
      totalAmount: total,
      startDate: DateTime(y, m, 1),
      categories: cats,
      createdAt: b.createdAt,
      alertPercent: alertPercent ?? b.alertPercent,
    ));
    return _db.getBudgetByMonth(y, m);
  }

  /// Per-category spending in the month before [_selectedMonth], used as a
  /// hint ("Rs. 874 last month") when choosing limits.
  Future<Map<String, double>> lastMonthSpending() {
    final prev = DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
    return _db.getBudgetCategorySpendingForMonth(prev.year, prev.month);
  }

  Future<void> deleteBudget(int id) async {
    await _db.deleteBudget(id);
    await loadBudgets();
  }

  /// Called by BudgetsScreen / BudgetSetupScreen after a budget is edited
  /// directly, so the caller can also trigger a SalaryPlan sync. Returns
  /// the saved/updated BudgetModel for use in the sync.
  Future<BudgetModel?> getBudgetForMonth(int year, int month) async {
    return _db.getBudgetByMonth(year, month);
  }

  Future<void> clearAllData() async {
    await _db.clearAllBudgets();
    _currentBudget = null;
    _allBudgets = [];
    _spentAmount = 0;
    _categorySpending = {};
    notifyListeners();
  }

  /// Reloads spending figures without a full budget reload — lightweight
  /// refresh after a transaction is added/edited/deleted.
  Future<void> refreshSpending() async {
    await _loadSpending();
    notifyListeners();
  }
}
