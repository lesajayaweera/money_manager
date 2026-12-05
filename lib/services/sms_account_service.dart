import 'package:flutter/material.dart';

import '../models/wallet_model.dart';
import 'database_service.dart';

/// Keeps one account (wallet) per bank account seen in bank SMS, the way
/// the bank itself sees it: "HNB Account", ending ••8254, with the balance
/// the bank last reported.
///
/// For each captured message it:
///   1. finds the wallet already linked to that bank + last 4 digits,
///   2. otherwise adopts a wallet the user made by hand for that bank
///      (e.g. a "HNB" bank wallet) so no duplicate appears,
///   3. otherwise creates a new account,
/// and then sets the balance from the message's "Avl Bal" when the message
/// is newer than the last one used.
class SmsAccountService {
  SmsAccountService._();

  static final DatabaseService _db = DatabaseService.instance;

  /// Colours for new accounts, so two banks don't look the same.
  static const List<int> _palette = [
    0xFF0984E3, // blue
    0xFF6C5CE7, // purple
    0xFFE17055, // orange
    0xFF00B894, // green
    0xFFE84393, // pink
    0xFFFDAA3D, // yellow
  ];

  /// Returns the account [bank] / [last4] belongs to (creating or updating
  /// it as needed) and whether anything was written. Returns a null wallet
  /// when [bank] is empty.
  static Future<({WalletModel? wallet, bool changed})> linkAccount({
    required String bank,
    String? last4,
    double? balance,
    DateTime? at,
    bool isCard = false,
  }) async {
    final b = bank.trim();
    if (b.isEmpty) return (wallet: null, changed: false);
    final digits = (last4 ?? '').trim();
    final when = at ?? DateTime.now();

    final wallets = await _db.getAllWallets();
    final linkedCount = wallets.where((w) => _sameBank(w.bank, b)).length;

    // No account number and several accounts at this bank: we can't tell
    // which one it is, so file it under the most recently active one and
    // leave every balance alone.
    if (digits.isEmpty && linkedCount > 1) {
      final linked = wallets.where((w) => _sameBank(w.bank, b)).toList()
        ..sort((x, y) => (y.balanceUpdatedAt ?? DateTime(0))
            .compareTo(x.balanceUpdatedAt ?? DateTime(0)));
      return (wallet: linked.first, changed: false);
    }

    var wallet = _findLinked(wallets, b, digits);
    var changed = false;

    if (wallet == null) {
      final adopted = _findManual(wallets, b);
      if (adopted != null) {
        wallet = adopted.copyWith(
          bank: b,
          accountLast4: digits.isEmpty ? null : digits,
        );
        await _db.updateWallet(wallet);
        changed = true;
      }
    } else if (digits.isNotEmpty && (wallet.accountLast4 ?? '').isEmpty) {
      // First message that shows the account digits.
      wallet = wallet.copyWith(accountLast4: digits);
      await _db.updateWallet(wallet);
      changed = true;
    }

    if (wallet == null) {
      final created = WalletModel(
        name: _uniqueName(wallets, b, digits, isCard),
        type: isCard ? WalletType.card : WalletType.bankAccount,
        balance: balance ?? 0,
        iconCodePoint: isCard
            ? Icons.credit_card_rounded.codePoint
            : Icons.account_balance_rounded.codePoint,
        colorValue: _palette[_bankIndex(wallets) % _palette.length],
        note: 'Added from bank SMS',
        createdAt: DateTime.now(),
        bank: b,
        accountLast4: digits.isEmpty ? null : digits,
        balanceUpdatedAt: balance != null ? when : null,
      );
      final id = await _db.insertWallet(created);
      return (wallet: created.copyWith(id: id), changed: true);
    }

    if (balance != null) {
      final last = wallet.balanceUpdatedAt;
      if (last == null || !when.isBefore(last)) {
        wallet = wallet.copyWith(balance: balance, balanceUpdatedAt: when);
        await _db.updateWallet(wallet);
        changed = true;
      }
    }
    return (wallet: wallet, changed: changed);
  }

  static bool _sameBank(String? a, String b) =>
      a != null && a.trim().toLowerCase() == b.toLowerCase();

  /// Wallet already linked to this bank account. When the message has no
  /// digits, the bank's only linked account is used.
  static WalletModel? _findLinked(
      List<WalletModel> wallets, String bank, String last4) {
    final linked = wallets.where((w) => _sameBank(w.bank, bank)).toList();
    if (linked.isEmpty) return null;
    if (last4.isNotEmpty) {
      for (final w in linked) {
        if (w.accountLast4 == last4) return w;
      }
      // A linked account for this bank that never showed digits yet.
      final noDigits =
          linked.where((w) => (w.accountLast4 ?? '').isEmpty).toList();
      return noDigits.length == 1 ? noDigits.first : null;
    }
    return linked.length == 1 ? linked.first : null;
  }

  /// A wallet the user created for this bank before SMS linking existed:
  /// a bank/card wallet whose name mentions the bank and isn't linked yet.
  /// Only used when there is exactly one, to avoid guessing.
  static WalletModel? _findManual(List<WalletModel> wallets, String bank) {
    final norm = bank.toLowerCase();
    final candidates = wallets.where((w) {
      if ((w.bank ?? '').isNotEmpty) return false;
      if (w.type != WalletType.bankAccount && w.type != WalletType.card) {
        return false;
      }
      final words = w.name.toLowerCase().split(RegExp(r'[^a-z0-9]+'));
      return words.contains(norm);
    }).toList();
    return candidates.length == 1 ? candidates.first : null;
  }

  static String _uniqueName(List<WalletModel> wallets, String bank,
      String last4, bool isCard) {
    final base = isCard ? '$bank Card' : '$bank Account';
    final taken = wallets.map((w) => w.name.toLowerCase()).toSet();
    // Include the digits whenever we know them, so two accounts at the
    // same bank read "HNB Account 8254" and "HNB Account 68".
    final first = last4.isEmpty ? base : '$base $last4';
    if (!taken.contains(first.toLowerCase())) return first;
    if (last4.isNotEmpty && !taken.contains('$base $last4'.toLowerCase())) {
      return '$base $last4';
    }
    var n = 2;
    while (taken.contains('$base $n'.toLowerCase())) {
      n++;
    }
    return '$base $n';
  }

  /// Number of distinct banks already linked, used to pick a colour.
  static int _bankIndex(List<WalletModel> wallets) => wallets
      .map((w) => w.bank?.toLowerCase())
      .whereType<String>()
      .toSet()
      .length;
}
