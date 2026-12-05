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
      expect(result.dedupKey, startsWith('HNB:HNB:202609121006:380.00:'));
      expect(result.legacyDedupKeys, ['HNB:HNB:202609121006:380.00']);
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


  group('Duplicates and missed messages', () {
    String hnbDebit(String bal) =>
        'LKR 873.33 debited to Ac No:12345XXXXX68 on 03/12/26 19:37:33 '
        'Reason:JustPay/KOKO Bal:LKR $bal Protect from scams *DO NOT SHARE '
        'ACCOUNT DETAILS /OTP* Hotline 0112462462';

    test('two payments of the same amount in the same minute stay apart', () {
      final at = DateTime(2026, 12, 3, 19, 38);
      final a = SmsParser.parse(
          sender: 'HNB', body: hnbDebit('997.98'), receivedAt: at);
      final b = SmsParser.parse(
          sender: 'HNB', body: hnbDebit('124.65'), receivedAt: at);
      expect(a.matched && b.matched, isTrue);
      expect(a.amount, b.amount);
      expect(a.dedupKey, isNot(b.dedupKey));
    });

    test('the same message read twice keeps one key', () {
      final live = SmsParser.parse(
          sender: 'HNB',
          body: hnbDebit('997.98'),
          receivedAt: DateTime(2026, 12, 3, 19, 38));
      final scanned = SmsParser.parse(
          sender: 'HNB',
          body: '${hnbDebit('997.98')}  \n',
          receivedAt: DateTime(2026, 12, 3, 19, 38, 40));
      expect(live.dedupKey, scanned.dedupKey);
    });

    test('keeps the old key so earlier drafts are recognised', () {
      final r = SmsParser.parse(
          sender: 'HNB',
          body: hnbDebit('997.98'),
          receivedAt: DateTime(2026, 12, 3, 19, 38));
      expect(r.legacyDedupKeys, ['HNB:HNB:202612031937:873.33']);
      expect(r.dedupKey, startsWith('HNB:HNB:202612031937:873.33:'));
    });

    test('a part of a long message is the same message', () {
      final whole = hnbDebit('997.98');
      expect(SmsParser.sameMessage(whole.substring(0, 80), whole), isTrue);
      expect(SmsParser.sameMessage(hnbDebit('124.65'), whole), isFalse);
    });

    test('skips payments that did not go through', () {
      final r = SmsParser.parse(
        sender: 'COMBANK',
        body: 'Your Reference-1234567-for the amount Rs. 2,004.00-Sufficient '
            'funds are not available for payment, Please fund your account.',
        receivedAt: DateTime(2026, 11, 20),
      );
      expect(r.matched, isFalse);
      expect(r.skipReason, SmsSkipReason.notTransaction);
    });

    test('keeps reversals of failed payments', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: 'LKR 500.00 credited to Ac No:12345XXXXX68 on 03/12/26 '
            '10:00:00 Reason:REVERSAL OF FAILED TXN Bal:LKR 600.00',
        receivedAt: DateTime(2026, 12, 3, 10),
      );
      expect(r.matched, isTrue);
      expect(r.type, TransactionType.income);
    });

    test('reads HNB money received despite the OTP warning', () {
      final r = SmsParser.parse(
        sender: 'HNB',
        body: 'You received LKR 3,000 from A B PERERA\n'
            'OTP අංකය කිසිවෙකුටවත් ලබා නොදෙන්න.',
        receivedAt: DateTime(2026, 11, 30, 9),
      );
      expect(r.matched, isTrue);
      expect(r.amount, 3000.0);
      expect(r.type, TransactionType.income);
      expect(r.title, 'A B Perera');
    });

    test('reads Dialog Finance transfers and interest', () {
      final debit = SmsParser.parse(
        sender: 'DF-Alert',
        body: 'Fund Transfer Debit (FTSTOCKS_SAMPLE BROKERS PVT LIMITED_123) '
            'of LKR 2,350.00 was performed on your account no 001XXXXXX786. '
            'Account Balance - Rs. 0.00',
        receivedAt: DateTime(2026, 11, 10),
      );
      expect(debit.matched, isTrue);
      expect(debit.bank, 'Dialog Finance');
      expect(debit.amount, 2350.0);
      expect(debit.type, TransactionType.expense);
      expect(debit.title, 'Sample Brokers Pvt Limited');
      expect(debit.accountLast4, '786');
      expect(debit.availableBalance, 0.0);

      final credit = SmsParser.parse(
        sender: 'DF-Alert',
        body: 'Fund Transfer Credit (TOPUP_Sample Bank PLC_Savings top-up) of '
            'LKR 2,000.00 was performed on your account no 001XXXXXX786. '
            'Account Balance - Rs. 2,350.00',
        receivedAt: DateTime(2026, 11, 10),
      );
      expect(credit.type, TransactionType.income);
      expect(credit.availableBalance, 2350.0);

      final interest = SmsParser.parse(
        sender: 'DF-Alert',
        body: 'Dear Customer, LKR 0.39 Savings Interest was credited to your '
            'savings account no 001XXXXXX786 - Dialog Finance. Account '
            'Balance - Rs. 0.39',
        receivedAt: DateTime(2026, 11, 1),
      );
      expect(interest.matched, isTrue);
      expect(interest.title, 'Savings Interest');
      expect(interest.kind, DraftKind.income);
    });

    test('still skips Dialog Finance OTPs', () {
      final r = SmsParser.parse(
        sender: 'DF-Alert',
        body: 'Please use OTP 482913 to verify your transaction. Please do '
            'not share the OTP with others.',
        receivedAt: DateTime(2026, 11, 10),
      );
      expect(r.matched, isFalse);
    });
  });

  group('Promotions and reminders', () {
    final at = DateTime(2026, 11, 20, 10, 0);
    SmsParseResult parse(String sender, String body) =>
        SmsParser.parse(sender: sender, body: body, receivedAt: at);

    const promos = [
      'Credit Cards: 20% savings on bills over Rs.5,000/- @ SAMPLE MART on '
          '22nd November. Max Disc Rs.3,000/-*T&C Apply*StopAd? SMS NO '
          'ComBankCard to 0770000000',
      'Swipe your JCB card & enjoy 10% cashback! Make 3+ POS purchases using '
          'your ComBank Card by 31-Dec and get 10% cashback up to Rs. 2,000.',
      'Get 25% Cashback (up to Rs. 2,500/-) on your first bill when you '
          'register for Automatic Bill Settlement. Valid till 31-Aug.',
      'Enjoy 0% Payment Plans for 12 months on Hampers with ComBank Credit '
          'Cards. Min bill value Rs.25,000/-.',
    ];

    for (final body in promos) {
      test('skips "${body.substring(0, 30)}..."', () {
        final r = parse('COMBANK', body);
        expect(r.matched, isFalse);
        expect(r.skipReason, SmsSkipReason.otpOrPromo);
      });
    }

    const reminders = [
      'Billing Summary of Credit Card Ending 1234 : Billing Date - '
          '15.11.2026 , Total Outstanding Amount - Rs. 120000.00 , Minimum '
          'Due - Rs. 6000.00 , Due Date - 05.12.2026',
      'Dear Cardholder, The minimum payment of your Sample Bank credit card '
          'ending with 1234 is Rs.6,000.00. The due date is on 05-Dec. '
          'Kindly disregard if already settled.',
      'Dear Cardholder, Courtesy notification on ComBank Credit Card ending '
          '1234. Last Statement Balance Rs. 120,000.00. Minimum Rs. 6,000.00 '
          'due by 05/12/2026. Please ignore if already paid.',
    ];

    for (final body in reminders) {
      test('skips the reminder "${body.substring(0, 30)}..."', () {
        final r = parse('COMBANK', body);
        expect(r.matched, isFalse);
        expect(r.skipReason, SmsSkipReason.notTransaction);
      });
    }

    test('a real alert with a promotional footer is kept, flagged', () {
      const body = 'LKR 2,500.00 debited to Ac No:12345XXXXX68 on 20/11/26 '
          'Enjoy 15% savings at SAMPLE MART with your card. T&C apply';
      final r = parse('HNB', body);
      expect(r.matched, isTrue);
      expect(r.amount, 2500.0);
      expect(SmsParser.doubtFor(sender: 'HNB', body: body),
          SmsDoubt.promotion);
    });

    test('reward points in a real alert are not a promotion', () {
      const body = 'LKR 1,200.00 debited to Ac No:12345XXXXX68 on 20/11/26 '
          'You earned 12 reward points.';
      expect(parse('HNB', body).matched, isTrue);
      expect(SmsParser.doubtFor(sender: 'HNB', body: body), isNull);
    });

    test('ordinary alerts have no doubt', () {
      for (final body in [
        hnbAlert,
        hnbReceipt,
        'Transfer Debit Rs 150.00 From A/C No XXXXXXXXXX123. Balance '
            'available Rs 10000.00 - Thank you for banking with BOC',
        'HNB SMS ALERT:INTERNET, Account:1540***8254,Location:Ride App, LK,'
            'Amount(Approx.):450.00 LKR,Av.Bal:9000.00 LKR',
      ]) {
        expect(SmsParser.doubtFor(sender: 'HNB', body: body), isNull,
            reason: body);
      }
    });

    test('older drafts that are promotions are flagged for review', () {
      expect(SmsParser.doubtFor(sender: 'COMBANK', body: promos.first),
          SmsDoubt.promotion);
      expect(SmsParser.doubtFor(sender: 'COMBANK', body: reminders.first),
          SmsDoubt.reminder);
    });
  });

  test('promotions and reminders without a payment are not transactions', () {
    expect(
        SmsParser.isNotTransaction(
            'Credit Cards: 20% savings on bills over Rs.5,000/- @ SAMPLE MART. '
            'Max Disc Rs.3,000/-*T&C Apply*'),
        isTrue);
    expect(
        SmsParser.isNotTransaction(
            'Dear Cardholder, The minimum payment of your credit card ending '
            'with 1234 is Rs.6,000.00. Kindly disregard if already settled.'),
        isTrue);
    expect(
        SmsParser.isNotTransaction('LKR 2,500.00 debited to Ac No:12345XXXXX68 '
            'on 20/11/26 Enjoy 15% savings at SAMPLE MART. T&C apply'),
        isFalse);
  });
}
