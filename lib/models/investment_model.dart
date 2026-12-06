import 'package:flutter/material.dart';

/// The kinds of holding the Grow section tracks.
enum InvestmentType {
  stock,
  fixedDeposit,
  gold,
  unitTrust;

  String get label => switch (this) {
        InvestmentType.stock => 'Stocks',
        InvestmentType.fixedDeposit => 'Fixed deposits',
        InvestmentType.gold => 'Gold',
        InvestmentType.unitTrust => 'Unit trusts',
      };

  String get singular => switch (this) {
        InvestmentType.stock => 'Stock',
        InvestmentType.fixedDeposit => 'Fixed deposit',
        InvestmentType.gold => 'Gold',
        InvestmentType.unitTrust => 'Unit trust',
      };

  /// One line that says what you enter for this kind.
  String get blurb => switch (this) {
        InvestmentType.stock => 'Shares on the Colombo Stock Exchange',
        InvestmentType.fixedDeposit => 'Money locked in at a bank for a term',
        InvestmentType.gold => 'Gold you hold, by weight',
        InvestmentType.unitTrust => 'Units in a unit trust fund',
      };

  IconData get icon => switch (this) {
        InvestmentType.stock => Icons.show_chart_rounded,
        InvestmentType.fixedDeposit => Icons.account_balance_rounded,
        InvestmentType.gold => Icons.diamond_outlined,
        InvestmentType.unitTrust => Icons.pie_chart_outline_rounded,
      };

  /// What one unit is called in this kind.
  String get unitName => switch (this) {
        InvestmentType.stock => 'Shares',
        InvestmentType.fixedDeposit => 'Deposit',
        InvestmentType.gold => 'Weight (grams)',
        InvestmentType.unitTrust => 'Units',
      };

  String get priceName => switch (this) {
        InvestmentType.stock => 'Buy price per share',
        InvestmentType.fixedDeposit => 'Amount deposited',
        InvestmentType.gold => 'Buy price per gram',
        InvestmentType.unitTrust => 'Buy price per unit',
      };

  /// Price per unit is typed in by hand for these; stocks come from the CSE
  /// and deposits are worked out from the interest rate.
  bool get manualPrice =>
      this == InvestmentType.gold || this == InvestmentType.unitTrust;
}

class Investment {
  final int? id;
  final InvestmentType type;

  /// Company, bank, fund or "Gold".
  final String name;

  /// CSE symbol, stocks only (for example `LOLC.N0000`).
  final String? symbol;

  /// Shares, grams or units. Always 1 for a fixed deposit.
  final double quantity;

  /// Price paid per unit. For a fixed deposit this is the amount deposited.
  final double buyPrice;

  /// Latest known price per unit; null until one is fetched or entered.
  final double? currentPrice;
  final DateTime? priceUpdatedAt;

  /// Yearly interest rate in percent, fixed deposits only.
  final double? interestRate;
  final DateTime startDate;

  /// When a fixed deposit pays out.
  final DateTime? maturityDate;
  final String? note;
  final DateTime createdAt;

  /// Where the company logo lives on the exchange's image server, stocks only.
  final String? logoPath;

  const Investment({
    this.id,
    required this.type,
    required this.name,
    this.symbol,
    required this.quantity,
    required this.buyPrice,
    this.currentPrice,
    this.priceUpdatedAt,
    this.interestRate,
    required this.startDate,
    this.maturityDate,
    this.note,
    required this.createdAt,
    this.logoPath,
  });

  /// What was paid in.
  double get invested => quantity * buyPrice;

  /// Interest a fixed deposit has earned by [now], simple interest on the
  /// amount, stopping at maturity. Zero for anything else.
  double accruedInterest(DateTime now) {
    if (type != InvestmentType.fixedDeposit) return 0;
    final rate = interestRate ?? 0;
    var end = now;
    final maturity = maturityDate;
    if (maturity != null && maturity.isBefore(now)) end = maturity;
    final days = end.difference(startDate).inDays;
    if (days <= 0 || rate <= 0) return 0;
    return invested * rate / 100 * days / 365;
  }

  /// Worth today.
  double valueAt(DateTime now) {
    if (type == InvestmentType.fixedDeposit) {
      return invested + accruedInterest(now);
    }
    return quantity * (currentPrice ?? buyPrice);
  }

  double gainAt(DateTime now) => valueAt(now) - invested;

  /// Gain as a share of what was paid in, in percent.
  double gainPercentAt(DateTime now) =>
      invested <= 0 ? 0 : gainAt(now) / invested * 100;

  /// What a fixed deposit pays on its maturity date, if that is set.
  double? get maturityValue {
    final maturity = maturityDate;
    if (type != InvestmentType.fixedDeposit || maturity == null) return null;
    return invested + accruedInterest(maturity);
  }

  /// A stock or other holding has a price we have not looked up yet.
  bool get hasLivePrice => currentPrice != null;

  Investment copyWith({
    int? id,
    InvestmentType? type,
    String? name,
    String? symbol,
    double? quantity,
    double? buyPrice,
    double? currentPrice,
    DateTime? priceUpdatedAt,
    double? interestRate,
    DateTime? startDate,
    DateTime? maturityDate,
    String? note,
    DateTime? createdAt,
    String? logoPath,
  }) =>
      Investment(
        id: id ?? this.id,
        type: type ?? this.type,
        name: name ?? this.name,
        symbol: symbol ?? this.symbol,
        quantity: quantity ?? this.quantity,
        buyPrice: buyPrice ?? this.buyPrice,
        currentPrice: currentPrice ?? this.currentPrice,
        priceUpdatedAt: priceUpdatedAt ?? this.priceUpdatedAt,
        interestRate: interestRate ?? this.interestRate,
        startDate: startDate ?? this.startDate,
        maturityDate: maturityDate ?? this.maturityDate,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
        logoPath: logoPath ?? this.logoPath,
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'type': type.name,
        'name': name,
        'symbol': symbol,
        'quantity': quantity,
        'buy_price': buyPrice,
        'current_price': currentPrice,
        'price_updated_at': priceUpdatedAt?.toIso8601String(),
        'interest_rate': interestRate,
        'start_date': startDate.toIso8601String(),
        'maturity_date': maturityDate?.toIso8601String(),
        'note': note,
        'created_at': createdAt.toIso8601String(),
        'logo_path': logoPath,
      };

  factory Investment.fromMap(Map<String, dynamic> m) => Investment(
        id: m['id'] as int?,
        type: InvestmentType.values.firstWhere(
          (t) => t.name == m['type'],
          orElse: () => InvestmentType.stock,
        ),
        name: m['name'] as String,
        symbol: m['symbol'] as String?,
        quantity: (m['quantity'] as num).toDouble(),
        buyPrice: (m['buy_price'] as num).toDouble(),
        currentPrice: (m['current_price'] as num?)?.toDouble(),
        priceUpdatedAt: m['price_updated_at'] == null
            ? null
            : DateTime.tryParse(m['price_updated_at'] as String),
        interestRate: (m['interest_rate'] as num?)?.toDouble(),
        startDate: DateTime.parse(m['start_date'] as String),
        maturityDate: m['maturity_date'] == null
            ? null
            : DateTime.tryParse(m['maturity_date'] as String),
        note: m['note'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String),
        logoPath: m['logo_path'] as String?,
      );
}
