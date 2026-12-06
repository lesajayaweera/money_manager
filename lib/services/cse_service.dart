import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One listed security with its latest price, as the Colombo Stock Exchange
/// reports it.
class CseQuote {
  /// Full CSE symbol such as `LOLC.N0000`.
  final String symbol;
  final String name;

  /// Last traded price, or the previous close when nothing has traded yet.
  final double price;
  final double change;
  final double changePercent;
  final double previousClose;

  const CseQuote({
    required this.symbol,
    required this.name,
    required this.price,
    required this.change,
    required this.changePercent,
    required this.previousClose,
  });

  /// The symbol without the share class, for example `LOLC`.
  String get ticker => symbol.split('.').first;
}

class CseException implements Exception {
  final String message;
  const CseException(this.message);
  @override
  String toString() => message;
}

/// Posts to a CSE endpoint and returns the response body. Replaced in tests.
typedef CsePoster = Future<String> Function(String endpoint);

/// Reads prices from the Colombo Stock Exchange website.
///
/// The CSE has no published API; these are the public endpoints its own
/// website calls, so the format can change without notice. Everything that
/// reads a response is therefore forgiving, and a failure is reported as a
/// [CseException] rather than breaking the screen.
class CseService {
  static const String _base = 'https://www.cse.lk/api/';

  final CsePoster _post;
  CseService({CsePoster? post}) : _post = post ?? _httpPost;

  static Future<String> _httpPost(String endpoint) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .postUrl(Uri.parse('$_base$endpoint'))
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw CseException('The exchange answered with ${response.statusCode}');
      }
      return await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
    } on SocketException {
      throw const CseException('No internet connection');
    } on TimeoutException {
      throw const CseException('The exchange took too long to answer');
    } on HandshakeException {
      throw const CseException('Could not make a secure connection');
    } finally {
      client.close(force: true);
    }
  }

  /// Every listed security and its latest price, one request.
  Future<List<CseQuote>> fetchAll() async {
    final body = await _post('tradeSummary');
    return parseTradeSummary(body);
  }

  /// Whether the market is open right now, or null if it cannot be told.
  Future<String?> marketStatus() async {
    try {
      final body = await _post('marketStatus');
      final json = jsonDecode(body);
      if (json is Map && json['status'] is String) {
        return json['status'] as String;
      }
    } on Object {
      return null;
    }
    return null;
  }

  /// Reads the `tradeSummary` response. Rows that are missing a symbol or any
  /// usable price are skipped rather than failing the whole list.
  static List<CseQuote> parseTradeSummary(String body) {
    final Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      throw const CseException('The exchange sent something unexpected');
    }
    final rows = json is Map ? json['reqTradeSummery'] : null;
    if (rows is! List) {
      throw const CseException('The exchange sent something unexpected');
    }
    final quotes = <CseQuote>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final symbol = row['symbol'];
      if (symbol is! String || symbol.isEmpty) continue;
      final previous = _num(row['previousClose']) ?? 0;
      var price = _num(row['price']) ?? 0;
      if (price <= 0) price = _num(row['closingPrice']) ?? 0;
      if (price <= 0) price = previous;
      if (price <= 0) continue;
      quotes.add(CseQuote(
        symbol: symbol,
        name: (row['name'] as String?)?.trim() ?? symbol,
        price: price,
        change: _num(row['change']) ?? 0,
        changePercent: _num(row['percentageChange']) ?? 0,
        previousClose: previous,
      ));
    }
    if (quotes.isEmpty) {
      throw const CseException('The exchange returned no prices');
    }
    return quotes;
  }

  static double? _num(Object? v) => v is num ? v.toDouble() : null;
}
