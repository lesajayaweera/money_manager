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

  /// Path of the company logo on the exchange's image server, if it has one.
  final String? logoPath;
  final double? marketCap;

  const CseQuote({
    required this.symbol,
    required this.name,
    required this.price,
    required this.change,
    required this.changePercent,
    required this.previousClose,
    this.logoPath,
    this.marketCap,
  });

  /// The symbol without the share class, for example `LOLC`.
  String get ticker => symbol.split('.').first;
}

/// A director or officer of a company.
class CseOfficer {
  final String name;
  final String role;
  const CseOfficer({required this.name, required this.role});
}

/// Everything the exchange publishes about one listed company: today's
/// trading, how it has done over time, and who and what it is.
class CseCompany {
  final String symbol;
  final String name;
  final String? logoPath;

  // Trading.
  final double? price;
  final double? change;
  final double? changePercent;
  final double? previousClose;
  final double? marketCap;
  final double? high12;
  final double? low12;
  final double? allTimeHigh;
  final double? allTimeLow;
  final double? sharesTradedToday;
  final double? tradesToday;
  final double? sharesIssued;
  final String? listedOn;
  final String? isin;

  // Profile.
  final String? sector;
  final String? boardType;
  final String? established;
  final String? summary;
  final String? website;
  final String? email;
  final String? phone;
  final String? address;
  final String? auditors;
  final String? secretaries;
  final int directorCount;
  final List<CseOfficer> leaders;

  /// When this was fetched, so stale copies can be replaced.
  final DateTime fetchedAt;

  const CseCompany({
    required this.symbol,
    required this.name,
    required this.fetchedAt,
    this.logoPath,
    this.price,
    this.change,
    this.changePercent,
    this.previousClose,
    this.marketCap,
    this.high12,
    this.low12,
    this.allTimeHigh,
    this.allTimeLow,
    this.sharesTradedToday,
    this.tradesToday,
    this.sharesIssued,
    this.listedOn,
    this.isin,
    this.sector,
    this.boardType,
    this.established,
    this.summary,
    this.website,
    this.email,
    this.phone,
    this.address,
    this.auditors,
    this.secretaries,
    this.directorCount = 0,
    this.leaders = const [],
  });

  String get ticker => symbol.split('.').first;

  /// Whether the profile (what the company does, who runs it) was available.
  bool get hasProfile =>
      summary != null ||
      sector != null ||
      address != null ||
      leaders.isNotEmpty;
}

class CseException implements Exception {
  final String message;
  const CseException(this.message);
  @override
  String toString() => message;
}

/// Posts to a CSE endpoint, with optional form fields, and returns the
/// response body. Replaced in tests.
typedef CsePoster = Future<String> Function(String endpoint,
    [Map<String, String>? form]);

/// Reads prices from the Colombo Stock Exchange website.
///
/// The CSE has no published API; these are the public endpoints its own
/// website calls, so the format can change without notice. Everything that
/// reads a response is therefore forgiving, and a failure is reported as a
/// [CseException] rather than breaking the screen.
class CseService {
  static const String _base = 'https://www.cse.lk/api/';
  static const String _imageBase = 'https://cdn.cse.lk/cmt/';

  final CsePoster _post;
  CseService({CsePoster? post}) : _post = post ?? _httpPost;

  static Future<String> _httpPost(String endpoint,
      [Map<String, String>? form]) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .postUrl(Uri.parse('$_base$endpoint'))
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (form != null && form.isNotEmpty) {
        request.headers.contentType = ContentType(
            'application', 'x-www-form-urlencoded',
            charset: 'utf-8');
        request.write(Uri(queryParameters: form).query);
      }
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

