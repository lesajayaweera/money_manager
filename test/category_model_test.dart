import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/category_model.dart';

void main() {
  test('a category comes back from the database unchanged', () {
    const original = AppCategory(
      id: 7,
      name: 'Pet food',
      icon: Icons.pets_rounded,
      color: Color(0xFF00B894),
      type: CategoryType.expense,
      subcategories: ['Dry food', 'Treats'],
      note: 'For Milo',
      showOnDashboard: false,
    );

    final back = AppCategory.fromMap(original.toMap(sortOrder: 3));

    expect(back.id, 7);
    expect(back.name, 'Pet food');
    expect(back.icon, Icons.pets_rounded);
    expect(back.color.toARGB32(), 0xFF00B894);
    expect(back.type, CategoryType.expense);
    expect(back.isDefault, isFalse);
    expect(back.subcategories, ['Dry food', 'Treats']);
    expect(back.note, 'For Milo');
    expect(back.showOnDashboard, isFalse);
    expect(back.includeInReports, isTrue);
  });

  test('no subcategories stays an empty list', () {
    const c = AppCategory(
      name: 'Salary',
      icon: Icons.monetization_on_rounded,
      color: Color(0xFF00B894),
      type: CategoryType.income,
    );
    final back = AppCategory.fromMap(c.toMap());
    expect(back.subcategories, isEmpty);
    expect(back.type, CategoryType.income);
  });

  test('every built-in icon is found again by its code point', () {
    for (final c in [
      ...AppCategory.defaultExpenseCategories,
      ...AppCategory.defaultIncomeCategories,
    ]) {
      expect(AppCategory.iconFromCode(c.icon.codePoint), c.icon,
          reason: c.name);
    }
  });
}
