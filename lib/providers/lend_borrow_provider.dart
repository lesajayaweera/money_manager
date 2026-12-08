import 'package:flutter/foundation.dart';
import '../models/lend_borrow_model.dart';
import '../models/transaction_model.dart';
import '../services/database_service.dart';

class LendBorrowProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;

  List<LendBorrowModel> _entries = [];
  bool _isLoading = false;
  String? _error;

  List<LendBorrowModel> get entries => _entries;
  bool get isLoading => _isLoading;
  String? get error => _error;

  List<LendBorrowModel> get lentEntries =>
      _entries.where((e) => e.isLent).toList();

  List<LendBorrowModel> get borrowedEntries =>
      _entries.where((e) => e.isBorrowed).toList();

  double get totalToReceive => lentEntries
      .where((e) => e.effectiveStatus != LendBorrowStatus.paid)
      .fold(0.0, (s, e) => s + (e.amount - e.accumulatedAmount).clamp(0.0, double.infinity));

  double get totalToPay => borrowedEntries
      .where((e) => e.effectiveStatus != LendBorrowStatus.paid)
      .fold(0.0, (s, e) => s + (e.amount - e.accumulatedAmount).clamp(0.0, double.infinity));

  Future<void> loadEntries() async {
    _setLoading(true);
    try {
      _entries = await _db.getAllLendBorrow();
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _setLoading(false);
    }
  }

  /// Adds a lend/borrow entry and records the matching transaction:
  /// • Lent money  → expense (money left your pocket)
  /// • Borrowed    → income  (money came into your pocket)
  /// If accumulatedAmount > 0, it also records the partial settlement immediately.
  Future<void> addEntry(LendBorrowModel entry) async {
    try {
      // 1. Insert the entry first (without transactionId yet)
      final entryId = await _db.insertLendBorrow(entry);

      // 2. Create the mirror transaction
      final tx = TransactionModel(
        title: entry.isLent
            ? 'Lent to ${entry.personName}'
            : 'Borrowed from ${entry.personName}',
        amount: entry.amount,
        type: entry.isLent ? TransactionType.expense : TransactionType.income,
        category: entry.isLent ? 'Lent' : 'Borrowed',
        date: entry.date,
        note: entry.note,
        walletName: entry.walletName ?? '',
        lendBorrowId: entryId,
      );
      final txId = await _db.insertTransaction(tx);

      // 3. Link transaction back to the lend/borrow entry
      final linked = entry.copyWith(id: entryId, transactionId: txId);
      await _db.updateLendBorrow(linked);
      _entries.insert(0, linked);

      // 4. If there is an accumulated amount, record it as a repayment immediately
      if (entry.accumulatedAmount > 0) {
        await _recordRepayment(linked, entry.accumulatedAmount, 'Initial repayment');
      }

      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Updates an existing lend/borrow entry and the transactions it made.
  /// A change to the amount paid back is recorded as a new repayment, into
  /// [repaymentWallet] when given, else the entry's own account.
  Future<void> updateEntry(LendBorrowModel entry,
      {String? repaymentWallet}) async {
    try {
      final existing = _entries.firstWhere(
        (e) => e.id == entry.id,
        orElse: () => entry,
      );
      final accumulatedDiff =
          entry.accumulatedAmount - existing.accumulatedAmount;

      // 1. Update the DB record
      await _db.updateLendBorrow(entry);
      final index = _entries.indexWhere((e) => e.id == entry.id);
      if (index != -1) {
        _entries[index] = entry;
        notifyListeners();
      }

      // 2. Bring its transactions in line with the new details
      await _syncLinkedTransactions(existing, entry);

      // 3. Record the change in what has been paid back
      if (accumulatedDiff != 0) {
        await _recordRepayment(
          entry,
          accumulatedDiff.abs(),
          accumulatedDiff > 0 ? 'Repayment update' : 'Repayment reversal',
          walletName: repaymentWallet,
          isReversal: accumulatedDiff < 0,
        );
      }
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _syncLinkedTransactions(
      LendBorrowModel existing, LendBorrowModel entry) async {
    if (entry.id == null) return;
    final type = entry.isLent ? TransactionType.expense : TransactionType.income;
    final category = entry.isLent ? 'Lent' : 'Borrowed';
    // Money only moves between accounts when the user picks a different one.
    final accountChanged =
        (existing.walletName ?? '') != (entry.walletName ?? '');
    final wordingChanged = existing.type != entry.type ||
        existing.personName != entry.personName;

    for (final tx in await _db.getTransactionsByLendBorrowId(entry.id!)) {
      if (tx.id == existing.transactionId) {
        await _db.updateTransaction(TransactionModel(
          id: tx.id,
          title: entry.isLent
              ? 'Lent to ${entry.personName}'
              : 'Borrowed from ${entry.personName}',
          amount: entry.amount,
          type: type,
          category: category,
          date: entry.date,
          note: entry.note,
          walletName: accountChanged ? entry.walletName ?? '' : tx.walletName,
          lendBorrowId: entry.id,
        ));
      } else if (wordingChanged) {
        // A repayment keeps its amount, date and account.
        final isReversal = tx.title.startsWith('Reversed');
        await _db.updateTransaction(tx.copyWith(
          title: _repaymentTitle(entry, isReversal),
          type: _repaymentType(entry, isReversal),
          category: category,
        ));
      }
    }
  }

  static String _repaymentTitle(LendBorrowModel entry, bool isReversal) {
    final name = entry.personName;
    if (entry.isLent) {
      return isReversal
          ? 'Reversed repayment from $name'
          : 'Received from $name';
    }
    return isReversal ? 'Reversed repayment to $name' : 'Repaid to $name';
  }

  /// Getting lent money back is money in; paying a debt is money out. A
  /// reversal is the opposite.
  static TransactionType _repaymentType(
      LendBorrowModel entry, bool isReversal) {
    final isIncome = entry.isLent ? !isReversal : isReversal;
    return isIncome ? TransactionType.income : TransactionType.expense;
  }

  Future<void> _recordRepayment(
    LendBorrowModel entry,
    double amount,
    String note, {
    String? walletName,
    bool isReversal = false,
  }) async {
    await _db.insertTransaction(TransactionModel(
      title: _repaymentTitle(entry, isReversal),
      amount: amount,
      type: _repaymentType(entry, isReversal),
      category: entry.isLent ? 'Lent' : 'Borrowed',
      date: DateTime.now(),
      note: note,
      walletName: walletName ?? entry.walletName ?? '',
      lendBorrowId: entry.id,
    ));
  }

  /// Adds a new repayment to the entry, into or out of [walletName]. The
  /// entry keeps the account the money first moved through.
  Future<void> addRepayment(int entryId, double amount,
      {String? walletName}) async {
    try {
      final entry = _entries.firstWhere((e) => e.id == entryId);
      await updateEntry(
        entry.copyWith(accumulatedAmount: entry.accumulatedAmount + amount),
        repaymentWallet: walletName,
      );
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Deletes an entry and its transactions, each of which gives back what it
  /// moved to the account it moved it from.
  Future<void> deleteEntry(int id) async {
    try {
      await _db.deleteTransactionsByLendBorrowId(id);
      await _db.deleteLendBorrow(id);
      _entries.removeWhere((e) => e.id == id);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> clearAllData() async {
    try {
      await _db.clearAllLendBorrows();
      _entries = [];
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