  /// The address of a company logo, or null if it has none.
  static String? logoUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final clean = path.trim().replaceFirst(RegExp(r'^/+'), '');
    return '$_imageBase$clean';
  }

  /// Today's trading and the profile of one company. The trading figures are
  /// required; the profile is a bonus and a failure to get it is not an error.
  Future<CseCompany> fetchCompany(String symbol) async {
    final form = {'symbol': symbol};
    final info = _post('companyInfoSummery', form);
    final Future<String?> profile = _post('companyProfile', form)
        .then<String?>((b) => b)
        .catchError((Object _) => null);
    final infoBody = await info;
    final profileBody = await profile;
    return parseCompany(infoBody, profileBody, symbol: symbol);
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
        logoPath: _text(row['logoUrl']),
        marketCap: _num(row['marketCap']),
      ));
    }
    if (quotes.isEmpty) {
      throw const CseException('The exchange returned no prices');
    }
    return quotes;
  }

  static double? _num(Object? v) => v is num ? v.toDouble() : null;

  /// Reads the `companyInfoSummery` response, and the `companyProfile`
  /// response when there is one.
  static CseCompany parseCompany(String infoBody, String? profileBody,
      {required String symbol, DateTime? now}) {
    final info = _object(infoBody);
    final row = info?['reqSymbolInfo'];
    if (row is! Map) {
      throw const CseException('The exchange has no details for this company');
    }
    final profile = profileBody == null ? null : _object(profileBody);

    Map? about;
    final aboutRows = profile?['reqComSumInfo'];
    if (aboutRows is List && aboutRows.isNotEmpty && aboutRows.first is Map) {
      about = aboutRows.first as Map;
    }

    final summaries = <String>[];
    final summaryRows = profile?['infoCompanyBusinessSummary'];
    if (summaryRows is List) {
      for (final r in summaryRows) {
        final text = r is Map ? _text(r['body']) : null;
        if (text != null) summaries.add(text);
      }
    }

    final leaders = <CseOfficer>[];
    final top = profile?['topPosts'];
    if (top is List) {
      for (final r in top) {
        if (r is! Map) continue;
        final role = _text(r['designationOther']) ?? '';
        final name = _officerName(r['firstName'], r['lastName']);
        if (name != null) leaders.add(CseOfficer(name: name, role: role));
      }
    }
    final directors = profile?['infoCompanyDirector'];

    return CseCompany(
      symbol: _text(row['symbol']) ?? symbol,
      name: _text(row['name']) ?? symbol,
      fetchedAt: now ?? DateTime.now(),
      logoPath: _logoPath(info?['reqLogo']) ?? _logoPath(profile?['reqLogo']),
      price: _positive(row['lastTradedPrice']) ??
          _positive(row['closingPrice']) ??
          _positive(row['previousClose']),
      change: _num(row['change']),
      changePercent: _num(row['changePercentage']),
      previousClose: _positive(row['previousClose']),
      marketCap: _positive(row['marketCap']),
      high12: _positive(row['p12HiPrice']),
      low12: _positive(row['p12LowPrice']),
      allTimeHigh: _positive(row['allHiPrice']),
      allTimeLow: _positive(row['allLowPrice']),
      sharesTradedToday: _num(row['tdyShareVolume']),
      tradesToday: _num(row['tdyTradeVolume']),
      sharesIssued: _positive(row['quantityIssued']),
      listedOn: _text(row['issueDate']),
      isin: _text(row['isin']),
      sector: _text(about?['sector']),
      boardType: _text(about?['boardType']),
      established: _text(about?['established']),
      summary: summaries.isEmpty ? null : summaries.join('\n\n'),
      website: _text(about?['web']),
      email: _text(about?['email1']),
      phone: _text(about?['tel1']),
      address:
          _text(about?['registeredOffice']) ?? _text(about?['registerOffice']),
      auditors: _text(about?['auditors'])?.replaceFirst(RegExp(r',$'), ''),
      secretaries: _text(about?['secretaries']),
      directorCount: directors is List ? directors.length : 0,
      leaders: leaders,
    );
  }

  static Map? _object(String body) {
    try {
      final json = jsonDecode(body);
      return json is Map ? json : null;
    } on FormatException {
      return null;
    }
  }

  static String? _logoPath(Object? logo) =>
      logo is Map ? _text(logo['path']) : null;

  /// "A.(Non Independent Non-Executive Director) " + "Cabraal" becomes
  /// "A. Cabraal": the initials and surname, without the role in brackets.
  static String? _officerName(Object? first, Object? last) {
    final initials = _text(first)?.replaceAll(RegExp(r'\(.*?\)'), '').trim();
    final surname = _text(last);
    final name = [
      if (initials != null && initials.isNotEmpty) initials,
      if (surname != null) surname,
    ].join(' ');
    return name.isEmpty ? null : name;
  }

  /// Trimmed text with runs of whitespace collapsed; null when blank.
  static String? _text(Object? v) {
    if (v is! String) return null;
    final t = v.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
    return t.isEmpty ? null : t;
  }

  static double? _positive(Object? v) {
    final n = _num(v);
    return n == null || n <= 0 ? null : n;
  }
}
