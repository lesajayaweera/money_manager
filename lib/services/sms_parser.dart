import '../models/sms_draft_model.dart';
import '../models/transaction_model.dart';

/// The 5-stage result of examining one SMS.
enum SmsSkipReason { notBankSender, otpOrPromo, notTransaction, notRecognised }

/// Why a captured message might not be a real payment, so the person
/// decides instead of the app.
enum SmsDoubt {
  /// Reads like an offer or advert ("20% savings ... T&C Apply").
  promotion,

  /// Reads like a card statement or a payment-due reminder.
  reminder,

  /// No known bank layout and no words saying money moved.
  unclear,
}

/// Outcome of running a captured SMS through the on-device pipeline.
class SmsParseResult {
  /// True when the message yielded a usable draft.
  final bool matched;

  /// Normalised bank name (e.g. 'HNB'), or '' when unknown.
  final String bank;

  /// Merchant / description, pre-filled for the draft.
  final String title;

  final double amount;
  final TransactionType type;

  /// How the saved draft should become a transaction:
  /// income (cash added), expense (money outflow), or withdrawal (bank → cash).
  final DraftKind kind;

  final String category;
  final DateTime? transactionDate;

  /// Deterministic key shared by the native queue and the inbox catch-up scan
  /// so the same message never becomes two drafts.
  final String dedupKey;

  /// Keys this message would have had before keys included the message
  /// text. Used to recognise drafts saved by older versions.
  final List<String> legacyDedupKeys;

  /// Privacy-cleaned body (account/card/balance/phone digits stripped).
  final String redactedBody;

  /// The exact message body as received from the bank.
  final String originalBody;

  final SmsSkipReason? skipReason;

  /// Last 4 digits of the account or card the message is about, when the
  /// bank includes them (e.g. "1540***8254" → "8254").
  final String? accountLast4;

  /// Balance the bank reports after this transaction ("Avl Bal: ..."), when
  /// present.
  final double? availableBalance;

  /// True when the message is about a credit card rather than an account.
  final bool isCard;

  /// When the message happened: the date in the text, else when received.
  final DateTime? messageDate;

  const SmsParseResult._({
    required this.matched,
    this.bank = '',
    this.title = '',
    this.amount = 0,
    this.type = TransactionType.expense,
    this.kind = DraftKind.expense,
    this.category = 'Other',
    this.transactionDate,
    this.dedupKey = '',
    this.legacyDedupKeys = const [],
    this.redactedBody = '',
    this.originalBody = '',
    this.skipReason,
    this.accountLast4,
    this.availableBalance,
    this.isCard = false,
    this.messageDate,
  });

  factory SmsParseResult.skipped(SmsSkipReason reason) => SmsParseResult._(
        matched: false,
        skipReason: reason,
      );
}

/// Raw fields extracted by a bank-specific format parser.
class ParsedTransaction {
  final String? title;
  final double? amount;
  final TransactionType type;
  final DraftKind? kind;
  final String? category;
  final DateTime? date;
  final String? txnNo;

  const ParsedTransaction({
    this.title,
    this.amount,
    this.type = TransactionType.expense,
    this.kind,
    this.category,
    this.date,
    this.txnNo,
  });
}

/// One known SMS layout for a bank.
class BankSmsFormat {
  final String name;
  final RegExp header;
  final ParsedTransaction? Function(String body) extract;

  const BankSmsFormat({
    required this.name,
    required this.header,
    required this.extract,
  });
}

/// A bank: its sender ID(s) and the formats it sends.
class BankParserConfig {
  final String bank;
  final List<String> senderIds;
  final List<BankSmsFormat> formats;

  const BankParserConfig({
    required this.bank,
    required this.senderIds,
    this.formats = const [],
  });
}

/// On-device SMS pipeline: 5 stages, all local, zero network.
///
///   1. Sender check        — recognised SL bank/wallet sender?
///   2. OTP / promo block   — never turn an OTP into a transaction
///   3. Payment keywords    — does this describe a money movement?
///   4. Bank confirmation   — pick the matching bank's format parser
///   5. Redaction           — strip card/account/balance/phone digits
class SmsParser {
  static final List<BankParserConfig> _bankConfigs = [
    // ── HNB ────────────────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'HNB',
      senderIds: ['HNB', 'HNBSL', 'HNB-SL'],
      formats: [
        BankSmsFormat(
          name: 'HNB ATM Withdrawal e-Receipt',
          header: RegExp(r'ATM\s+Withdrawal', caseSensitive: false),
          extract: _extractHnbReceipt,
        ),
        BankSmsFormat(
          name: 'HNB SMS ALERT',
          header: RegExp(r'HNB\s+SMS\s+ALERT', caseSensitive: false),
          extract: _extractHnbAlert,
        ),
        BankSmsFormat(
          name: 'HNB money received',
          header: RegExp(r'You\s+received\s+LKR', caseSensitive: false),
          extract: _extractHnbReceived,
        ),
        BankSmsFormat(
          name: 'HNB account debit/credit',
          header: RegExp(r'(debit\s*ed|credited)\s+to\s+Ac\s*No',
              caseSensitive: false),
          extract: _extractHnbAccountAlert,
        ),
      ],
    ),

    // ── BOC (Bank of Ceylon) ───────────────────────────────────────────────────
    BankParserConfig(
      bank: 'BOC',
      senderIds: ['BOC', 'BOCSL', 'BOC-SL', 'BankofCeylon'],
      formats: [
        BankSmsFormat(
          name: 'BOC Transaction Alert',
          header: RegExp(
            r'(debited|credited|withdrawn|transfer|purchase|pos\b)',
            caseSensitive: false,
          ),
          extract: _extractBocAlert,
        ),
      ],
    ),

