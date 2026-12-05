import 'package:flutter/foundation.dart';

import '../models/category_model.dart';
import '../services/database_service.dart';

/// Expense and income categories, kept in the app's database. Changes show
/// at once and are saved in the background.
class CategoryProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  // The built-in set until [load] brings in what's saved, so pickers are
  // never empty while the app starts.
  List<AppCategory> _expenseCategories =
      List.of(AppCategory.defaultExpenseCategories);
  List<AppCategory> _incomeCategories =
      List.of(AppCategory.defaultIncomeCategories);

  /// Called after a rename was carried over to saved transactions and
  /// budgets, so those lists can reload.
  VoidCallback? onCategoryRenamed;

  List<AppCategory> get expenseCategories =>
      List.unmodifiable(_expenseCategories);
  List<AppCategory> get incomeCategories =>
      List.unmodifiable(_incomeCategories);

  List<AppCategory> categoriesForType(CategoryType type) =>
      type == CategoryType.expense ? _expenseCategories : _incomeCategories;

  Future<void> load() async {
    try {
      final all = await _db.getAllCategories();
      if (all.isEmpty) return;
      _expenseCategories =
          all.where((c) => c.type == CategoryType.expense).toList();
      _incomeCategories =
          all.where((c) => c.type == CategoryType.income).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Could not load categories: $e');
    }
  }

  // ─── CRUD ─────────────────────────────────────────────────────────────────

  Future<void> addCategory(AppCategory category) async {
    final list = categoriesForType(category.type);
    list.add(category);
    notifyListeners();
    try {
      final id = await _db.insertCategory(category);
      final idx = list.indexOf(category);
      if (idx != -1) list[idx] = category.copyWith(id: id);
    } catch (e) {
      debugPrint('Could not save category: $e');
    }
  }

  Future<void> updateCategory(
      AppCategory oldCategory, AppCategory newCategory) async {
    final saved = newCategory.id == null && oldCategory.id != null
        ? newCategory.copyWith(id: oldCategory.id)
        : newCategory;
    final oldList = categoriesForType(oldCategory.type);
    final idx = oldList.indexWhere((c) => _same(c, oldCategory));
    if (oldCategory.type == saved.type && idx != -1) {
      oldList[idx] = saved;
    } else {
      if (idx != -1) oldList.removeAt(idx);
      categoriesForType(saved.type).add(saved);
    }
    notifyListeners();

    try {
      await _db.updateCategory(oldCategory, saved);
      if (oldCategory.name != saved.name && oldCategory.type == saved.type) {
        onCategoryRenamed?.call();
      }
    } catch (e) {
      debugPrint('Could not save category: $e');
    }
  }

  Future<void> deleteCategory(AppCategory category) async {
    categoriesForType(category.type).removeWhere((c) => _same(c, category));
    notifyListeners();
    try {
      await _db.deleteCategory(category);
    } catch (e) {
      debugPrint('Could not delete category: $e');
    }
  }

  void incrementUsage(String categoryName, CategoryType type) {
    final list = categoriesForType(type);
    final idx = list.indexWhere((c) => c.name == categoryName);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(usageCount: list[idx].usageCount + 1);
      notifyListeners();
    }
  }

  AppCategory? findByName(String name, CategoryType type) {
    for (final c in categoriesForType(type)) {
      if (c.name == name) return c;
    }
    return null;
  }

  static bool _same(AppCategory a, AppCategory b) =>
      a.id != null && b.id != null ? a.id == b.id : a.name == b.name;
}
