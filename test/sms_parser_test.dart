import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/sms_draft_model.dart';
import 'package:money_manager/models/transaction_model.dart';
import 'package:money_manager/services/sms_parser.dart';

void main() {
  const hnbReceipt = r'''
HNB ATM Withdrawal e-Receipt
Amt(Approx.):  1500.00 LKR
A/C: 1540***8254
Txn Fee: 5.00LKR
Location: HNB BORALESGAMUWA CRM 01, LKA
Term ID: 888137
Date: 09.09.26 Time:13:11
Txn No: 3293123858
Avl Bal: 19398.97 LKR
Hotline:94112462462''';

  const hnbAlert = r'HNB SMS ALERT: PURCHASE, Debit account:1540***8254,'
      'Location:LITTLE LION ASSOCIATES PV, LK,Amount(Approx.):380.00 LKR,'
      'Av.Bal:19018.97 LKR,Date:12.09.26,Time:10:06, Hot Line:0112462462';

  group('Stage 1 — sender check', () {
    test('rejects unknown senders without reading content', () {
      final result = SmsParser.parse(
        sender: 'MOM',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isFalse);
      expect(result.skipReason, SmsSkipReason.notBankSender);
    });

    test('matches sender case-insensitively', () {
      final result = SmsParser.parse(
        sender: 'hnb',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isTrue);
    });
  });

  group('Stage 2 — OTP / promo block', () {
    test('drops OTP-style messages', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: 'Your Moneygrow OTP is 487213. Do not share this code.',
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isFalse);
      expect(result.skipReason, SmsSkipReason.otpOrPromo);
    });

    test('drops promo messages', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: 'Enjoy 20% off dining this weekend with your HNB card.',
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isFalse);
      expect(result.skipReason, SmsSkipReason.otpOrPromo);
    });
  });

  group('Stage 3 — payment keywords', () {
    test('rejects non-transaction alerts', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: 'Your account balance has been updated successfully.',
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isFalse);
      expect(result.skipReason, SmsSkipReason.notTransaction);
    });
  });

  group('HNB format A — ATM Withdrawal e-Receipt', () {
    test('parses amount, merchant, date, and txn dedup key', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isTrue);
      expect(result.bank, 'HNB');
      expect(result.amount, 1500.00);
      expect(result.type, TransactionType.expense);
      expect(result.category, 'Other');
      expect(result.title, 'HNB BORALESGAMUWA CRM 01');
      expect(result.transactionDate, DateTime(2026, 9, 9, 13, 11));
      expect(result.dedupKey, 'HNB:txn:3293123858');
    });

    test('redacts account, balance, txn no and hotline from stored body', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      final redacted = result.redactedBody;
      expect(redacted.contains('1540***8254'), isFalse);
      expect(redacted.contains('19398.97'), isFalse);
      expect(redacted.contains('3293123858'), isFalse);
      expect(redacted.contains('94112462462'), isFalse);
      expect(redacted.contains('[REDACTED]'), isTrue);
    });

    test('keeps the exact original body alongside the redacted version', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.originalBody, hnbReceipt);
      expect(result.originalBody.contains('1540***8254'), isTrue);
      expect(result.redactedBody.contains('1540***8254'), isFalse);
    });
  });

  group('HNB format B — SMS ALERT', () {
    test('parses amount, merchant, type and date', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbAlert,
        receivedAt: DateTime(2026, 9, 12, 10, 6),
      );
      expect(result.matched, isTrue);
      expect(result.bank, 'HNB');
      expect(result.amount, 380.00);
      expect(result.type, TransactionType.expense);
      expect(result.category, 'Shopping');
      expect(result.title, 'LITTLE LION ASSOCIATES PV');
      expect(result.transactionDate, DateTime(2026, 9, 12, 10, 6));
      expect(result.dedupKey, 'HNB:HNB:202609121006:380.00');
    });

    test('redacts debit account and balance', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbAlert,
        receivedAt: DateTime(2026, 9, 12, 10, 6),
      );
      final redacted = result.redactedBody;
      expect(redacted.contains('1540***8254'), isFalse);
      expect(redacted.contains('19018.97'), isFalse);
      expect(redacted.contains('0112462462'), isFalse);
    });
  });

  group('Generic LKR fallback', () {
    test('parses a Rs amount when no bank format matches', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: 'Dear customer your account paid Rs 1,500.00 to ABC Store today.',
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isTrue);
      expect(result.amount, 1500.00);
      expect(result.type, TransactionType.expense);
      expect(result.title, 'ABC Store today');
    });

    test('treats salary credit as income', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: 'Salary credited to your account Rs 120,000.00.',
        receivedAt: DateTime(2026, 9, 1, 9, 0),
      );
      expect(result.matched, isTrue);
      expect(result.type, TransactionType.income);
      expect(result.category, 'Salary');
      expect(result.amount, 120000.00);
    });
  });

  group('Kind classification', () {
    test('ATM withdrawal e-Receipt becomes a withdrawal transfer', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isTrue);
      expect(result.kind, DraftKind.withdrawal);
    });

    test('salary credit becomes income', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: 'Salary credited to your account Rs 120,000.00.',
        receivedAt: DateTime(2026, 9, 1, 9, 0),
      );
      expect(result.kind, DraftKind.income);
    });

    test('a purchase alert becomes an expense', () {
      final result = SmsParser.parse(
        sender: 'HNB',
        body: hnbAlert,
        receivedAt: DateTime(2026, 9, 12, 10, 6),
      );
      expect(result.kind, DraftKind.expense);
    });
  });

  group('Bank detection helpers', () {
    test('recognises known senders by canonical preset name', () {
      expect(SmsParser.isKnownBankSender('HNB'), isTrue);
      expect(SmsParser.bankNameForSender('HNB'), 'HNB');
      expect(SmsParser.isKnownBankSender('abc-notabank'), isFalse);
      expect(SmsParser.bankNameForSender(''), isNull);
    });
  });

  group('Manual analysis', () {
    test('parses an unknown sender without the whitelist gate', () {
      final result = SmsParser.parseIgnoringWhitelist(
        sender: 'MOM',
        body: 'Paid Rs 750.00 to ABC Store today.',
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(result.matched, isTrue);
      expect(result.bank, 'MOM');
      expect(result.amount, 750.00);
      expect(result.originalBody, contains('ABC Store'));
    });
  });

  group('Dedup keys', () {
    test('queue and inbox produce the same key for the same message', () {
      final receivedAt = DateTime(2026, 9, 12, 10, 6);
      final fromQueue = SmsParser.parse(
        sender: 'HNB',
        body: hnbAlert,
        receivedAt: receivedAt,
      );
      final fromInbox = SmsParser.parse(
        sender: 'HNB',
        body: hnbAlert,
        receivedAt: receivedAt.add(const Duration(seconds: 3)),
      );
      expect(fromQueue.dedupKey, fromInbox.dedupKey);
    });
  });

  group('Account details for auto-created accounts', () {
    test('reads last 4 digits and balance from an HNB alert', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: hnbAlert,
        receivedAt: DateTime(2026, 9, 12, 10, 6),
      );
      expect(r.matched, isTrue);
      expect(r.accountLast4, '8254');
      expect(r.availableBalance, 19018.97);
      expect(r.isCard, isFalse);
    });

    test('reads last 4 digits and balance from an HNB ATM receipt', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: hnbReceipt,
        receivedAt: DateTime(2026, 9, 9, 13, 11),
      );
      expect(r.accountLast4, '8254');
      expect(r.availableBalance, 19398.97);
      expect(r.messageDate, DateTime(2026, 9, 9, 13, 11));
    });

    test('understands XXXX-masked numbers and Avl Bal with LKR first', () {
      const body = 'Your A/C XXXX1234 debited by LKR 610.00 on 09/09/26 '
          'at KEELLS. Avl Bal: LKR 12,345.67';
      expect(SmsParser.extractAccountLast4(body), '1234');
      expect(SmsParser.extractAvailableBalance(body), 12345.67);
    });

    test('returns null when the message has no account or balance', () {
      const body = 'PABC Alert: LKR 660.00 has been debited from your '
          'account. Merchant: ABC. Date: 09-Sep-2026';
      expect(SmsParser.extractAccountLast4(body), isNull);
      expect(SmsParser.extractAvailableBalance(body), isNull);
    });

    test('does not mistake dates or amounts for an account number', () {
      expect(SmsParser.extractAccountLast4('Paid 1,500.00 on 09.09.26'),
          isNull);
    });

    test('spots credit card messages', () {
      expect(
          SmsParser.isCardMessage(
              'Your Credit Card ending 4321 was used for LKR 500.00'),
          isTrue);
      expect(
          SmsParser.extractAccountLast4(
              'Your Credit Card ending 4321 was used for LKR 500.00'),
          '4321');
    });

    test('reads a second HNB account masked down to two digits', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: 'LKR 1,804.00 debited to Ac No:12345XXXXX68 on 03/12/26 '
            '19:37:33 Reason:JustPay/111/222_DFTP_DIALOG FINANC '
            'Bal:LKR 63.66 Protect from scams *DO NOT SHARE ACCOUNT '
            'DETAILS /OTP* Hotline 0112462462',
        receivedAt: DateTime(2026, 12, 3, 19, 38),
      );
      expect(r.matched, isTrue, reason: 'the OTP warning is not an OTP');
      expect(r.amount, 1804.0);
      expect(r.type, TransactionType.expense);
      expect(r.accountLast4, '68');
      expect(r.availableBalance, 63.66);
      expect(r.title, 'Dialog Financ');
      expect(r.messageDate, DateTime(2026, 12, 3, 19, 37));
    });

    test('reads an HNB account credit', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: 'LKR 2,430.00 credited to Ac No:12345XXXXX68 on 01/12/26 '
            '14:35:24 Reason:IW SLIPS/Softlogic Stock-1-LI/00-SOFTLOGIC '
            'STO Bal:LKR 2,539.66 Protect from scams *DO NOT SHARE '
            'ACCOUNT DETAILS /OTP* Hotline 0112462462',
        receivedAt: DateTime(2026, 12, 1, 14, 36),
      );
      expect(r.matched, isTrue);
      expect(r.type, TransactionType.income);
      expect(r.accountLast4, '68');
      expect(r.availableBalance, 2539.66);
    });

    test('captures HNB online purchases without a payment word', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: 'HNB SMS ALERT:INTERNET, Account:1540***8254,Location:Ride '
            'App, LK,Amount(Approx.):450.00 LKR,Av.Bal:1200.50 LKR,'
            'Date:02.12.26,Time:08:15, Hot Line:0112462462',
        receivedAt: DateTime(2026, 12, 2, 8, 16),
      );
      expect(r.matched, isTrue);
      expect(r.amount, 450.0);
      expect(r.accountLast4, '8254');
      expect(r.availableBalance, 1200.5);
    });

    test('still skips real OTP messages', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: '123456 is your OTP for transaction of LKR 998.00 on your '
            'card ending 2750. Valid for 1 minute.',
        receivedAt: DateTime(2026, 12, 2),
      );
      expect(r.matched, isFalse);
    });
  });
}