    // ── Sampath Bank ───────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'SAMPATH',
      senderIds: ['SAMPATH', 'SAMPATHBNK', 'SAMPATHBK', 'Sampath'],
      formats: [
        BankSmsFormat(
          name: 'Sampath Debit/Credit Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|atm)',
            caseSensitive: false,
          ),
          extract: _extractSampathAlert,
        ),
      ],
    ),

    // ── Commercial Bank ────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'Commercial Bank',
      senderIds: [
        'COMBANK',
        'CommercialBank',
        'Com Bank',
        'COMBANKSL',
        'CMBK',
        'Commercial Bank',
      ],
      formats: [
        BankSmsFormat(
          name: 'ComBank Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|pos\b|payment)',
            caseSensitive: false,
          ),
          extract: _extractComBankAlert,
        ),
      ],
    ),

    // ── Pan Asia Bank (PABC) ──────────────────────────────────────────────────
    BankParserConfig(
      bank: 'Pan Asia',
      senderIds: ['PABC', 'PanAsia', 'Pan Asia', 'PABCSL', 'Pan-Asia'],
      formats: [
        BankSmsFormat(
          name: 'Pan Asia Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|pos\b)',
            caseSensitive: false,
          ),
          extract: _extractPanAsiaAlert,
        ),
      ],
    ),

    // ── NTB (Nations Trust Bank) ───────────────────────────────────────────────
    BankParserConfig(
      bank: 'NTB',
      senderIds: ['NTB', 'NationsTrust', 'NTBSL'],
      formats: [
        BankSmsFormat(
          name: 'NTB Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|pos\b)',
            caseSensitive: false,
          ),
          extract: _extractGenericNamedAlert,
        ),
      ],
    ),

    // ── DFCC Bank ──────────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'DFCC',
      senderIds: ['DFCC', 'DFCCSL', 'DFCCBank'],
      formats: [
        BankSmsFormat(
          name: 'DFCC Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|pos\b)',
            caseSensitive: false,
          ),
          extract: _extractGenericNamedAlert,
        ),
      ],
    ),

    // ── NDB ────────────────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'NDB',
      senderIds: ['NDB', 'NDBSL', 'NDBBank'],
      formats: [
        BankSmsFormat(
          name: 'NDB Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|pos\b)',
            caseSensitive: false,
          ),
          extract: _extractGenericNamedAlert,
        ),
      ],
    ),

    // ── Seylan Bank ────────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'SEYLAN',
      senderIds: ['SEYLAN', 'SeylanBank', 'SEYLANSL'],
      formats: [
        BankSmsFormat(
          name: 'Seylan Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|pos\b)',
            caseSensitive: false,
          ),
          extract: _extractGenericNamedAlert,
        ),
      ],
    ),

    // ── LOLC ───────────────────────────────────────────────────────────────────
    BankParserConfig(
      bank: 'LOLC',
      senderIds: ['LOLC', 'LOLCFinance'],
      formats: [
        BankSmsFormat(
          name: 'LOLC Transaction Alert',
          header: RegExp(
            r'(debited|credited|transfer|purchase|withdrawal|payment)',
            caseSensitive: false,
          ),
          extract: _extractGenericNamedAlert,
        ),
      ],
    ),

    // ── Dialog Finance (savings accounts) ─────────────────────────────────────
    BankParserConfig(
      bank: 'Dialog Finance',
      senderIds: ['DF-Alert', 'DFAlert'],
      formats: [
        BankSmsFormat(
          name: 'Dialog Finance account alert',
          header: RegExp(
            r'of\s+LKR\s*[\d,.]+\s+was\s+performed|'
            r'LKR\s*[\d,.]+\s+.*?was\s+credited',
            caseSensitive: false,
          ),
          extract: _extractDialogFinanceAlert,
        ),
      ],
    ),
  ];

  /// Banks exposed in the whitelist UI; a dedicated parser config is added per
  /// bank as needed. Senders in this list but without a [BankParserConfig] are
  /// routed through the generic "Rs / LKR" fallback so they still capture.
  /// Extending capture support = adding a [BankParserConfig] entry above.
  static const List<String> presetSenders = [
    'HNB',
    'Commercial Bank',
    'BOC',
    'SAMPATH',
    'HSBC',
    'SEYLAN',
    'DFCC',
    'NDB',
    'NTB',
    'FRIMI',
    'Genie',
    'eZ Cash',
    'mCash',
    'LOLC',
    'LB Finance',
    'Pan Asia',
    'DF-Alert',
    // Alternate sender IDs used by the same banks in carrier networks
    'BOCSL',
    'SAMPATHBNK',
    'COMBANK',
    'PABC',
    'NTBSL',
    'DFCCSL',
    'NDBSL',
    'SEYLANSL',
    'HNBSL',
  ];

  static final RegExp _otpPattern = RegExp(
    r'\b(otp|one[- ]time\s*password|verification\s*(code|pin)|security\s*(code|pin)|auth\s*code)\b',
    caseSensitive: false,
  );

  /// Wording only adverts use. One of these is enough to call it a promotion.
  static final RegExp _promoStrong = RegExp(
    r'\bT\s*&\s*C\b|stop\s*ad\b|max\.?\s*disc|'
    r'\d+\s*%\s*(?:off|savings?|cash\s*back|discount|credit|debit)\b|'
    r'\bsavings?\s+on\b|\bvalid\s+(?:till|until|from)\b|\bshop\s+now\b|'
    r'\blucky\s+draw|\bpromo(?:tion|code)?\b|\bpayment\s+plans?\b|'
    r'\bsurvey\b|\bterms\s+(?:and|&)\s+conditions\s+apply',
    caseSensitive: false,
  );

  /// Wording adverts often use, but real alerts sometimes do too (a footer
  /// link, "reward points"). It takes two of these to call it a promotion.
  static final RegExp _promoWeak = RegExp(
    r'\boffers?\b|\bdiscounts?\b|\bcash\s*back\b|\brewards?\b|'
    r'\benjoy\b|\bsale\b|https?://|\bwww\.|bit\.ly|\bget\s+your\b|'
    r'\bregister\b|\bapply\s+now\b|\bfree\b',
    caseSensitive: false,
  );

  /// Card statements and payment-due reminders: no money moved.
  static final RegExp _reminderPattern = RegExp(
    r'minimum\s+(?:payment|due|amount)|statement\s+balance|billing\s+summary|'
    r'total\s+outstanding|\bdue\s+(?:date|by|on)\b|courtesy\s+notification|'
    r'if\s+already\s+(?:paid|settled)|e-?statement',
    caseSensitive: false,
  );

  /// Words that say money actually moved. A promotion or reminder that also
  /// says this is kept for the person to decide.
  static final RegExp _movedPattern = RegExp(
    r'\b(?:debited|credited|withdrawn|withdrawal|deducted|transferred|'
    r'refunded|reversed|reversal|spent|received)\b|'
    r'\bpaid\b|was\s+performed|was\s+used\s+for|'
    r'\bpurchase\s*(?:,|:|of\b|at\b|for\b)|pos\s*/\s*atm\s+transaction|'
    r'\btransfer\s+(?:debit|credit)\b|\bpayment\s+(?:of\s+(?:LKR|Rs)|made|received)\b',
    caseSensitive: false,
  );

  /// Reminder sign-offs like "Please ignore if already paid" don't mean
  /// a payment happened.
  static final RegExp _alreadyPaidNote = RegExp(
    r'(?:please\s+)?(?:ignore|disregard)[^.]*?if\s+already\s+(?:paid|settled)',
    caseSensitive: false,
  );

  static bool _looksPromotional(String body) {
    final strong = _promoStrong.allMatches(body).length;
    final weak = _promoWeak.allMatches(body).length;
    return strong > 0 || weak >= 2;
  }

  static bool _saysMoneyMoved(String body) =>
      _movedPattern.hasMatch(body.replaceAll(_alreadyPaidNote, ''));

  /// True for adverts and statement reminders that never say money moved.
  /// These are never turned into drafts.
  static bool isNotTransaction(String body) =>
      !_saysMoneyMoved(body) &&
      (_reminderPattern.hasMatch(body) || _looksPromotional(body));

  /// Why [body] from [sender] might not be a real payment, or null when it
  /// reads like an ordinary transaction alert. Works on drafts captured
  /// before this check existed too.
  static SmsDoubt? doubtFor({required String sender, required String body}) {
    if (_reminderPattern.hasMatch(body)) return SmsDoubt.reminder;
    if (_looksPromotional(body)) return SmsDoubt.promotion;
    if (_saysMoneyMoved(body)) return null;
    final config = _findBank(sender);
    final known = config?.formats.any((f) => f.header.hasMatch(body)) ?? false;
    return known ? null : SmsDoubt.unclear;
  }

  /// A one-time code: 4–8 digits standing alone, not an amount, date,
  /// time or masked account number.
  static final RegExp _otpCode = RegExp(
    r'(?<![\d,.\-/:+*Xx])(?<!(?:LKR|Rs\.?)\s*)\b\d{4,8}\b(?![\d,\-/:*Xx]|[.,]\d)',
    caseSensitive: false,
  );

  static final RegExp _paymentKeywordPattern = RegExp(
    r'withdrawal|purchase|debit|credit|credited|transfer|\btrf\b|salary|refund|'
    r'reversal|\bpaid\b|payment|pos\b|instal|deposit|fee|cashback|atm',
    caseSensitive: false,
  );

  /// Messages about a payment that did not happen.
  static final RegExp _failedPattern = RegExp(
    r'not\s+available\s+for\s+payment|insufficient\s+(funds|balance)|'
    r'\b(declined|unsuccessful|failed)\b|'
    r'(was|has\s+been)\s+(rejected|cancelled|canceled)|'
    r'could\s+not\s+be\s+(processed|completed)',
    caseSensitive: false,
  );

  /// Money coming back; never treated as a failed payment.
  static final RegExp _reversalPattern = RegExp(
    r'revers|refund',
    caseSensitive: false,
  );

  static final RegExp _lkrSuffixAmount = RegExp(
    r'([\d,]+(?:\.\d{2})?)\s*LKR',
    caseSensitive: false,
  );
  static final RegExp _rsPrefixAmount = RegExp(
    r'Rs\.?\s*([\d,]+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final RegExp _genericDate = RegExp(
    r'(\d{2})\.(\d{2})\.(\d{2})',
  );
  static final RegExp _genericTime = RegExp(r'(\d{2}):(\d{2})');

  static SmsParseResult parse({
    required String sender,
    required String body,
    required DateTime receivedAt,
    DateTime? altReceivedAt,
  }) {
    final config = _findBank(sender);
    if (config == null) {
      return SmsParseResult.skipped(SmsSkipReason.notBankSender);
    }
    return _parseMessage(
      config: config,
      sender: sender,
      body: body,
      receivedAt: receivedAt,
      altReceivedAt: altReceivedAt,
    );
  }

  static SmsParseResult parseIgnoringWhitelist({
    required String sender,
    required String body,
    required DateTime receivedAt,
    DateTime? altReceivedAt,
  }) {
    final config = _findBank(sender);
    final resolved = config ??
        BankParserConfig(
          bank: bankNameForSender(sender) ??
              (sender.trim().isEmpty ? 'Unknown' : sender.trim()),
          senderIds: const [],
        );
    return _parseMessage(
      config: resolved,
      sender: sender,
      body: body,
      receivedAt: receivedAt,
      altReceivedAt: altReceivedAt,
    );
  }

  /// [receivedAt] should be when the bank sent the message (the SMS
  /// service-centre time), which the live receiver and the inbox scan both
  /// report the same way. [altReceivedAt] is the phone's own receive time,
  /// only used to recognise drafts saved by older versions.
  static SmsParseResult _parseMessage({
    required BankParserConfig config,
    required String sender,
    required String body,
    required DateTime receivedAt,
    DateTime? altReceivedAt,
  }) {
    // Banks append warnings like "*DO NOT SHARE ACCOUNT DETAILS /OTP*" to
    // real alerts; that mention of OTP mustn't make us skip them.
    final screened = body.replaceAll(
        RegExp(r'do\s+not\s+share[^\n]*?otp\*?', caseSensitive: false), '');
    // An OTP message carries a code; a real alert that only warns "never
    // share your OTP" (HNB adds this in Sinhala and Tamil) has none.
    if (_otpPattern.hasMatch(screened) && _otpCode.hasMatch(screened)) {
      return SmsParseResult.skipped(SmsSkipReason.otpOrPromo);
    }

    // Adverts and statement reminders quote amounts ("bills over
    // Rs.5,000", "Minimum Due Rs. 12,000") but move no money. Only when
    // they also say money moved are they kept, flagged for the person.
    final moved = _saysMoneyMoved(body);
    if (!moved && _reminderPattern.hasMatch(body)) {
      return SmsParseResult.skipped(SmsSkipReason.notTransaction);
    }
    if (!moved && _looksPromotional(body)) {
      return SmsParseResult.skipped(SmsSkipReason.otpOrPromo);
    }

    // A payment that didn't go through ("Sufficient funds are not
    // available", "declined", ...) moved no money.
    if (_failedPattern.hasMatch(body) && !_reversalPattern.hasMatch(body)) {
      return SmsParseResult.skipped(SmsSkipReason.notTransaction);
    }

    BankSmsFormat? format;
    for (final f in config.formats) {
      if (f.header.hasMatch(body)) {
        format = f;
        break;
      }
    }

    // A known bank layout is a transaction even without a payment word
    // (e.g. "HNB SMS ALERT:INTERNET" for online purchases).
    if (format == null && !_paymentKeywordPattern.hasMatch(body)) {
      return SmsParseResult.skipped(SmsSkipReason.notTransaction);
    }

    ParsedTransaction? parsed = format?.extract(body);
    parsed ??= _tryGeneric(sender, body);

    if (parsed?.amount == null) {
      return SmsParseResult.skipped(SmsSkipReason.notRecognised);
    }

    final type = parsed!.type;
    final kind = parsed.kind ?? _classify(body, type);
    final category = parsed.category ?? _guessCategory(body, type, kind);
    final dedupKey = _buildDedupKey(
      bank: config.bank,
      sender: sender,
      parsed: parsed,
      receivedAt: receivedAt,
      body: body,
    );
    final legacyKeys = parsed.txnNo?.isNotEmpty == true
        ? const <String>[]
        : <String>{
            for (final at in [
              receivedAt,
              if (altReceivedAt != null) altReceivedAt
            ])
              _legacyDedupKey(
                  bank: config.bank,
                  sender: sender,
                  parsed: parsed,
                  receivedAt: at),
          }.toList();

    final redacted = redactSmsBody(body);

    return SmsParseResult._(
      matched: true,
      bank: config.bank,
      title: parsed.title?.isNotEmpty == true ? parsed.title! : config.bank,
      amount: parsed.amount!,
      type: type,
      kind: kind,
      category: category,
      transactionDate: parsed.date,
      dedupKey: dedupKey,
      legacyDedupKeys: legacyKeys,
      redactedBody: redacted,
      originalBody: body,
      accountLast4: extractAccountLast4(body),
      availableBalance: extractAvailableBalance(body),
      isCard: isCardMessage(body),
      messageDate: parsed.date ?? receivedAt,
    );
  }

  // ── Account details (read before redaction) ──────────────────────────────────

  static final RegExp _maskedNumber =
      // HNB masks some accounts down to two digits: "12345XXXXX68".
      RegExp(r'(?<![\w])\d{0,6}(?:[*Xx#]{2,}\d{2,4}|\.{2,}\d{3,4})(?![\w])');
  static final RegExp _labelledNumber = RegExp(
    r'(?:a/c|acc(?:ount)?|acct|card)\s*(?:no\.?|number|ending(?:\s+with)?)?\s*[:#\-]?\s*(\d{4,})',
    caseSensitive: false,
  );

  /// Last 4 digits of the account or card in [body], or null when the bank
  /// didn't include one. Masked forms like "1540***8254", "XXXX1234" and
  /// "A/C 0012345678" are all understood.
  static String? extractAccountLast4(String body) {
    final masked = _maskedNumber.firstMatch(body);
    if (masked != null) {
      final digits = masked.group(0)!.replaceAll(RegExp(r'\D'), '');
      // Use the digits after the mask, which are the last ones.
      final tail = RegExp(r'\d+$').firstMatch(masked.group(0)!)?.group(0);
      final last = tail ?? digits;
      if (last.length >= 2) {
        return last.length > 4 ? last.substring(last.length - 4) : last;
      }
    }
    final labelled = _labelledNumber.firstMatch(body);
    if (labelled != null) {
      final d = labelled.group(1)!;
      return d.substring(d.length - 4);
    }
    return null;
  }

  static final RegExp _balancePattern = RegExp(
    r'(?:\bAv(?:ai)?l(?:able)?\.?\s*Bal(?:ance)?|\bAv\.\s*Bal|\bA/C\s*Bal(?:ance)?|\bBalance|\bBal)'
    r'\.?\s*(?:is)?\s*[:\-]?\s*(?:LKR|Rs\.?)?\s*(-?[\d,]+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  /// Balance after the transaction as reported in [body], or null.
  static double? extractAvailableBalance(String body) {
    final m = _balancePattern.firstMatch(body);
    if (m == null) return null;
    return _parseAmount(m.group(1)!);
  }

  /// True when [body] is about a credit card.
  static bool isCardMessage(String body) =>
      RegExp(r'credit\s*card', caseSensitive: false).hasMatch(body);

  // ── Bank discovery ───────────────────────────────────────────────────────────

  static BankParserConfig? _findBank(String sender) {
    if (sender.trim().isEmpty) return null;
    final normalized = sender.toLowerCase().trim();
    for (final config in _bankConfigs) {
      for (final id in config.senderIds) {
        final entry = id.toLowerCase().trim();
        if (normalized == entry ||
            normalized.contains(entry) ||
            entry.contains(normalized)) {
          return config;
        }
      }
    }
    // Sender is a bank/wallet we recognise (user whitelisted it) but have no
    // dedicated format for yet — build a virtual config so the generic
    // "Rs / LKR" fallback can still turn it into a draft.
    for (final preset in presetSenders) {
      final entry = preset.toLowerCase().trim();
      if (normalized == entry ||
          normalized.contains(entry) ||
          entry.contains(normalized)) {
        return BankParserConfig(bank: preset, senderIds: [preset]);
      }
    }
    return null;
  }

  static bool isWhitelistedSender(String sender) => _findBank(sender) != null;

  /// Bank names exactly as captured SMS report them, so an account the user
  /// links to one of these receives that bank's messages.
  static List<String> get bankNames {
    final names = <String>[];
    for (final c in _bankConfigs) {
      if (!names.contains(c.bank)) names.add(c.bank);
    }
    for (final p in presetSenders) {
      final bank = _findBank(p)?.bank ?? p;
      if (!names.contains(bank)) names.add(bank);
    }
    return names;
  }

  /// True when [sender] matches one of the known bank/wallet sender IDs.
  static bool isKnownBankSender(String sender) =>
      bankNameForSender(sender) != null;

  /// Returns the canonical preset bank name for a detected inbox sender, or
  /// null when the sender doesn't look like a known bank.
  static String? bankNameForSender(String sender) {
    if (sender.trim().isEmpty) return null;
    final normalized = sender.toLowerCase().trim();
    for (final preset in presetSenders) {
      final entry = preset.toLowerCase().trim();
      if (normalized == entry ||
          normalized.contains(entry) ||
          entry.contains(normalized)) {
        return preset;
      }
    }
    return null;
  }

  // ── Stage 4 parsers ──────────────────────────────────────────────────────────

  /// HNB "SMS ALERT: <LABEL>, Debit account:...,Location:...,Amount(Approx.):..."
  static ParsedTransaction? _extractHnbAlert(String body) {
    final amountMatch = RegExp(r'Amount\(Approx\.\):\s*([\d,]+(?:\.\d{2})?)',
            caseSensitive: false)
        .firstMatch(body);
    if (amountMatch == null) return null;

    final labelMatch =
        RegExp(r'HNB\s+SMS\s+ALERT:\s*([A-Za-z ]+)', caseSensitive: false)
            .firstMatch(body);
    final label = labelMatch?.group(1)?.trim().toUpperCase();

    final merchantMatch = RegExp(
      r'Location:(.*?),\s*Amount\(Approx\.\)',
      caseSensitive: false,
    ).firstMatch(body);

    final dateMatch = _genericDate.firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);

    final isIncome = label == 'CREDIT' ||
        label == 'CASHBACK' ||
        label == 'REFUND' ||
        label == 'SALARY' ||
        RegExp(r'credited', caseSensitive: false).hasMatch(body);

    final type = isIncome ? TransactionType.income : TransactionType.expense;

    return ParsedTransaction(
      title: merchantMatch?.group(1)?.trim().split(',').first,
      amount: _parseAmount(amountMatch.group(1)!),
      type: type,
      date: _buildDate(dateMatch, timeMatch),
    );
  }

  /// HNB account alert: "LKR 1,804.00 debited to Ac No:12345XXXXX68 on
  /// 03/12/26 19:37:33 Reason:JustPay/…_DIALOG FINANC Bal:LKR 63.66 …".
  static ParsedTransaction? _extractHnbAccountAlert(String body) {
    final amountMatch =
        RegExp(r'LKR\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false)
            .firstMatch(body);
    if (amountMatch == null) return null;

    final isIncome =
        RegExp(r'credited\s+to', caseSensitive: false).hasMatch(body);

    DateTime? date;
    final d = RegExp(r'(\d{2})/(\d{2})/(\d{2,4})(?:\s+(\d{2}):(\d{2}))?')
        .firstMatch(body);
    if (d != null) {
      final y = int.parse(d.group(3)!);
      date = DateTime(
        y < 100 ? 2000 + y : y,
        int.parse(d.group(2)!),
        int.parse(d.group(1)!),
        int.tryParse(d.group(4) ?? '') ?? 0,
        int.tryParse(d.group(5) ?? '') ?? 0,
      );
    }

    // "Reason:IW SLIPS/JKH Dividend-123-JOHN KEELLS" → "John Keells".
    String? title;
    final reason = RegExp(r'Reason:\s*(.*?)\s+Bal\s*:', caseSensitive: false)
        .firstMatch(body)
        ?.group(1);
    if (reason != null) {
      final last = reason.split(RegExp(r'[-_/]')).last.trim();
      if (RegExp(r'[A-Za-z]{2,}').hasMatch(last)) {
        title = last
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
            .join(' ');
      }
    }

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      date: date,
    );
  }

  /// HNB incoming transfer: "You received LKR 3,000 from SENDER NAME".
  static ParsedTransaction? _extractHnbReceived(String body) {
    final m = RegExp(
      r'You\s+received\s+LKR\s*([\d,]+(?:\.\d{1,2})?)\s+from\s+([^\n]+)',
      caseSensitive: false,
    ).firstMatch(body);
    if (m == null) return null;
    final name = m.group(2)!.trim().replaceAll(RegExp(r'[.\s]+$'), '');
    final title = name
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');
    return ParsedTransaction(
      title: title.isEmpty ? null : title,
      amount: _parseAmount(m.group(1)!),
      type: TransactionType.income,
      kind: DraftKind.income,
    );
  }

  /// Dialog Finance: "Fund Transfer Debit (FTSTOCKS_PAYEE NAME_123) of LKR
  /// 2,350.00 was performed on your account no 001XXXXXX786. Account
  /// Balance - Rs. 0.00", "Outward CEFTS of LKR ...", and "LKR 0.39 Savings
  /// Interest was credited to your savings account ...".
  static ParsedTransaction? _extractDialogFinanceAlert(String body) {
    final amountMatch =
        RegExp(r'LKR\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false)
            .firstMatch(body);
    if (amountMatch == null) return null;

    final isInterest =
        RegExp(r'interest\s+was\s+credited', caseSensitive: false)
            .hasMatch(body);
    final isIncome = isInterest ||
        RegExp(r'\bcredit\b|\bcredited\b', caseSensitive: false).hasMatch(body);

    String? title;
    if (isInterest) {
      title = 'Savings Interest';
    } else if (RegExp(r'outward\s+cefts', caseSensitive: false)
        .hasMatch(body)) {
      title = 'CEFTS Transfer';
    } else {
      // "(TOPUP_Hatton National Bank PLC_Savings top-up)" → the middle part.
      final ref = RegExp(r'\(([^)]*)\)').firstMatch(body)?.group(1);
      if (ref != null) {
        final parts = ref.split('_').map((p) => p.trim()).toList();
        final name = parts.length > 1 ? parts[1] : parts.first;
        if (RegExp(r'[A-Za-z]{2,}').hasMatch(name)) {
          title = name
              .toLowerCase()
              .split(RegExp(r'\s+'))
              .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
              .join(' ');
        }
      }
    }

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      kind: isIncome ? DraftKind.income : DraftKind.expense,
      category: isInterest ? 'Savings' : null,
    );
  }

  /// HNB ATM Withdrawal e-Receipt (multi-line).
  static ParsedTransaction? _extractHnbReceipt(String body) {
    final amountMatch =
        RegExp(r'Amt\(Approx\.\):\s*([\d,]+(?:\.\d{2})?)', caseSensitive: false)
            .firstMatch(body);
    if (amountMatch == null) return null;

    final locationMatch =
        RegExp(r'Location:\s*(.+)', caseSensitive: false).firstMatch(body);
    final dateMatch = _genericDate.firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);
    final txnMatch =
        RegExp(r'Txn\s*No[.:]?\s*([0-9A-Za-z]+)', caseSensitive: false)
            .firstMatch(body);

    return ParsedTransaction(
      title: locationMatch
          ?.group(1)
          ?.replaceAll(RegExp(r',\s*LKA\s*$'), '')
          .trim(),
      amount: _parseAmount(amountMatch.group(1)!),
      type: TransactionType.expense,
      kind: DraftKind.withdrawal,
      category: RegExp(r'withdrawal', caseSensitive: false).hasMatch(body)
          ? 'Other'
          : null,
      date: _buildDate(dateMatch, timeMatch),
      txnNo: txnMatch?.group(1),
    );
  }

  // ── BOC Transaction Alert ────────────────────────────────────────────────────
  /// Bank of Ceylon typical format:
  /// "Your A/C XXXX debited by LKR 610.00 on 09/09/26 at 14:30 at MERCHANT NAME.
  ///  Avl Bal: LKR 12,345.67"
  static ParsedTransaction? _extractBocAlert(String body) {
    // Try LKR amount first (BOC uses "LKR 610.00" prefix format)
    final amountMatch = RegExp(
          r'(?:debited|credited|transferred)\s+(?:by|of)?\s*(?:LKR|Rs\.?)\s*([\d,]+(?:\.\d{1,2})?)',
          caseSensitive: false,
        ).firstMatch(body) ??
        _lkrSuffixAmount.firstMatch(body) ??
        _rsPrefixAmount.firstMatch(body);
    if (amountMatch == null) return null;

    // Merchant comes after "at <MERCHANT>" (last occurrence before period/newline)
    final merchantMatch = RegExp(
      r"(?:at|from|to|@)\s+([A-Z0-9 &.\-]+?)(?:\.|\n|Avl|Bal|$)",
      caseSensitive: false,
    ).allMatches(body).lastOrNull;

    final isIncome = RegExp(r'credited|deposited|salary|refund|cashback',
            caseSensitive: false)
        .hasMatch(body);
    final isWithdrawal =
        RegExp(r'withdraw(al|n)?|atm', caseSensitive: false).hasMatch(body);

    final dateMatch = RegExp(r'(\d{2})/(\d{2})/(\d{2,4})').firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);
    DateTime? date;
    if (dateMatch != null) {
      final d = int.tryParse(dateMatch.group(1)!);
      final m = int.tryParse(dateMatch.group(2)!);
      var y = int.tryParse(dateMatch.group(3)!) ?? 0;
      if (y < 100) y += 2000;
      if (d != null && m != null) {
        int h = 0, min = 0;
        if (timeMatch != null) {
          h = int.tryParse(timeMatch.group(1)!) ?? 0;
          min = int.tryParse(timeMatch.group(2)!) ?? 0;
        }
        try {
          date = DateTime(y, m, d, h, min);
        } catch (_) {}
      }
    }

    final rawTitle = merchantMatch?.group(1)?.trim();
    final title = (rawTitle != null && rawTitle.length > 2) ? rawTitle : null;

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      kind: isWithdrawal ? DraftKind.withdrawal : null,
      date: date,
    );
  }

  // ── Sampath Transaction Alert ─────────────────────────────────────────────────
  /// Sampath typical format:
  /// "SAMPATH BANK ALERT: Rs.610.00 has been debited from your A/C XXXX at
  ///  MERCHANT. Balance: Rs.XX,XXX.XX"
  static ParsedTransaction? _extractSampathAlert(String body) {
    final amountMatch = RegExp(
          r'Rs\.?\s*([\d,]+(?:\.\d{1,2})?)\s+has been',
          caseSensitive: false,
        ).firstMatch(body) ??
        _rsPrefixAmount.firstMatch(body) ??
        _lkrSuffixAmount.firstMatch(body);
    if (amountMatch == null) return null;

    // Merchant: after "at <MERCHANT>" before period / Balance
    final merchantMatch = RegExp(
      r"(?:at|from|to)\s+([A-Z0-9 &.\-]+?)(?:\s*\.\s*|\s*Balance|\s*Bal)",
      caseSensitive: false,
    ).firstMatch(body);

    final isIncome = RegExp(r'credited|deposited|salary|refund|cashback',
            caseSensitive: false)
        .hasMatch(body);
    final isWithdrawal =
        RegExp(r'withdraw(al|n)?|atm', caseSensitive: false).hasMatch(body);

    final dateMatch = _genericDate.firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);
    final rawTitle = merchantMatch?.group(1)?.trim();
    final title = (rawTitle != null && rawTitle.length > 2) ? rawTitle : null;

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      kind: isWithdrawal ? DraftKind.withdrawal : null,
      date: _buildDate(dateMatch, timeMatch),
    );
  }

  // ── Commercial Bank Transaction Alert ────────────────────────────────────────
  /// ComBank typical format:
  /// "ComBank Alert: Your a/c XXXX debited Rs. 610.00 on 09-Sep-26
  ///  at MERCHANT NAME. Avail Bal: Rs.XX,XXX.XX"
  static ParsedTransaction? _extractComBankAlert(String body) {
    final amountMatch = RegExp(
          r'(?:debited|credited)\s+Rs\.?\s*([\d,]+(?:\.\d{1,2})?)',
          caseSensitive: false,
        ).firstMatch(body) ??
        _rsPrefixAmount.firstMatch(body) ??
        _lkrSuffixAmount.firstMatch(body);
    if (amountMatch == null) return null;

    // Merchant: after "at <MERCHANT>" before period or Avail
    final merchantMatch = RegExp(
      r"(?:\bat\b)\s+([A-Z0-9 &.\-]+?)(?:\s*\.\s*|\s*Avail|\s*Bal)",
      caseSensitive: false,
    ).firstMatch(body);

    final isIncome = RegExp(r'credited|deposited|salary|refund|cashback',
            caseSensitive: false)
        .hasMatch(body);
    final isWithdrawal =
        RegExp(r'withdraw(al|n)?|atm', caseSensitive: false).hasMatch(body);

    // ComBank uses "09-Sep-26" format
    final comDate = RegExp(
      r'(\d{2})-(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-(\d{2,4})',
      caseSensitive: false,
    ).firstMatch(body);
    DateTime? date;
    if (comDate != null) {
      const months = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };
      final d = int.tryParse(comDate.group(1)!);
      final m = months[comDate.group(2)!.toLowerCase()];
      var y = int.tryParse(comDate.group(3)!) ?? 0;
      if (y < 100) y += 2000;
      if (d != null && m != null) {
        try {
          date = DateTime(y, m, d);
        } catch (_) {}
      }
    } else {
      final dm = _genericDate.firstMatch(body);
      final tm = _genericTime.firstMatch(body);
      date = _buildDate(dm, tm);
    }

    final rawTitle = merchantMatch?.group(1)?.trim();
    final title = (rawTitle != null && rawTitle.length > 2) ? rawTitle : null;

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      kind: isWithdrawal ? DraftKind.withdrawal : null,
      date: date,
    );
  }

  // ── Pan Asia (PABC) Transaction Alert ────────────────────────────────────────
  /// PABC typical format:
  /// "PABC Alert: LKR 660.00 has been debited from your account.
  ///  Merchant: H P C Rasika. Date: 09-Sep-2026 Ref: XXXXXXXX"
  static ParsedTransaction? _extractPanAsiaAlert(String body) {
    final amountMatch = RegExp(
          r'(?:LKR|Rs\.?)\s*([\d,]+(?:\.\d{1,2})?)\s+has been',
          caseSensitive: false,
        ).firstMatch(body) ??
        _lkrSuffixAmount.firstMatch(body) ??
        _rsPrefixAmount.firstMatch(body);
    if (amountMatch == null) return null;

    // Pan Asia often puts merchant on its own line: "Merchant: X"
    final merchantMatch = RegExp(
      r'(?:Merchant|At|From|To)\s*:\s*([^\n\r\.]+)',
      caseSensitive: false,
    ).firstMatch(body);

    final isIncome = RegExp(r'credited|deposited|salary|refund|cashback',
            caseSensitive: false)
        .hasMatch(body);
    final isWithdrawal =
        RegExp(r'withdraw(al|n)?|atm', caseSensitive: false).hasMatch(body);

    final dateMatch = _genericDate.firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);
    final rawTitle = merchantMatch?.group(1)?.trim();
    final title = (rawTitle != null && rawTitle.length > 2) ? rawTitle : null;

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      kind: isWithdrawal ? DraftKind.withdrawal : null,
      date: _buildDate(dateMatch, timeMatch),
    );
  }

  // ── Generic named-alert fallback (NTB, DFCC, NDB, Seylan, LOLC) ─────────────
  /// Shared extractor for banks whose SMS layouts we match well enough with
  /// the generic Rs / LKR patterns but we want to try to extract a merchant name.
  static ParsedTransaction? _extractGenericNamedAlert(String body) {
    final amountMatch =
        _lkrSuffixAmount.firstMatch(body) ?? _rsPrefixAmount.firstMatch(body);
    if (amountMatch == null) return null;

    // Attempt to find a merchant label pattern common to many SL bank alerts
    final merchantMatch = RegExp(
      r"(?:at|from|to|merchant|payee)\s*:?\s+([A-Z0-9 &.\-]+?)"
      r'(?:\.|\n|\r|Bal|Avail|Ref|Date|$)',
      caseSensitive: false,
    ).firstMatch(body);

    final isIncome = RegExp(r'credited|deposited|salary|refund|cashback',
            caseSensitive: false)
        .hasMatch(body);
    final isWithdrawal =
        RegExp(r'withdraw(al|n)?|atm', caseSensitive: false).hasMatch(body);

    final dateMatch = _genericDate.firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);
    final rawTitle = merchantMatch?.group(1)?.trim();
    final title = (rawTitle != null && rawTitle.length > 2) ? rawTitle : null;

    return ParsedTransaction(
      title: title,
      amount: _parseAmount(amountMatch.group(1)!),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      kind: isWithdrawal ? DraftKind.withdrawal : null,
      date: _buildDate(dateMatch, timeMatch),
    );
  }

  /// Generic LKR fallback for banks without a dedicated format yet.
  static ParsedTransaction? _tryGeneric(String sender, String body) {
    double? amount;
    var amountMatch =
        _lkrSuffixAmount.firstMatch(body) ?? _rsPrefixAmount.firstMatch(body);
    if (amountMatch != null) {
      amount = _parseAmount(amountMatch.group(1)!);
    } else {
      return null;
    }

    final dateMatch = _genericDate.firstMatch(body);
    final timeMatch = _genericTime.firstMatch(body);
    final isIncome =
        RegExp(r'salary|refund|credited|deposit', caseSensitive: false)
            .hasMatch(body);

    // Try to extract a merchant rather than falling back to the raw sender ID.
    final merchantMatch = RegExp(
      r"(?:at|from|to|merchant|payee)\s*:?\s+([A-Z0-9 &.\-]+?)"
      r'(?:\.|\n|\r|Bal|Avail|Ref|Date|$)',
      caseSensitive: false,
    ).firstMatch(body);
    final rawTitle = merchantMatch?.group(1)?.trim();
    final title = (rawTitle != null && rawTitle.length > 2) ? rawTitle : null;

    return ParsedTransaction(
      title: title, // null → will fall back to bank name in parse()
      amount: amount,
      type: isIncome ? TransactionType.income : TransactionType.expense,
      date: _buildDate(dateMatch, timeMatch),
    );
  }

  // ── Category / dedup / kind helpers ─────────────────────────────────────────

  /// Keyword classification of what a money SMS means:
  ///   • credited/deposited/salary/refund/cashback → cash added  → income
  ///   • withdrawal/ATM/withdrawn                 → bank → cash → transfer
  ///   • everything else (paid/purchased/POS/etc.)               → expense
  static DraftKind _classify(String body, TransactionType type) {
    if (type == TransactionType.income) return DraftKind.income;
    final b = body.toLowerCase();
    if (RegExp(r'\b(withdraw(al|n|s|ing)?|atm withdrawal|withdrawn)\b',
            caseSensitive: false)
        .hasMatch(b)) {
      return DraftKind.withdrawal;
    }
    if (RegExp(r'\bcredited|deposit(ed)?|salary|refund|cashback|cash in\b',
            caseSensitive: false)
        .hasMatch(b)) {
      return DraftKind.income;
    }
    return DraftKind.expense;
  }

  static String _guessCategory(String body, TransactionType type,
      [DraftKind kind = DraftKind.expense]) {
    final b = body.toLowerCase();
    if (type == TransactionType.income) {
      if (b.contains('salary')) {
        return 'Salary';
      }
      if (b.contains('refund')) {
        return 'Savings';
      }
      return 'Other';
    }
    if (kind == DraftKind.withdrawal) {
      return 'Other';
    }

    if (RegExp(
            r'restaurant|cafe|lunch|dinner|food|pizza|kottu|burger|rice curve|'
            r'\bhotel\b|eat|noodles|dosa|breakfast|tea shop|kfc|mcd',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Food';
    }
    if (RegExp(
            r'fuel|petrol|diesel|gas station|taxi|uber|pickme|bus|train|'
            r'toll|transport',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Transport';
    }
    if (RegExp(
            r'elec|water|ceb|cey|dialog|mobitel|hutch|airtel|tariff|bill|'
            r'recharge|insurance|internet|invoice|loan instal',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Bills';
    }
    if (RegExp(r'pharm|medical|hospital|doctor|clinic|medicare|health|dental',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Health';
    }
    if (RegExp(
            r'school|tuition|university|college|fees|exam|bookstore|education',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Education';
    }
    if (RegExp(
            r'cinema|carnival|theatre|netflix|spotify|entertainment|movie|'
            r'games',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Entertainment';
    }
    if (RegExp(
            r'purchase|pos|debit|mall|supermarket|keells|cargills|abans|'
            r'singhagiri|lanka sathosa|shopping|retail|store|shop',
            caseSensitive: false)
        .hasMatch(b)) {
      return 'Shopping';
    }
    return 'Other';
  }

  /// Identifies one bank message, so capturing it twice (live and from an
  /// inbox scan) makes one draft, while two real payments make two even
  /// when they have the same amount in the same minute (e.g. two KOKO
  /// instalments paid together). Like Kiwi, each message is keyed on its
  /// own text: two payments differ at least in the balance after them.
  static String _buildDedupKey({
    required String bank,
    required String sender,
    required ParsedTransaction parsed,
    required DateTime receivedAt,
    required String body,
  }) {
    if (parsed.txnNo != null && parsed.txnNo!.isNotEmpty) {
      return '$bank:txn:${parsed.txnNo}';
    }
    final d = parsed.date ?? receivedAt;
    final stamp =
        '${d.year}${_two(d.month)}${_two(d.day)}${_two(d.hour)}${_two(d.minute)}';
    final amount = parsed.amount?.toStringAsFixed(2) ?? 'na';
    return '$bank:$sender:$stamp:$amount:${bodyHash(body)}';
  }

  /// The key used before message text was part of it.
  static String _legacyDedupKey({
    required String bank,
    required String sender,
    required ParsedTransaction parsed,
    required DateTime receivedAt,
  }) {
    final d = parsed.date ?? receivedAt;
    final stamp =
        '${d.year}${_two(d.month)}${_two(d.day)}${_two(d.hour)}${_two(d.minute)}';
    final amount = parsed.amount?.toStringAsFixed(2) ?? 'na';
    return '$bank:$sender:$stamp:$amount';
  }

  /// Stable hash (FNV-1a, 32-bit) of a message body, ignoring case and
  /// spacing so the same message read two ways hashes the same.
  /// `String.hashCode` isn't used because it may change between runs.
  static String bodyHash(String body) {
    final norm = body.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    var h = 0x811c9dc5;
    for (final c in norm.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  /// Whether [a] and [b] are the same message, ignoring case and spacing.
  /// Also true when one is part of the other, since older versions could
  /// save only one part of a long (multi-part) SMS.
  static bool sameMessage(String a, String b) {
    String norm(String t) =>
        t.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final x = norm(a), y = norm(b);
    if (x.isEmpty || y.isEmpty) return false;
    return x == y || x.contains(y) || y.contains(x);
  }

  // ── Stage 5: redaction ────────────────────────────────────────────────────────

  static String redactSmsBody(String body) {
    var b = body;
    // Account numbers
    b = b.replaceAll(
        RegExp(r'A/C:?\s*\S+', caseSensitive: false), 'A/C: [REDACTED]');
    b = b.replaceAll(
        RegExp(r'(?:account|a/c|acct)\.?\s*(?:no\.?)?\s*[Xx*\d]{4,}',
            caseSensitive: false),
        'A/C: [REDACTED]');
    b = b.replaceAll(RegExp(r'Debit\s+account:?\s*\S+', caseSensitive: false),
        'Debit account: [REDACTED]');
    // Card digits (masked like XXXX1234)
    b = b.replaceAll(RegExp(r'[Xx*]{4,}\d{4}'), 'CARD [REDACTED]');
    // Balances
    b = b.replaceAll(
        RegExp(
            r'(?:Av\.?l?\s*)?Bal(?:ance)?:?\s*(?:LKR|Rs\.?)?\s*[\d,]+(?:\.\d{1,2})?',
            caseSensitive: false),
        'Bal: [REDACTED]');
    b = b.replaceAll(
        RegExp(
            r'Avail(?:able)?\s*Bal(?:ance)?:?\s*(?:LKR|Rs\.?)?\s*[\d,]+(?:\.\d{1,2})?',
            caseSensitive: false),
        'Avail Bal: [REDACTED]');
    // Phone numbers (SL format: 07XXXXXXXX or +947XXXXXXXX)
    b = b.replaceAll(
        RegExp(r'(?:\+94|0)[7][01234568]\d{7}'), '[PHONE REDACTED]');
    // Hotline / contact numbers
    b = b.replaceAll(RegExp(r'Hot\s?Line:?\s*[\d\s]+', caseSensitive: false),
        'Hotline: [REDACTED]');
    // Terminal / Txn IDs
    b = b.replaceAll(RegExp(r'Term\s?ID:?\s*\S+', caseSensitive: false),
        'Term ID: [REDACTED]');
    b = b.replaceAll(RegExp(r'Txn\s?No:?\s*\S+', caseSensitive: false),
        'Txn No: [REDACTED]');
    b = b.replaceAll(
        RegExp(r'Ref(?:erence)?\s*(?:No\.?)?:?\s*\S+', caseSensitive: false),
        'Ref: [REDACTED]');
    return b;
  }

  // ── Low-level helpers ────────────────────────────────────────────────────────

  static double? _parseAmount(String raw) =>
      double.tryParse(raw.replaceAll(',', ''));

  /// dd.MM.yy + optional (HH:mm) → DateTime (yy → 20yy).
  static DateTime? _buildDate(Match? date, Match? time) {
    if (date == null) return null;
    final day = int.tryParse(date.group(1)!);
    final month = int.tryParse(date.group(2)!);
    final year = 2000 + (int.tryParse(date.group(3)!) ?? 0);
    int hour = 0, minute = 0;
    if (time != null) {
      hour = int.tryParse(time.group(1)!) ?? 0;
      minute = int.tryParse(time.group(2)!) ?? 0;
    }
    if (day == null || month == null) return null;
    try {
      return DateTime(year, month, day, hour, minute);
    } catch (_) {
      return null;
    }
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
}
