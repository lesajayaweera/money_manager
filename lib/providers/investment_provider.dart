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
  bool _refreshAgain = false;
  List<CseQuote> _listings = [];

  final Map<String, CseCompany> _companies = {};
  final Set<String> _companyLoading = {};
  final Map<String, String> _companyErrors = {};

  /// How long a company's details are reused before they are fetched again.
  static const Duration companyMaxAge = Duration(minutes: 10);

  List<Investment> get items => _items;
  bool get isLoading => _isLoading;
  bool get refreshing => _refreshing;

  /// Why the last price refresh failed, or null if it worked.
  String? get refreshError => _refreshError;

  /// When prices were last fetched in this run of the app.
  DateTime? get lastRefresh => _lastRefresh;

  /// Listed securities from the last fetch, for searching.
  List<CseQuote> get listings => _listings;

  /// What the exchange says about a company, once it has been fetched.
  CseCompany? company(String symbol) => _companies[symbol];
  bool companyLoading(String symbol) => _companyLoading.contains(symbol);
  String? companyError(String symbol) => _companyErrors[symbol];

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
  /// Returns true if the prices were fetched. Asking while a lookup is
  /// already running queues one more straight after it, so a stock added in
  /// the meantime is not left without a price.
  Future<bool> refreshPrices() async {
    if (_refreshing) {
      _refreshAgain = true;
      return false;
    }
    _refreshing = true;
    _refreshError = null;
    notifyListeners();
    var ok = false;
    try {
      final quotes = await _cse.fetchAll();
      _listings = quotes;
      final bySymbol = {for (final q in quotes) q.symbol: q};
      final now = DateTime.now();
      final prices = <int, double>{};
      final logos = <int, String>{};
      for (var n = 0; n < _items.length; n++) {
        final item = _items[n];
        final quote = item.symbol == null ? null : bySymbol[item.symbol];
        if (item.id == null || quote == null) continue;
        prices[item.id!] = quote.price;
        if (quote.logoPath != null) logos[item.id!] = quote.logoPath!;
        _items[n] = item.copyWith(
          currentPrice: quote.price,
          priceUpdatedAt: now,
          logoPath: quote.logoPath,
        );
      }
      _lastRefresh = now;
      ok = true;
      // Show the new prices before they are written to disk.
      notifyListeners();
      if (prices.isNotEmpty) {
        try {
          await _db.updateInvestmentPrices(prices, now, logosById: logos);
        } catch (_) {
          // The prices are already on screen; they are saved next time.
        }
      }
    } on CseException catch (e) {
      _refreshError = e.message;
    } catch (_) {
      _refreshError = 'Could not get prices';
    } finally {
      _refreshing = false;
      notifyListeners();
    }
    if (_refreshAgain) {
      _refreshAgain = false;
      return refreshPrices();
    }
    return ok;
  }

  /// Fetches prices unless they are already fresh. Used when Grow opens, on a
  /// timer while it is open and when the app comes back to the front.
  Future<void> refreshIfStale(
      {Duration maxAge = const Duration(seconds: 30)}) async {
    if (!hasStocks) return;
    final last = _lastRefresh;
    if (last != null && DateTime.now().difference(last) < maxAge) return;
    await refreshPrices();
  }

  /// Fetches the overview of one company, unless a recent copy is held.
  Future<void> loadCompany(String symbol, {bool force = false}) async {
    if (_companyLoading.contains(symbol)) return;
    final held = _companies[symbol];
    if (!force &&
        held != null &&
        DateTime.now().difference(held.fetchedAt) < companyMaxAge) {
      return;
    }
    _companyLoading.add(symbol);
    _companyErrors.remove(symbol);
    notifyListeners();
    try {
      _companies[symbol] = await _cse.fetchCompany(symbol);
    } on CseException catch (e) {
      _companyErrors[symbol] = e.message;
    } catch (_) {
      _companyErrors[symbol] = 'Could not get company details';
    } finally {
      _companyLoading.remove(symbol);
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
