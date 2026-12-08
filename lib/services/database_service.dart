import 'package:flutter/material.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/transaction_model.dart';
import '../models/goal_model.dart';
import '../models/lend_borrow_model.dart';
import '../models/wallet_model.dart';
import '../models/budget_model.dart';
import '../models/sms_draft_model.dart';
import '../models/category_model.dart';
import '../models/investment_model.dart';
import 'balance_rules.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._internal();
  DatabaseService._internal();

  static const String _dbName = 'money_manager.db';
  static const int _dbVersion = 22;
  static const String _tableName = 'transactions';
  static const String _draftsTable = 'sms_drafts';

  Database? _db;

  /// Goes up whenever a saved transaction is added, changed or removed, so
  /// whoever holds account balances or goals knows to reload them.
  final ValueNotifier<int> balanceRevision = ValueNotifier<int>(0);

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<void> initialize() async {
    await database;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $_tableName (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        note TEXT,
        wallet_name TEXT NOT NULL DEFAULT 'Cash',
        lend_borrow_id INTEGER,
        sms_body TEXT,
        balance_applied INTEGER NOT NULL DEFAULT 1,
        goal_id INTEGER,
        created_at TEXT NOT NULL DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        saved_amount REAL NOT NULL DEFAULT 0,
        target_date TEXT NOT NULL,
        category_name TEXT NOT NULL,
        note TEXT,
        wallet_name TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE goal_savings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        note TEXT,
        FOREIGN KEY (goal_id) REFERENCES goals(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE lend_borrow (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        person_name TEXT NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        due_date TEXT NOT NULL,
        note TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        payment_method TEXT,
        wallet_name TEXT NOT NULL DEFAULT '',
        transaction_id INTEGER,
        settlement_transaction_id INTEGER,
        accumulated_amount REAL NOT NULL DEFAULT 0.0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE wallets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        balance REAL NOT NULL DEFAULT 0,
        icon_code_point INTEGER NOT NULL,
        color_value INTEGER NOT NULL,
        note TEXT,
        include_in_total INTEGER NOT NULL DEFAULT 1,
        status TEXT NOT NULL DEFAULT 'available',
        created_at TEXT NOT NULL,
        bank TEXT,
        account_last4 TEXT,
        balance_updated_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE wallet_transfers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        from_wallet_id INTEGER NOT NULL,
        to_wallet_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL,
        sms_body TEXT,
        FOREIGN KEY (from_wallet_id) REFERENCES wallets(id) ON DELETE CASCADE,
        FOREIGN KEY (to_wallet_id) REFERENCES wallets(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        total_amount REAL NOT NULL,
        start_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        alert_percent INTEGER NOT NULL DEFAULT 80
      )
    ''');

    await db.execute('''
      CREATE TABLE budget_categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        budget_id INTEGER NOT NULL,
        category_name TEXT NOT NULL,
        allocated_amount REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (budget_id) REFERENCES budgets(id) ON DELETE CASCADE
      )
    ''');

    await _createSmsDraftsTable(db);
    await _createCategoriesTable(db);

    await _createInvestmentsTable(db);

    // A new install starts with an empty Cash account and no entries.
    await _seedCashWallet(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      try {
        await db.execute(
            'ALTER TABLE $_tableName ADD COLUMN title TEXT NOT NULL DEFAULT ""');
      } catch (e) {
        // Ignore if column already exists
      }
    }
    if (oldVersion < 3) {
      try {
        await db.execute(
            'ALTER TABLE $_tableName ADD COLUMN created_at TEXT NOT NULL DEFAULT ""');
      } catch (e) {
        // Ignore if column already exists
      }
    }
    if (oldVersion < 4) {
      // Schema was mixed up with createdAt vs created_at, drop and recreate for a clean slate
      await db.execute('DROP TABLE IF EXISTS $_tableName');
      // This builds the whole current schema, so no later step applies.
      await _onCreate(db, newVersion);
      return;
    }
    if (oldVersion < 5) {
      // Add goals and lend_borrow tables
      await db.execute('''
        CREATE TABLE IF NOT EXISTS goals (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          target_amount REAL NOT NULL,
          saved_amount REAL NOT NULL DEFAULT 0,
          target_date TEXT NOT NULL,
          category_name TEXT NOT NULL,
          note TEXT,
          created_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS goal_savings (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          goal_id INTEGER NOT NULL,
          amount REAL NOT NULL,
          date TEXT NOT NULL,
          note TEXT,
          FOREIGN KEY (goal_id) REFERENCES goals(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS lend_borrow (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          type TEXT NOT NULL,
          person_name TEXT NOT NULL,
          amount REAL NOT NULL,
          date TEXT NOT NULL,
          due_date TEXT NOT NULL,
          note TEXT,
          status TEXT NOT NULL DEFAULT 'pending',
          payment_method TEXT,
          created_at TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 6) {
      // Add wallets and wallet_transfers tables
      await db.execute('''
        CREATE TABLE IF NOT EXISTS wallets (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          type TEXT NOT NULL,
          balance REAL NOT NULL DEFAULT 0,
          icon_code_point INTEGER NOT NULL,
          color_value INTEGER NOT NULL,
          note TEXT,
          include_in_total INTEGER NOT NULL DEFAULT 1,
          status TEXT NOT NULL DEFAULT 'available',
          created_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS wallet_transfers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          from_wallet_id INTEGER NOT NULL,
          to_wallet_id INTEGER NOT NULL,
          amount REAL NOT NULL,
          date TEXT NOT NULL,
          note TEXT,
          created_at TEXT NOT NULL
        )
      ''');
      // Give existing users their Cash account.
      await _seedCashWallet(db);
    }
    if (oldVersion < 7) {
      try {
        await db.execute(
            'ALTER TABLE $_tableName ADD COLUMN wallet_name TEXT NOT NULL DEFAULT ""');
      } catch (e) {
        // Ignore if column already exists
      }
    }
    if (oldVersion < 8) {
      try {
        await db.execute(
            'ALTER TABLE goals ADD COLUMN wallet_name TEXT NOT NULL DEFAULT ""');
      } catch (e) {
        // Ignore if column already exists
      }
    }
    if (oldVersion < 9) {
      // Add wallet linking and transaction tracking to lend_borrow
      final alterations = [
        'ALTER TABLE lend_borrow ADD COLUMN wallet_name TEXT NOT NULL DEFAULT ""',
        'ALTER TABLE lend_borrow ADD COLUMN transaction_id INTEGER',
        'ALTER TABLE lend_borrow ADD COLUMN settlement_transaction_id INTEGER',
      ];
      for (final sql in alterations) {
        try {
          await db.execute(sql);
        } catch (_) {
          // Column already exists — ignore
        }
      }
    }
    if (oldVersion < 10) {
      // Add accumulated_amount to lend_borrow and lend_borrow_id to transactions
      final alterations = [
        'ALTER TABLE $_tableName ADD COLUMN lend_borrow_id INTEGER',
        'ALTER TABLE lend_borrow ADD COLUMN accumulated_amount REAL NOT NULL DEFAULT 0.0',
      ];
      for (final sql in alterations) {
        try {
          await db.execute(sql);
        } catch (_) {
          // Column already exists — ignore
        }
      }
    }
    if (oldVersion < 11) {
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS budgets (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            total_amount REAL NOT NULL,
            start_date TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS budget_categories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            budget_id INTEGER NOT NULL,
            category_name TEXT NOT NULL,
            allocated_amount REAL NOT NULL DEFAULT 0,
            FOREIGN KEY (budget_id) REFERENCES budgets(id) ON DELETE CASCADE
          )
        ''');
      } catch (_) {}
    }
    if (oldVersion < 12) {
      try {
        await _createSmsDraftsTable(db);
      } catch (_) {}
    }
    if (oldVersion < 13) {
      try {
        await db.execute(
          'ALTER TABLE $_draftsTable ADD COLUMN draft_kind TEXT NOT NULL DEFAULT \'expense\'',
        );
      } catch (_) {}
    }
    if (oldVersion < 14) {
      try {
        await db.execute(
          'ALTER TABLE $_draftsTable ADD COLUMN original_body TEXT NOT NULL DEFAULT \'\'',
        );
      } catch (_) {}
    }
    if (oldVersion < 15) {
      // Keep the source SMS text on saved transactions / transfers so the
      // transaction detail screen can show it.
      for (final sql in [
        'ALTER TABLE $_tableName ADD COLUMN sms_body TEXT',
        'ALTER TABLE wallet_transfers ADD COLUMN sms_body TEXT',
      ]) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
    }
    if (oldVersion < 16) {
      // Budget alert threshold (percent of the limit spent before warning).
      try {
        await db.execute(
          'ALTER TABLE budgets ADD COLUMN alert_percent INTEGER NOT NULL DEFAULT 80',
        );
      } catch (_) {}
    }
    if (oldVersion < 17) {
      // Accounts created from bank SMS: which bank and account they track,
      // and when the balance was last taken from a message.
      for (final sql in [
        'ALTER TABLE wallets ADD COLUMN bank TEXT',
        'ALTER TABLE wallets ADD COLUMN account_last4 TEXT',
        'ALTER TABLE wallets ADD COLUMN balance_updated_at TEXT',
        'ALTER TABLE $_draftsTable ADD COLUMN account_last4 TEXT',
      ]) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
    }
    if (oldVersion < 18) {
      // Categories used to live only in memory; keep them from now on.
      await _createCategoriesTable(db);
    }
    if (oldVersion < 19) {
      await _createInvestmentsTable(db);
    }
    if (oldVersion < 20) {
      // Stocks keep the address of their logo. The table made just above
      // already has the column, so a duplicate-column error is expected there.
      try {
        await db.execute('ALTER TABLE investments ADD COLUMN logo_path TEXT');
      } catch (_) {}
    }
    if (oldVersion < 21) {
      await _addBalanceTracking(db);
    }
    if (oldVersion < 22) {
      await _removeFormerSamples(db);
    }
  }

  /// Early versions started every install with these made-up entries, as rows
  /// 1 to 5 in this order. They never changed an account balance.
  static const List<
          ({
            String title,
            double amount,
            String type,
            String category,
            String? note
          })> _formerSamples = [
    (
      title: 'Salary',
      amount: 120000,
      type: 'income',
      category: 'Salary',
      note: 'Monthly salary'
    ),
    (
      title: 'Freelance Work',
      amount: 20000,
      type: 'income',
      category: 'Freelance',
      note: 'Client project'
    ),
    (
      title: 'Electricity Bill',
      amount: 2500,
      type: 'expense',
      category: 'Bills',
      note: null
    ),
    (
      title: 'Transport',
      amount: 300,
      type: 'expense',
      category: 'Transport',
      note: 'Auto rickshaw'
    ),
    (
      title: 'Food',
      amount: 500,
      type: 'expense',
      category: 'Food',
      note: 'Lunch'
    ),
  ];

  /// Records, for each transaction, whether it moved an account balance, so
  /// deleting or editing it undoes exactly what it did. Also links goal
  /// savings to their goal.
  Future<void> _addBalanceTracking(Database db) async {
    for (final sql in [
      'ALTER TABLE $_tableName ADD COLUMN balance_applied INTEGER NOT NULL DEFAULT 1',
      'ALTER TABLE $_tableName ADD COLUMN goal_id INTEGER',
    ]) {
      try {
        await db.execute(sql);
      } catch (_) {
        // Column already exists.
      }
    }
    // Entries saved from bank messages did not move a balance before.
    await db.rawUpdate('UPDATE $_tableName SET balance_applied = 0 '
        "WHERE sms_body IS NOT NULL AND sms_body != ''");
    for (final s in _formerSamples) {
      await db.rawUpdate(
        'UPDATE $_tableName SET balance_applied = 0 '
        'WHERE id <= 5 AND title = ? AND amount = ? AND '
        '${s.note == null ? 'note IS NULL' : 'note = ?'}',
        [s.title, s.amount, if (s.note != null) s.note],
      );
    }
    for (final saving in await db.query('goal_savings')) {
      await db.rawUpdate(
        'UPDATE $_tableName SET goal_id = ? WHERE id = '
        '(SELECT id FROM $_tableName WHERE goal_id IS NULL '
        "AND category = 'Goals' AND amount = ? AND date = ? LIMIT 1)",
        [saving['goal_id'], saving['amount'], saving['date']],
      );
    }
  }

  /// Creates the categories table and fills it with the built-in categories
  /// the first time.
  Future<void> _createCategoriesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        icon INTEGER NOT NULL,
        color INTEGER NOT NULL,
        is_default INTEGER NOT NULL DEFAULT 0,
        parent_category TEXT,
        subcategories TEXT NOT NULL DEFAULT '',
        monthly_budget REAL,
        note TEXT,
        include_in_reports INTEGER NOT NULL DEFAULT 1,
        show_on_dashboard INTEGER NOT NULL DEFAULT 1,
        is_active INTEGER NOT NULL DEFAULT 1,
        usage_count INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');
    final count = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM categories')) ??
        0;
    if (count > 0) return;
    final batch = db.batch();
    var order = 0;
    for (final c in [
      ...AppCategory.defaultExpenseCategories,
      ...AppCategory.defaultIncomeCategories,
    ]) {
      batch.insert('categories', c.toMap(sortOrder: order++));
    }
    await batch.commit(noResult: true);
  }

  Future<void> _createSmsDraftsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_draftsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sender TEXT NOT NULL,
        bank TEXT NOT NULL,
        raw_body TEXT NOT NULL,
        original_body TEXT NOT NULL DEFAULT '',
        title TEXT NOT NULL DEFAULT '',
        amount REAL NOT NULL DEFAULT 0,
        tx_type TEXT NOT NULL,
        draft_kind TEXT NOT NULL DEFAULT 'expense',
        category TEXT NOT NULL DEFAULT 'Other',
        wallet_name TEXT NOT NULL DEFAULT 'Cash',
        account_last4 TEXT,
        transaction_date TEXT,
        status TEXT NOT NULL DEFAULT 'draft',
        dedup_key TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  /// Takes the made-up entries out of databases that still hold them,
  /// including one Android restores after a reinstall. Only rows still exactly
  /// as created go: one the user has changed is theirs and stays. Balances are
  /// left alone because these never moved one.
  Future<void> _removeFormerSamples(Database db) async {
    for (var i = 0; i < _formerSamples.length; i++) {
      final s = _formerSamples[i];
      await db.rawDelete(
        'DELETE FROM $_tableName WHERE id = ? AND title = ? AND amount = ? '
        'AND type = ? AND category = ? '
        'AND ${s.note == null ? 'note IS NULL' : 'note = ?'} '
        'AND balance_applied = 0 AND sms_body IS NULL '
        'AND lend_borrow_id IS NULL',
        [
          i + 1,
          s.title,
          s.amount,
          s.type,
          s.category,
          if (s.note != null) s.note,
        ],
      );
    }
  }

  Future<void> _seedCashWallet(DatabaseExecutor db) async {
    await db.insert('wallets', {
      'name': 'Cash',
      'type': 'cash',
      'balance': 0.0,
      'icon_code_point': Icons.account_balance_wallet_rounded.codePoint,
      'color_value': 0xFF00B894,
      'note': null,
      'include_in_total': 1,
      'status': 'available',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  // ─── CRUD ────────────────────────────────────────────────────────────────────

  // Adding, changing and removing a transaction also moves its account's
  // balance, in the same database transaction. Callers must not adjust it.

  Future<int> insertTransaction(TransactionModel tx, {int? goalId}) async {
    final db = await database;
    final id = await db.transaction((txn) async {
      final wallet = await _walletNamed(txn, tx.walletName);
      final applies = wallet != null && BalanceRules.movesBalance(tx, wallet);
      final map = tx.toMap()
        ..['created_at'] = DateTime.now().toIso8601String()
        ..['balance_applied'] = applies ? 1 : 0;
      if (goalId != null) map['goal_id'] = goalId;
      final id = await txn.insert(_tableName, map,
          conflictAlgorithm: ConflictAlgorithm.replace);
      if (applies) await _addToBalance(txn, tx.walletName, tx.signedAmount);
      return id;
    });
    balanceRevision.value++;
    return id;
  }

  Future<int> updateTransaction(TransactionModel tx) async {
    final db = await database;
    final count = await db.transaction((txn) async {
      final rows =
          await txn.query(_tableName, where: 'id = ?', whereArgs: [tx.id]);
      if (rows.isEmpty) return 0;
      final old = TransactionModel.fromMap(rows.first);
      final applied = _balanceApplied(rows.first);
      var applies = applied;
      if (tx.walletName != old.walletName) {
        final wallet = await _walletNamed(txn, tx.walletName);
        applies = wallet != null && BalanceRules.movesBalance(tx, wallet);
      }
      if (applied) {
        await _addToBalance(txn, old.walletName, -old.signedAmount);
      }
      if (applies) await _addToBalance(txn, tx.walletName, tx.signedAmount);
      await _syncGoalSaving(txn, rows.first, tx);
      return txn.update(
        _tableName,
        tx.toMap()..['balance_applied'] = applies ? 1 : 0,
        where: 'id = ?',
        whereArgs: [tx.id],
      );
    });
    balanceRevision.value++;
    return count;
  }

  Future<int> deleteTransaction(int id) => _deleteTransactions('id = ?', [id]);

  Future<void> deleteTransactionsByLendBorrowId(int lendBorrowId) =>
      _deleteTransactions('lend_borrow_id = ?', [lendBorrowId]);

  Future<void> deleteTransactionsByGoalId(int goalId) =>
      _deleteTransactions('goal_id = ?', [goalId]);

  Future<int> _deleteTransactions(String where, List<Object> args) async {
    final db = await database;
    final count = await db.transaction((txn) async {
      final rows =
          await txn.query(_tableName, where: where, whereArgs: args);
      for (final row in rows) {
        if (_balanceApplied(row)) {
          final old = TransactionModel.fromMap(row);
          await _addToBalance(txn, old.walletName, -old.signedAmount);
        }
        await _syncGoalSaving(txn, row, null);
      }
      return txn.delete(_tableName, where: where, whereArgs: args);
    });
    balanceRevision.value++;
    return count;
  }

  Future<List<TransactionModel>> getTransactionsByLendBorrowId(
      int lendBorrowId) async {
    final db = await database;
    final rows = await db.query(_tableName,
        where: 'lend_borrow_id = ?', whereArgs: [lendBorrowId], orderBy: 'id');
    return rows.map(TransactionModel.fromMap).toList();
  }

  static bool _balanceApplied(Map<String, Object?> row) =>
      (row['balance_applied'] as int? ?? 1) == 1;

  Future<WalletModel?> _walletNamed(DatabaseExecutor db, String name) async {
    if (name.isEmpty) return null;
    final rows = await db.query('wallets',
        where: 'name = ?', whereArgs: [name], orderBy: 'created_at', limit: 1);
    return rows.isEmpty ? null : WalletModel.fromMap(rows.first);
  }

  /// Does nothing when no account is called [name].
  Future<void> _addToBalance(
      DatabaseExecutor db, String name, double change) async {
    await db.rawUpdate(
      'UPDATE wallets SET balance = balance + ? WHERE id = '
      '(SELECT id FROM wallets WHERE name = ? ORDER BY created_at LIMIT 1)',
      [change, name],
    );
  }

  /// Keeps a goal's saved total in step when its savings transaction [row] is
  /// changed to [updated], or removed (null).
  Future<void> _syncGoalSaving(DatabaseExecutor db, Map<String, Object?> row,
      TransactionModel? updated) async {
    final goalId = row['goal_id'] as int?;
    if (goalId == null) return;
    final oldAmount = (row['amount'] as num).toDouble();
    const match = 'SELECT id FROM goal_savings '
        'WHERE goal_id = ? AND amount = ? AND date = ? LIMIT 1';
    final args = <Object>[goalId, oldAmount, row['date'] as String];
    if (updated == null) {
      await db.rawDelete('DELETE FROM goal_savings WHERE id = ($match)', args);
    } else {
      await db.rawUpdate(
        'UPDATE goal_savings SET amount = ?, date = ? WHERE id = ($match)',
        [updated.amount, updated.date.toIso8601String(), ...args],
      );
    }
    await db.rawUpdate(
      'UPDATE goals SET saved_amount = saved_amount + ? WHERE id = ?',
      [(updated?.amount ?? 0) - oldAmount, goalId],
    );
  }

  Future<void> clearAllTransactions() async {
    final db = await database;
    await db.delete(_tableName);
  }

  Future<void> clearAllLendBorrows() async {
    final db = await database;
    await db.delete('lend_borrow');
  }

  Future<void> clearAllGoals() async {
    final db = await database;
    await db.delete('goals');
    await db.delete('goal_savings');
  }

  Future<void> clearAllWallets() async {
    final db = await database;
    await db.delete('wallets', where: 'name != ?', whereArgs: ['Cash']);
    await db.rawUpdate(
        'UPDATE wallets SET balance = 0, bank = NULL, account_last4 = NULL, '
        'balance_updated_at = NULL WHERE name = ?',
        ['Cash']);
    await db.delete('wallet_transfers');
    // Cash may have been renamed or removed; never leave no account at all.
    final left = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM wallets')) ??
        0;
    if (left == 0) await _seedCashWallet(db);
  }

  // ─── Queries ─────────────────────────────────────────────────────────────────

  Future<List<TransactionModel>> getAllTransactions() async {
    final db = await database;
    final rows = await db.query(_tableName, orderBy: 'date DESC, id DESC');
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> getRecentTransactions({int limit = 10}) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> getTransactionsByMonth(
      int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final rows = await db.query(
      _tableName,
      where: "date >= ? AND date < ?",
      whereArgs: [start, end],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> getTransactionsByDateRange(
      DateTime from, DateTime to) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      where: "date >= ? AND date <= ?",
      whereArgs: [from.toIso8601String(), to.toIso8601String()],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> searchTransactions(String query) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      where: "title LIKE ? OR category LIKE ? OR note LIKE ?",
      whereArgs: ['%$query%', '%$query%', '%$query%'],
      orderBy: 'date DESC',
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  // ─── Aggregates ───────────────────────────────────────────────────────────────

  Future<double> getMonthlyIncome(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final result = await db.rawQuery(
      // Borrowed money and repayments are not income.
      "SELECT COALESCE(SUM(amount), 0) as total FROM $_tableName "
      "WHERE type = 'income' AND date >= ? AND date < ? "
      "AND (lend_borrow_id IS NULL) "
      "AND category NOT IN ('Lent', 'Borrowed')",
      [start, end],
    );
    return (result.first['total'] as num).toDouble();
  }

  Future<double> getMonthlyExpenses(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    // Exclude lend/borrow-linked transactions and Lent/Borrowed categories
    final result = await db.rawQuery(
      "SELECT COALESCE(SUM(amount), 0) as total FROM $_tableName "
      "WHERE type = 'expense' AND date >= ? AND date < ? "
      "AND (lend_borrow_id IS NULL) "
      "AND category NOT IN ('Lent', 'Borrowed')",
      [start, end],
    );
    return (result.first['total'] as num).toDouble();
  }

  /// Returns total real spending for the budget period.
  /// Excludes: income, lend/borrow-linked expenses, Lent & Borrowed categories.
  Future<double> getBudgetSpending(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final result = await db.rawQuery(
      "SELECT COALESCE(SUM(amount), 0) as total FROM $_tableName "
      "WHERE type = 'expense' AND date >= ? AND date < ? "
      "AND (lend_borrow_id IS NULL) "
      "AND category NOT IN ('Lent', 'Borrowed')",
      [start, end],
    );
    return (result.first['total'] as num).toDouble();
  }

  /// Returns per-category real spending for the budget period.
  /// Same exclusion rules as [getBudgetSpending].
  Future<Map<String, double>> getBudgetCategorySpending(
      int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final results = await db.rawQuery(
      "SELECT category, COALESCE(SUM(amount), 0) as total FROM $_tableName "
      "WHERE type = 'expense' AND date >= ? AND date < ? "
      "AND (lend_borrow_id IS NULL) "
      "AND category NOT IN ('Lent', 'Borrowed') "
      "GROUP BY category",
      [start, end],
    );
    return {
      for (final row in results)
        row['category'] as String: (row['total'] as num).toDouble()
    };
  }

  Future<double> getTodaySpending() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toIso8601String();
    final end = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    // Exclude lend/borrow-linked transactions and Lent/Borrowed categories
    final result = await db.rawQuery(
      "SELECT COALESCE(SUM(amount), 0) as total FROM $_tableName "
      "WHERE type = 'expense' AND date >= ? AND date < ? "
      "AND (lend_borrow_id IS NULL) "
      "AND category NOT IN ('Lent', 'Borrowed')",
      [start, end],
    );
    return (result.first['total'] as num).toDouble();
  }

  Future<Map<String, double>> getCategoryTotals(
      TransactionType type, int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final results = await db.rawQuery(
      "SELECT category, SUM(amount) as total FROM $_tableName WHERE type = ? AND date >= ? AND date < ? GROUP BY category ORDER BY total DESC",
      [type.name, start, end],
    );
    return {
      for (final row in results)
        row['category'] as String: (row['total'] as num).toDouble()
    };
  }

  Future<List<Map<String, dynamic>>> getLast6MonthsSummary() async {
    final db = await database;
    final results = await db.rawQuery("""
      SELECT 
        strftime('%Y-%m', date) as month,
        type,
        SUM(amount) as total
      FROM $_tableName
      WHERE date >= datetime('now', '-6 months')
      GROUP BY month, type
      ORDER BY month ASC
    """);
    return results;
  }

  // ─── Categories ───────────────────────────────────────────────────────────

  Future<List<AppCategory>> getAllCategories() async {
    final db = await database;
    final rows = await db.query('categories', orderBy: 'sort_order, id');
    return rows.map(AppCategory.fromMap).toList();
  }

  Future<int> insertCategory(AppCategory c) async {
    final db = await database;
    final next = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COALESCE(MAX(sort_order), -1) + 1 FROM categories')) ??
        0;
    final map = c.toMap(sortOrder: next)..remove('id');
    return db.insert('categories', map);
  }

  /// Saves [updated] over [old]. A new name is carried over to the
  /// transactions (and budget lines) that used the old one, so nothing
  /// ends up filed under a category that no longer exists.
  Future<void> updateCategory(AppCategory old, AppCategory updated) async {
    final db = await database;
    await db.transaction((txn) async {
      final map = updated.toMap()..remove('id');
      if (old.id != null) {
        await txn
            .update('categories', map, where: 'id = ?', whereArgs: [old.id]);
      } else {
        await txn.update('categories', map,
            where: 'name = ? AND type = ?',
            whereArgs: [old.name, old.type.name]);
      }
      // Only a rename is carried over: a transaction's own type (and so
      // every balance) never changes because its category did.
      if (old.name != updated.name && old.type == updated.type) {
        await txn.update(
          _tableName,
          {'category': updated.name},
          where: 'category = ? AND type = ?',
          whereArgs: [old.name, old.type.name],
        );
        if (old.type == CategoryType.expense) {
          await txn.update(
            'budget_categories',
            {'category_name': updated.name},
            where: 'category_name = ?',
            whereArgs: [old.name],
          );
        }
      }
    });
  }

  Future<void> deleteCategory(AppCategory c) async {
    final db = await database;
    if (c.id != null) {
      await db.delete('categories', where: 'id = ?', whereArgs: [c.id]);
    } else {
      await db.delete('categories',
          where: 'name = ? AND type = ?', whereArgs: [c.name, c.type.name]);
    }
  }

  Future<void> closeDatabase() async {
    final db = _db;
    if (db != null) {
      await db.close();
      _db = null;
    }
  }

  // ─── Goals CRUD ───────────────────────────────────────────────────────────────

  Future<int> insertGoal(GoalModel goal) async {
    final db = await database;
    final map = goal.toMap();
    return db.insert('goals', map,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> updateGoal(GoalModel goal) async {
    final db = await database;
    return db
        .update('goals', goal.toMap(), where: 'id = ?', whereArgs: [goal.id]);
  }

  Future<int> deleteGoal(int id) async {
    final db = await database;
    await db.delete('goal_savings', where: 'goal_id = ?', whereArgs: [id]);
    return db.delete('goals', where: 'id = ?', whereArgs: [id]);
  }

  /// How much of a goal's savings has a transaction that can be undone.
  Future<double> getGoalLinkedTotal(int goalId) async {
    final db = await database;
    final result = await db.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) as total FROM $_tableName '
        'WHERE goal_id = ?',
        [goalId]);
    return (result.first['total'] as num).toDouble();
  }

  Future<List<GoalModel>> getAllGoals() async {
    final db = await database;
    final rows = await db.query('goals', orderBy: 'created_at DESC');
    return rows.map(GoalModel.fromMap).toList();
  }

  Future<int> addGoalSavings(GoalSavingsEntry entry) async {
    final db = await database;
    final id = await db.insert('goal_savings', entry.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    // Update the goal's saved_amount
    await db.rawUpdate(
      'UPDATE goals SET saved_amount = saved_amount + ? WHERE id = ?',
      [entry.amount, entry.goalId],
    );
    return id;
  }

  Future<List<GoalSavingsEntry>> getGoalSavings(int goalId) async {
    final db = await database;
    final rows = await db.query(
      'goal_savings',
      where: 'goal_id = ?',
      whereArgs: [goalId],
      orderBy: 'date DESC',
    );
    return rows.map(GoalSavingsEntry.fromMap).toList();
  }

  // ─── Lend/Borrow CRUD ─────────────────────────────────────────────────────────

  Future<int> insertLendBorrow(LendBorrowModel entry) async {
    final db = await database;
    return db.insert('lend_borrow', entry.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> updateLendBorrow(LendBorrowModel entry) async {
    final db = await database;
    return db.update(
      'lend_borrow',
      entry.toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  Future<int> deleteLendBorrow(int id) async {
    final db = await database;
    return db.delete('lend_borrow', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<LendBorrowModel>> getAllLendBorrow() async {
    final db = await database;
    final rows = await db.query('lend_borrow', orderBy: 'created_at DESC');
    return rows.map(LendBorrowModel.fromMap).toList();
  }

  // ─── Wallets CRUD ──────────────────────────────────────────────────────────────

  Future<int> insertWallet(WalletModel wallet) async {
    final db = await database;
    return db.insert('wallets', wallet.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// A new name is carried over to everything filed under the old one.
  Future<int> updateWallet(WalletModel wallet) async {
    final db = await database;
    return db.transaction((txn) async {
      final before = await txn.query('wallets',
          columns: ['name'], where: 'id = ?', whereArgs: [wallet.id]);
      final count = await txn.update('wallets', wallet.toMap(),
          where: 'id = ?', whereArgs: [wallet.id]);
      if (before.isEmpty) return count;
      final oldName = before.first['name'] as String;
      if (oldName.isEmpty || oldName == wallet.name) return count;
      // Another account still using the old name keeps its entries.
      if (await _walletNamed(txn, oldName) != null) return count;
      for (final table in [_tableName, 'goals', 'lend_borrow', _draftsTable]) {
        await txn.update(table, {'wallet_name': wallet.name},
            where: 'wallet_name = ?', whereArgs: [oldName]);
      }
      return count;
    });
  }

  Future<int> deleteWallet(int id) async {
    final db = await database;
    await db.delete('wallet_transfers',
        where: 'from_wallet_id = ? OR to_wallet_id = ?', whereArgs: [id, id]);
    return db.delete('wallets', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<WalletModel>> getAllWallets() async {
    final db = await database;
    final rows = await db.query('wallets', orderBy: 'created_at ASC');
    return rows.map(WalletModel.fromMap).toList();
  }

  Future<int> insertWalletTransfer(WalletTransfer transfer) async {
    final db = await database;
    return db.insert('wallet_transfers', transfer.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<WalletTransfer>> getTransfersByWallet(int walletId) async {
    final db = await database;
    final rows = await db.query(
      'wallet_transfers',
      where: 'from_wallet_id = ? OR to_wallet_id = ?',
      whereArgs: [walletId, walletId],
      orderBy: 'date DESC',
    );
    return rows.map(WalletTransfer.fromMap).toList();
  }

  Future<List<WalletTransfer>> getAllTransfers() async {
    final db = await database;
    final rows = await db.query('wallet_transfers', orderBy: 'date DESC');
    return rows.map(WalletTransfer.fromMap).toList();
  }

  Future<double> getMonthlyTransfers() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1).toIso8601String();
    final end = DateTime(now.year, now.month + 1, 1).toIso8601String();
    final result = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) as total FROM wallet_transfers WHERE date >= ? AND date < ?',
      [start, end],
    );
    return (result.first['total'] as num).toDouble();
  }

  // ─── Budgets CRUD ─────────────────────────────────────────────────────────────

  Future<int> insertBudget(BudgetModel budget) async {
    final db = await database;
    final budgetId = await db.insert('budgets', budget.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    for (final cat in budget.categories) {
      await db.insert(
        'budget_categories',
        BudgetCategoryAllocation(
          budgetId: budgetId,
          categoryName: cat.categoryName,
          allocatedAmount: cat.allocatedAmount,
        ).toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return budgetId;
  }

  Future<int> updateBudget(BudgetModel budget) async {
    final db = await database;
    await db.update('budgets', budget.toMap(),
        where: 'id = ?', whereArgs: [budget.id]);
    await db.delete('budget_categories',
        where: 'budget_id = ?', whereArgs: [budget.id]);
    for (final cat in budget.categories) {
      await db.insert(
        'budget_categories',
        BudgetCategoryAllocation(
          budgetId: budget.id!,
          categoryName: cat.categoryName,
          allocatedAmount: cat.allocatedAmount,
        ).toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return budget.id!;
  }

  Future<void> deleteBudget(int id) async {
    final db = await database;
    await db
        .delete('budget_categories', where: 'budget_id = ?', whereArgs: [id]);
    await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<BudgetModel>> getAllBudgets() async {
    final db = await database;
    final budgetRows = await db.query('budgets', orderBy: 'created_at DESC');
    final List<BudgetModel> result = [];
    for (final row in budgetRows) {
      final id = row['id'] as int;
      final catRows = await db
          .query('budget_categories', where: 'budget_id = ?', whereArgs: [id]);
      final cats = catRows.map(BudgetCategoryAllocation.fromMap).toList();
      result.add(BudgetModel.fromMap(row, cats));
    }
    return result;
  }

  /// Returns the budget whose start_date falls in [year]/[month], or null.
  Future<BudgetModel?> getBudgetByMonth(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final budgetRows = await db.query(
      'budgets',
      where: 'start_date >= ? AND start_date < ?',
      whereArgs: [start, end],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (budgetRows.isEmpty) return null;
    final row = budgetRows.first;
    final id = row['id'] as int;
    final catRows = await db
        .query('budget_categories', where: 'budget_id = ?', whereArgs: [id]);
    final cats = catRows.map(BudgetCategoryAllocation.fromMap).toList();
    return BudgetModel.fromMap(row, cats);
  }

  /// Per-category real spending for an explicit year+month.
  Future<Map<String, double>> getBudgetCategorySpendingForMonth(
      int year, int month) async {
    return getBudgetCategorySpending(year, month);
  }

  /// Total real spending for an explicit year+month.
  Future<double> getBudgetSpendingForMonth(int year, int month) async {
    return getBudgetSpending(year, month);
  }

  /// The budget that applies to [year]/[month]: the one starting in that
  /// month, or else the most recent budget that started before it. Budgets
  /// therefore repeat every month until a newer one replaces them.
  Future<BudgetModel?> getEffectiveBudget(int year, int month) async {
    final db = await database;
    final end = DateTime(year, month + 1, 1).toIso8601String();
    final budgetRows = await db.query(
      'budgets',
      where: 'start_date < ?',
      whereArgs: [end],
      orderBy: 'start_date DESC, id DESC',
      limit: 1,
    );
    if (budgetRows.isEmpty) return null;
    final row = budgetRows.first;
    final id = row['id'] as int;
    final catRows = await db
        .query('budget_categories', where: 'budget_id = ?', whereArgs: [id]);
    final cats = catRows.map(BudgetCategoryAllocation.fromMap).toList();
    final budget = BudgetModel.fromMap(row, cats);
    // An empty budget records that the user removed it from that month on.
    if (budget.totalAmount <= 0 && cats.isEmpty) return null;
    return budget;
  }

  Future<BudgetModel?> getLatestBudget() async {
    final db = await database;
    // BUG 4 FIX: order by id DESC (creation order), not start_date DESC.
    // A budget with an older start_date (e.g. a historical entry) should not
    // displace a more recently created budget.
    final budgetRows = await db.query('budgets', orderBy: 'id DESC', limit: 1);
    if (budgetRows.isEmpty) return null;
    final row = budgetRows.first;
    final id = row['id'] as int;
    final catRows = await db
        .query('budget_categories', where: 'budget_id = ?', whereArgs: [id]);
    final cats = catRows.map(BudgetCategoryAllocation.fromMap).toList();
    return BudgetModel.fromMap(row, cats);
  }

  Future<void> clearAllBudgets() async {
    final db = await database;
    await db.delete('budget_categories');
    await db.delete('budgets');
  }

  // ─── SMS Drafts CRUD ────────────────────────────────────────────────────────────

  /// Inserts a draft, silently ignoring rows whose dedup_key already exists
  /// (i.e. the same bank SMS was already captured and is saved or dismissed).
  Future<int> insertSmsDraft(SmsDraftModel draft) async {
    final db = await database;
    return db.insert(_draftsTable, draft.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<int> updateSmsDraft(SmsDraftModel draft) async {
    final db = await database;
    return db.update(_draftsTable, draft.toMap(),
        where: 'id = ?', whereArgs: [draft.id]);
  }

  /// The original SMS body of the draft with [dedupKey], '' when it was
  /// saved without one, or null when there is no such draft.
  Future<String?> getSmsDraftOriginalBody(String dedupKey) async {
    final db = await database;
    final rows = await db.query(_draftsTable,
        columns: ['original_body'],
        where: 'dedup_key = ?',
        whereArgs: [dedupKey],
        limit: 1);
    if (rows.isEmpty) return null;
    return rows.first['original_body'] as String? ?? '';
  }

  /// Gives a draft saved without a date the message's date.
  Future<void> backfillDraftDate(String dedupKey, DateTime date) async {
    final db = await database;
    await db.update(
      _draftsTable,
      {'transaction_date': date.toIso8601String()},
      where: 'dedup_key = ? AND transaction_date IS NULL',
      whereArgs: [dedupKey],
    );
  }

  /// Fills in the original SMS body for an existing draft captured before
  /// original bodies were stored. Does nothing when already populated.
  Future<void> backfillOriginalBody(
      String dedupKey, String originalBody) async {
    if (originalBody.isEmpty) return;
    final db = await database;
    await db.update(
      _draftsTable,
      {
        'original_body': originalBody,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: "dedup_key = ? AND (original_body IS NULL OR original_body = '')",
      whereArgs: [dedupKey],
    );
  }

  Future<void> markDraftStatus(int id, SmsDraftStatus status) async {
    final db = await database;
    await db.update(
      _draftsTable,
      {'status': status.name, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<SmsDraftModel>> getSmsDrafts({SmsDraftStatus? status}) async {
    final db = await database;
    final rows = status == null
        ? await db.query(_draftsTable, orderBy: 'created_at DESC')
        : await db.query(_draftsTable,
            where: 'status = ?',
            whereArgs: [status.name],
            orderBy: 'created_at DESC');
    return rows.map(SmsDraftModel.fromMap).toList();
  }

  Future<int> countSmsDraftsByStatus(SmsDraftStatus status) async {
    final db = await database;
    final result = await db.rawQuery(
        'SELECT COUNT(*) as c FROM $_draftsTable WHERE status = ?',
        [status.name]);
    return (result.first['c'] as num).toInt();
  }

  Future<void> clearAllSmsDrafts() async {
    final db = await database;
    await db.delete(_draftsTable);
  }

  // ---- Investments (Grow) ----

  Future<void> _createInvestmentsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS investments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        name TEXT NOT NULL,
        symbol TEXT,
        quantity REAL NOT NULL,
        buy_price REAL NOT NULL,
        current_price REAL,
        price_updated_at TEXT,
        interest_rate REAL,
        start_date TEXT NOT NULL,
        maturity_date TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        logo_path TEXT
      )
    ''');
  }

  Future<List<Investment>> getAllInvestments() async {
    final db = await database;
    final rows = await db.query('investments', orderBy: 'created_at DESC');
    return rows.map(Investment.fromMap).toList();
  }

  Future<int> insertInvestment(Investment investment) async {
    final db = await database;
    return db.insert('investments', investment.toMap()..remove('id'));
  }

  Future<void> updateInvestment(Investment investment) async {
    final db = await database;
    await db.update('investments', investment.toMap(),
        where: 'id = ?', whereArgs: [investment.id]);
  }

  /// Saves fresh prices (and logos, where known) for several holdings in one go.
  Future<void> updateInvestmentPrices(Map<int, double> pricesById, DateTime at,
      {Map<int, String> logosById = const {}}) async {
    final db = await database;
    final batch = db.batch();
    pricesById.forEach((id, price) {
      batch.update(
        'investments',
        {
          'current_price': price,
          'price_updated_at': at.toIso8601String(),
          if (logosById[id] != null) 'logo_path': logosById[id],
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
    await batch.commit(noResult: true);
  }

  Future<void> deleteInvestment(int id) async {
    final db = await database;
    await db.delete('investments', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAllInvestments() async {
    final db = await database;
    await db.delete('investments');
  }
}
