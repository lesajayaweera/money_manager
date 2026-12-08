import '../models/transaction_model.dart';
import '../models/wallet_model.dart';

/// When saving money movement should change an account's balance.
class BalanceRules {
  BalanceRules._();

  /// True when [wallet]'s balance was set (by a bank message or by hand) at or
  /// after [date], so money that moved then is already counted in it.
  static bool alreadyCounted(WalletModel wallet, DateTime date) {
    final asOf = wallet.balanceUpdatedAt;
    return asOf != null && !date.isAfter(asOf);
  }

  /// Entries typed by the user always move the balance. Ones saved from a bank
  /// message don't when the balance already includes them.
  static bool movesBalance(TransactionModel tx, WalletModel wallet) =>
      !tx.hasSmsBody || !alreadyCounted(wallet, tx.date);
}
