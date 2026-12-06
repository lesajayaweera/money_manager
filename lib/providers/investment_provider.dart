import 'package:flutter/foundation.dart';

import '../models/investment_model.dart';
import '../services/cse_service.dart';
import '../services/database_service.dart';

/// Everything the Grow section holds, and the prices that keep it current.
class InvestmentProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  final CseService _cse;

  InvestmentProvider({CseService? cse}) : _cse = cse ?? CseService();

  List<Investment> _items = [];
  bool _isLoading = false;
  bool _refreshing = false;
  String? _refreshError;
  DateTime? _lastRefresh;
  List<CseQuote> _listings = [];

  List<Investment> get items => _items;
  bool get isLoading => _isLoading;
  bool get refreshing => _refreshing;

  /// Why the last price refresh failed, or null if it worked.
  String? get refreshError => _refreshError;

  /// When prices were last fetched in this run of the app.
  DateTime? get lastRefresh => _lastRefresh;

  /// Listed securities from the last fetch, for searching.
  List<CseQuote> get listings => _listings;

  bool get hasStocks => _items.any((i) => i.type == InvestmentType.stock);

  List<Investment> ofType(InvestmentType type) =>
      _items.where((i) => i.type == type).toList();

  double totalInvested() => _items.fold(0.0, (s, i) => s + i.invested);

  double totalValue(DateTime now) =>
      _items.fold(0.0, (s, i) => s + i.valueAt(now));

  double totalGain(DateTime now) => totalValue(now) - totalInvested();

  double totalGainPercent(DateTime now) {
    final invested = totalInvested();
    return invested <= 0 ? 0 : totalGain(now) / invested * 100;
  }

  double valueOfType(InvestmentType type, DateTime now) =>
      ofType(type).fold(0.0, (s, i) => s + i.valueAt(now));

  double investedInType(InvestmentType type) =>
      ofType(type).fold(0.0, (s, i) => s + i.invested);

  /// Puts holdings in place without touching the database, for tests.
  @visibleForTesting
  void seed(List<Investment> items) {
    _items = List.of(items);
    notifyListeners();
  }

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();
    try {
      _items = await _db.getAllInvestments();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> add(Investment investment) async {
    final id = await _db.insertInvestment(investment);
    _items.insert(0, investment.copyWith(id: id));
    notifyListeners();
  }

  Future<void> update(Investment investment) async {
    await _db.updateInvestment(investment);
    final i = _items.indexWhere((x) => x.id == investment.id);
    if (i != -1) {
      _items[i] = investment;
      notifyListeners();
    }
  }

  Future<void> delete(int id) async {
    await _db.deleteInvestment(id);
    _items.removeWhere((i) => i.id == id);
    notifyListeners();
  }

  /// Looks up today's price for every stock held, and for the stock search.
  /// Returns true if the prices were fetched.
  Future<bool> refreshPrices() async {
    if (_refreshing) return false;
    _refreshing = true;
    _refreshError = null;
    notifyListeners();
    try {
      final quotes = await _cse.fetchAll();
      _listings = quotes;
      final bySymbol = {for (final q in quotes) q.symbol: q};
      final now = DateTime.now();
      final updates = <int, double>{};
      for (var n = 0; n < _items.length; n++) {
        final item = _items[n];
        final quote = item.symbol == null ? null : bySymbol[item.symbol];
        if (item.id == null || quote == null) continue;
        updates[item.id!] = quote.price;
        _items[n] = item.copyWith(
          currentPrice: quote.price,
          priceUpdatedAt: now,
        );
      }
      if (updates.isNotEmpty) await _db.updateInvestmentPrices(updates, now);
      _lastRefresh = now;
      return true;
    } on CseException catch (e) {
      _refreshError = e.message;
      return false;
    } catch (_) {
      _refreshError = 'Could not get prices';
      return false;
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  /// Loads the list of listed securities if it has not been loaded yet.
  Future<void> ensureListings() async {
    if (_listings.isNotEmpty) return;
    await refreshPrices();
  }

  Future<void> clearAllData() async {
    await _db.clearAllInvestments();
    _items = [];
    notifyListeners();
  }
}
