import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/budget_model.dart';
import 'package:money_manager/models/goal_model.dart';
import 'package:money_manager/models/lend_borrow_model.dart';
import 'package:money_manager/models/transaction_model.dart';
import 'package:money_manager/models/wallet_model.dart';
import 'package:money_manager/providers/budget_provider.dart';
import 'package:money_manager/providers/goal_provider.dart';
import 'package:money_manager/providers/lend_borrow_provider.dart';
import 'package:money_manager/services/database_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Runs the real database code against a throwaway SQLite file.
void main() {
  final db = DatabaseService.instance;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<String> dbPath() async =>
      p.join(await getDatabasesPath(), 'money_manager.db');

  setUp(() async {
    await db.closeDatabase();
    await databaseFactory.deleteDatabase(await dbPath());
  });

  tearDownAll(() async {
    await db.closeDatabase();
    await databaseFactory.deleteDatabase(await dbPath());
  });

  Future<double> balance(String name) async =>
      (await db.getAllWallets()).firstWhere((w) => w.name == name).balance;

  Future<void> addWallet(String name, {DateTime? asOf, double amount = 0}) =>
      db.insertWallet(WalletModel(
        name: name,
        type: WalletType.bankAccount,
        balance: amount,
        iconCodePoint: 0,
        colorValue: 0,
        createdAt: DateTime.now(),
        balanceUpdatedAt: asOf,
      ));

  TransactionModel expense(double amount,
          {String wallet = 'Cash', String? sms, DateTime? date}) =>
      TransactionModel(
        title: 'Shopping',
        amount: amount,
        type: TransactionType.expense,
        category: 'Shopping',
        date: date ?? DateTime(2026, 12, 8, 12),
        walletName: wallet,
        smsBody: sms,
      );

  LendBorrowModel loan(double amount, {String wallet = 'Cash'}) =>
      LendBorrowModel(
        type: LendBorrowType.lent,
        personName: 'Nimal',
        amount: amount,
        date: DateTime(2026, 12, 1),
        dueDate: DateTime(2026, 12, 31),
        status: LendBorrowStatus.pending,
        walletName: wallet,
        createdAt: DateTime(2026, 12, 1),
      );

  test('a new install has an empty Cash account and no entries', () async {
    expect(await db.getAllTransactions(), isEmpty);
    final wallets = await db.getAllWallets();
    expect(wallets.map((w) => w.name), ['Cash']);
    expect(wallets.single.balance, 0);
  });

  test('adding, editing and deleting move the account balance', () async {
    await addWallet('Bank');
    final id = await db.insertTransaction(expense(1000));
    expect(await balance('Cash'), -1000);

    await db.updateTransaction(expense(400).copyWith(id: id));
    expect(await balance('Cash'), -400);

    await db.updateTransaction(expense(400, wallet: 'Bank').copyWith(id: id));
    expect(await balance('Cash'), 0);
    expect(await balance('Bank'), -400);

    await db.deleteTransaction(id);
    expect(await balance('Bank'), 0);
  });

  test('a bank message already in the balance is not counted twice', () async {
    await addWallet('HNB', asOf: DateTime(2026, 12, 8, 12), amount: 5000);
    final counted =
        await db.insertTransaction(expense(100, wallet: 'HNB', sms: 'text'));
    expect(await balance('HNB'), 5000);
    await db.deleteTransaction(counted);
    expect(await balance('HNB'), 5000);

    // One that happened after the balance was last reported does move it.
    final later = await db.insertTransaction(expense(100,
        wallet: 'HNB', sms: 'text', date: DateTime(2026, 12, 9)));
    expect(await balance('HNB'), 4900);
    await db.deleteTransaction(later);
    expect(await balance('HNB'), 5000);
  });

  test('renaming an account keeps its history', () async {
    final id = await db.insertTransaction(expense(250));
    final cash = (await db.getAllWallets()).single;
    await db.updateWallet(cash.copyWith(name: 'Pocket'));

    expect((await db.getAllTransactions()).single.walletName, 'Pocket');
    await db.deleteTransaction(id);
    expect(await balance('Pocket'), 0);
  });

  test('a repayment into another account is undone on that account', () async {
    await addWallet('Bank');
    final loans = LendBorrowProvider();
    await loans.addEntry(loan(5000));
    final entry = loans.entries.single;
    await loans.addRepayment(entry.id!, 2000, walletName: 'Bank');

    expect(loans.entries.single.walletName, 'Cash');
    expect(await balance('Cash'), -5000);
    expect(await balance('Bank'), 2000);

    await loans.deleteEntry(entry.id!);
    expect(await balance('Cash'), 0);
    expect(await balance('Bank'), 0);
    expect(await db.getAllTransactions(), isEmpty);
  });

  test('editing a loan updates its transactions, not just on a new amount',
      () async {
    await addWallet('Bank');
    final loans = LendBorrowProvider();
    await loans.addEntry(loan(5000));
    final entry = loans.entries.single;
    await loans.addRepayment(entry.id!, 1000);

    await loans.updateEntry(loans.entries.single
        .copyWith(personName: 'Kamal', walletName: 'Bank'));

    final titles = (await db.getAllTransactions()).map((t) => t.title);
    expect(titles, containsAll(['Lent to Kamal', 'Received from Kamal']));
    // The loan moved to Bank; the repayment stayed where it was received.
    expect(await balance('Bank'), -5000);
    expect(await balance('Cash'), 1000);
  });

  test('borrowed money and repayments are not income or spending', () async {
    final loans = LendBorrowProvider();
    await loans.addEntry(loan(900).copyWith(type: LendBorrowType.borrowed));
    await loans.addRepayment(loans.entries.single.id!, 100);
    expect(await db.getMonthlyIncome(2026, 12), 0);
    expect(await db.getMonthlyExpenses(2026, 12), 0);
  });

  group('goals', () {
    Future<GoalProvider> savedGoal() async {
      final goals = GoalProvider();
      addTearDown(goals.dispose);
      await goals.addGoal(GoalModel(
        name: 'Phone',
        targetAmount: 10000,
        savedAmount: 0,
        targetDate: DateTime(2027, 6, 1),
        categoryName: 'Other',
        createdAt: DateTime(2026, 12, 1),
      ));
      await goals.addSavings(
        GoalSavingsEntry(
            goalId: goals.goals.single.id!,
            amount: 1500,
            date: DateTime(2026, 12, 8, 9, 30)),
        goalName: 'Phone',
        walletName: 'Cash',
      );
      return goals;
    }

    test('deleting one can return the money', () async {
      final goals = await savedGoal();
      expect(await balance('Cash'), -1500);
      await goals.deleteGoal(goals.goals.single.id!, returnSavings: true);
      expect(await balance('Cash'), 0);
      expect(await db.getAllTransactions(), isEmpty);
    });

    test('or keep it recorded as spent', () async {
      final goals = await savedGoal();
      await goals.deleteGoal(goals.goals.single.id!);
      expect(await balance('Cash'), -1500);
      expect(await db.getAllTransactions(), hasLength(1));
    });

    test('deleting its savings transaction lowers the saved total', () async {
      await savedGoal();
      await db.deleteTransaction((await db.getAllTransactions()).single.id!);
      final goal = (await db.getAllGoals()).single;
      expect(goal.savedAmount, 0);
      expect(await db.getGoalSavings(goal.id!), isEmpty);
      expect(await balance('Cash'), 0);
    });
  });

  test('a removed budget does not come back from an earlier month', () async {
    await db.insertBudget(BudgetModel(
      totalAmount: 20000,
      startDate: DateTime(2026, 10, 1),
      categories: const [],
      createdAt: DateTime(2026, 10, 1).toIso8601String(),
    ));
    final budgets = BudgetProvider();
    await budgets.setSelectedMonth(DateTime(2026, 12));
    await budgets.setOverallLimit(0);

    expect(await db.getEffectiveBudget(2026, 12), isNull);
    expect(await db.getEffectiveBudget(2027, 1), isNull);
    expect((await db.getEffectiveBudget(2026, 11))?.totalAmount, 20000);

    await budgets.setOverallLimit(500);
    expect((await db.getEffectiveBudget(2026, 12))?.totalAmount, 500);
  });

  test('upgrading keeps balances, and old entries undo only what they did',
      () async {
    // The shape of the tables the upgrade touches, as version 20 left them.
    final old = await databaseFactory.openDatabase(
      await dbPath(),
      options: OpenDatabaseOptions(
        version: 20,
        onCreate: (d, _) async {
          await d.execute('''
            CREATE TABLE transactions (
              id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
              amount REAL NOT NULL, type TEXT NOT NULL,
              category TEXT NOT NULL, date TEXT NOT NULL, note TEXT,
              wallet_name TEXT NOT NULL DEFAULT 'Cash',
              lend_borrow_id INTEGER, sms_body TEXT,
              created_at TEXT NOT NULL DEFAULT (datetime('now')))''');
          await d.execute('''
            CREATE TABLE wallets (
              id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
              type TEXT NOT NULL, balance REAL NOT NULL DEFAULT 0,
              icon_code_point INTEGER NOT NULL, color_value INTEGER NOT NULL,
              note TEXT, include_in_total INTEGER NOT NULL DEFAULT 1,
              status TEXT NOT NULL DEFAULT 'available',
              created_at TEXT NOT NULL, bank TEXT, account_last4 TEXT,
              balance_updated_at TEXT)''');
          await d.execute('''
            CREATE TABLE goal_savings (
              id INTEGER PRIMARY KEY AUTOINCREMENT, goal_id INTEGER NOT NULL,
              amount REAL NOT NULL, date TEXT NOT NULL, note TEXT)''');
        },
      ),
    );
    await old.insert('wallets', {
      'name': 'Cash',
      'type': 'cash',
      'balance': -700.0,
      'icon_code_point': 0,
      'color_value': 0,
      'created_at': DateTime(2026, 12, 1).toIso8601String(),
    });
    Future<int> row(String title, double amount,
            {int? id,
            String type = 'expense',
            String? note,
            String? sms,
            String category = 'Other'}) =>
        old.insert('transactions', {
          if (id != null) 'id': id,
          'title': title,
          'amount': amount,
          'type': type,
          'category': category,
          'date': DateTime(2026, 12, 2).toIso8601String(),
          'note': note,
          'sms_body': sms,
        });
    // The five entries early versions created, the last one edited since.
    await row('Salary', 120000,
        id: 1, type: 'income', category: 'Salary', note: 'Monthly salary');
    await row('Freelance Work', 20000,
        id: 2, type: 'income', category: 'Freelance', note: 'Client project');
    await row('Electricity Bill', 2500, id: 3, category: 'Bills');
    await row('Transport', 300,
        id: 4, category: 'Transport', note: 'Auto rickshaw');
    final editedSample =
        await row('Food', 650, id: 5, category: 'Food', note: 'Lunch');
    final captured = await row('KEELLS', 300, sms: 'bank text');
    final typed = await row('Lunch', 700);
    // Looks like a sample but is the user's own, made later.
    final lookalike =
        await row('Food', 500, category: 'Food', note: 'Lunch');
    final saving = await row('Savings – Phone', 50, category: 'Goals');
    await old.insert('goal_savings', {
      'goal_id': 4,
      'amount': 50.0,
      'date': DateTime(2026, 12, 2).toIso8601String(),
    });
    await old.close();

    expect(await balance('Cash'), -700);
    expect(await db.getGoalLinkedTotal(4), 50);
    expect(
      (await db.getAllTransactions()).map((t) => t.id).toSet(),
      {editedSample, captured, typed, lookalike, saving},
    );

    // The captured entry never touched Cash, so removing it leaves it alone;
    // the typed one gives its money back.
    await db.deleteTransaction(captured);
    expect(await balance('Cash'), -700);
    await db.deleteTransaction(typed);
    expect(await balance('Cash'), 0);
  });
}
