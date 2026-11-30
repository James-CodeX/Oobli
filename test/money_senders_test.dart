import 'package:flutter_test/flutter_test.dart';
import 'package:oobli/data/models/category.dart';
import 'package:oobli/data/models/transaction.dart';
import 'package:oobli/data/services/ai_service.dart';
import 'package:oobli/data/services/sms_parser.dart';
import 'package:oobli/data/services/transaction_categorizer.dart';
import 'package:oobli/domain/duplicates.dart';
import 'package:oobli/domain/money_moves.dart';

// Real I&M Bank messages, with names, numbers and codes changed.
const imReceived = 'You have received KES 15,624.00 from JOHN DOE KAMAU. Transaction Ref ID: 6007SXSM7483. '
    'Mpesa Ref ID: UKRKZ3VN51. Bank to Mpesa Ni Sare Kabisa with I&M Bank. Visit '
    'https://staywinning.imbankgroup.com/product/?state=done&p=legacy-builder&src=sms for more info.';
const imLoan = 'Your loan of KES 5,000.00 is successfully processed. Fee KES 575.00. Credit life KES 0.00. '
    'Excise duty KES 115.00. Due date 2026-12-29.';
const imToMpesa = 'Bank to M-PESA transfer of KES 1,000.00 to 254700000001 - Mary Wanjiku Njeri successfully processed. '
    'Transaction Ref ID: 6027FAMC4275. M-PESA Ref ID: UKTEU4ID36.';
const imToOwnMpesa = 'Bank to M-PESA transfer of KES 1,200.00 to 0700000002 - JANE WANJIRU MWANGI successfully processed. '
    'Transaction Ref ID: 6028XBJP3679. M-PESA Ref ID: UKTKZ481RY.';
// M-Pesa's side of [imToOwnMpesa].
const mpesaFromIm = 'UKTKZ481RY Confirmed.You have received Ksh1,200.00 from I&M BANK LIMITED on 29/11/26 at 8:28 PM '
    'New M-PESA balance is Ksh1,300.00.';

SmsMessage sms(String body, {String sender = 'IANDMBANK', DateTime? at}) =>
    SmsMessage(id: '${body.hashCode}', sender: sender, body: body, receivedAt: at ?? DateTime(2026, 11, 29, 17, 50));

class CountingAi implements AiService {
  CountingAi(this.category);
  final TxCategory category;
  final asked = <Map<String, dynamic>>[];

  @override
  Future<Map<String, AiCategory>> categorize(List<Map<String, dynamic>> items,
      {Map<String, TxCategory> rules = const {}}) async {
    asked.addAll(items);
    return {for (final i in items) i['id'] as String: AiCategory(category: category, merchant: '', confidence: 0.9)};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('which senders are read', () {
    test('banks by any spelling of their id', () {
      for (final (id, name) in [
        ('IANDMBANK', 'I&M Bank'),
        ('I&M BANK', 'I&M Bank'),
        ('KCB M-PESA', 'KCB M-Pesa'),
        ('KCB', 'KCB'),
        ('Equity Bank', 'Equity Bank'),
        ('NCBA_BANK', 'NCBA'),
        ('MPESA', 'M-Pesa'),
      ]) {
        expect(FinancialSenders.accepts(id, 'anything'), isTrue, reason: id);
        expect(FinancialSenders.displayName(id), name, reason: id);
      }
    });

    test('lenders, SACCOs, microfinance and wallets, known or not', () {
      expect(FinancialSenders.institution('TALA')?.lends, isTrue);
      expect(FinancialSenders.kind('AirtelMoney'), InstitutionKind.wallet);
      expect(FinancialSenders.kind('STIMA-SACCO'), InstitutionKind.sacco);
      expect(FinancialSenders.kind('NEWSACCO'), InstitutionKind.sacco);
      expect(FinancialSenders.kind('XYZ_MFB'), InstitutionKind.microfinance);
      expect(FinancialSenders.kind('PESAMKOPO'), InstitutionKind.lender);
      expect(FinancialSenders.accepts('SOMEBANK', 'hello'), isTrue);
    });

    test('an unknown business only when the message is about an account or a loan', () {
      expect(FinancialSenders.accepts('ZUKU', 'Your account 1234 has been credited with KES 3,000.'), isTrue);
      expect(FinancialSenders.accepts('NEWLENDR', 'Your loan of KES 2,000 has been sent to your M-PESA.'), isTrue);
      expect(FinancialSenders.accepts('NAIVAS', 'Shop this weekend and save KES 200 on cooking oil!'), isFalse);
    });

    test('never people or betting', () {
      expect(FinancialSenders.accepts('+254700000001', 'Your loan of KES 500'), isFalse);
      expect(FinancialSenders.accepts('0700000001', 'credited KES 500'), isFalse);
      expect(FinancialSenders.accepts('BETIKA', 'Your account has been credited with KES 500'), isFalse);
      expect(FinancialSenders.accepts('SPORTPESA', 'Your account has been credited with KES 500'), isFalse);
    });

    test('a catch-up only re-reads senders the old reader missed', () {
      expect(FinancialSenders.readBefore('MPESA'), isTrue);
      expect(FinancialSenders.readBefore('KCB M-PESA'), isTrue);
      expect(FinancialSenders.readBefore('IANDMBANK'), isFalse);
      expect(FinancialSenders.readBefore('TALA'), isFalse);
    });

    test('the native reader gets exact and partial ids', () {
      expect(FinancialSenders.patterns, containsAll(['=mpesa', 'iandm', 'tala', 'sacco', 'bank']));
    });
  });

  group('I&M Bank messages, on the phone', () {
    test('money received through M-Pesa', () {
      final p = BankParser.parse(sms(imReceived))!;
      expect(p.amount, 15624);
      expect(p.direction, TxDirection.inbound);
      expect(p.merchant, 'John Doe Kamau');
      expect(p.channel, TxChannel.received);
      expect(p.reference, 'UKRKZ3VN51');
    });

    test('a loan, with its fees as a separate charge', () {
      final all = BankParser.parseAll(sms(imLoan));
      expect(all, hasLength(2));
      final (loan, fees) = (all[0], all[1]);
      expect(loan.amount, 5000);
      expect(loan.direction, TxDirection.inbound);
      expect(loan.category, TxCategory.debt);
      expect(loan.merchant, 'I&M Bank loan');
      expect(fees.amount, 690);
      expect(fees.direction, TxDirection.out);
      expect(fees.category, TxCategory.fees);
      expect(transactionFingerprint(loan), isNot(transactionFingerprint(fees)));
      // "Due date 2026-12-29" is not when it happened.
      expect(loan.occurredAt, DateTime(2026, 11, 29, 17, 50));
    });

    test('bank to M-Pesa, to someone', () {
      final p = BankParser.parse(sms(imToMpesa))!;
      expect(p.amount, 1000);
      expect(p.direction, TxDirection.out);
      expect(p.merchant, 'Mary Wanjiku Njeri');
      expect(p.channel, TxChannel.send);
      expect(p.reference, 'UKTEU4ID36');
    });

    test('bank to your own M-Pesa is an own transfer on both sides, with no AI', () async {
      final ai = CountingAi(TxCategory.transfer);
      final out = await TransactionCategorizer(ai).categorize([
        BankParser.parse(sms(imToOwnMpesa))!,
        MpesaParser.parse(sms(mpesaFromIm, sender: 'MPESA'))!,
      ], rules: const {});
      expect(ai.asked, isEmpty);
      for (final t in out) {
        expect(t.category, TxCategory.ownTransfer);
        expect(t.confirmed, isTrue);
      }
    });
  });

  group('other banks, lenders and billers', () {
    test('common wordings are read on the phone', () {
      final paid = BankParser.parse(sms('You have paid KES 500.00 to NAIVAS WESTLANDS on 12/11/2026 at 10:00 AM. '
          'Ref FT2611ABC123.', sender: 'Equity Bank'))!;
      expect((paid.amount, paid.direction, paid.merchant), (500, TxDirection.out, 'Naivas Westlands'));

      final got = BankParser.parse(sms('Your account has been credited with KES 2,000.00 from PETER OTIENO. '
          'Avail Bal KES 9,000.00', sender: 'COOPBANK'))!;
      expect((got.amount, got.direction, got.merchant), (2000, TxDirection.inbound, 'Peter Otieno'));

      final cash = BankParser.parse(sms('Withdrawal of KES 3,000.00 at ATM KIMATHI ST on 12/11/2026 09:00.',
          sender: 'NCBA'))!;
      expect((cash.amount, cash.direction, cash.channel), (3000, TxDirection.out, TxChannel.withdraw));
    });

    test('loan apps: taken and repaid', () {
      final taken = BankParser.parse(sms('Your loan of Ksh 5,000 has been sent to your M-PESA. Repay Ksh 5,600 by 12 Dec.',
          sender: 'TALA'))!;
      expect((taken.direction, taken.category, taken.merchant), (TxDirection.inbound, TxCategory.debt, 'Tala loan'));

      final repaid = BankParser.parse(sms('Thank you, we have received your payment of KES 1,000. Your next installment '
          'is due on 5/1/2027.', sender: 'ZENKA'))!;
      expect((repaid.direction, repaid.category), (TxDirection.out, TxCategory.debt));
    });

    test('reminders, offers and codes are skipped, and cost no AI call', () {
      for (final body in [
        'Your loan of KES 5,500 is due on 12/12/2026. Pay via Paybill 123456.',
        'Get a loan of up to KES 50,000 today! Apply now.',
        'Your OTP is 123456. Do not share it with anyone.',
        'Your transfer of KES 2,000 is pending.',
      ]) {
        final m = sms(body, sender: 'TALA');
        expect(BankParser.isNoise(m), isTrue, reason: body);
        expect(BankParser.parseAll(m), isEmpty, reason: body);
        expect(BankParser.mayBeMoney(body), isFalse, reason: body);
      }
    });

    test('wording it cannot place goes to the AI', () {
      const body = 'Your A/C XXXX1234 has been debited KES 500.00 on 12/11/2026. Ref 98765432.';
      expect(BankParser.parse(sms(body, sender: 'ABSA')), isNull);
      expect(BankParser.mayBeMoney(body), isTrue);
    });
  });

  group('one payment, reported by two senders', () {
    Transaction tx(String id, double amount, TxDirection dir, TxCategory cat,
            {TxSource source = TxSource.mpesa, String merchant = 'Tala', String? ref, DateTime? at}) =>
        Transaction(
          id: id,
          fingerprint: id,
          amount: amount,
          direction: dir,
          merchant: merchant,
          category: cat,
          channel: source == TxSource.bank ? TxChannel.bank : TxChannel.received,
          source: source,
          occurredAt: at ?? DateTime(2026, 11, 29, 17, 50),
          reference: ref,
        );

    test('a loan app and M-Pesa with the same code: M-Pesa is kept', () {
      final groups = Duplicates.find([
        tx('app', 5000, TxDirection.inbound, TxCategory.debt, source: TxSource.bank, merchant: 'Tala loan', ref: 'UKAB123456',
            at: DateTime(2026, 11, 29, 18, 30)),
        tx('mpesa', 5000, TxDirection.inbound, TxCategory.debt, merchant: 'Tala Kenya Limited', ref: 'UKAB123456'),
      ]);
      expect(groups.single.keep.id, 'mpesa');
      expect(groups.single.extra.single.id, 'app');
    });

    test('a biller confirming an M-Pesa payment, with no shared code', () {
      final groups = Duplicates.find([
        tx('mpesa', 3000, TxDirection.out, TxCategory.utilities, merchant: 'Zuku', ref: 'UKZZ123456'),
        tx('zuku', 3000, TxDirection.out, TxCategory.other, source: TxSource.bank, merchant: 'ZUKU',
            at: DateTime(2026, 11, 29, 17, 52)),
      ]);
      expect(groups.single.keep.id, 'mpesa');
    });

    test('own money moving between bank and M-Pesa stays as two records', () {
      final bank = tx('bank', 1200, TxDirection.out, TxCategory.transfer, source: TxSource.bank, merchant: 'Jane',
          ref: 'UKTKZ481RY');
      final mpesa = tx('mpesa', 1200, TxDirection.inbound, TxCategory.bankWithdrawal, merchant: 'I&M Bank Limited',
          ref: 'UKTKZ481RY');
      expect(Duplicates.find([bank, mpesa]), isEmpty);
      final fixed = MoneyMoves.explained([bank, mpesa]);
      expect(fixed.map((t) => t.category).toSet(), {TxCategory.ownTransfer});
    });

    test('two different payments to the same biller are both kept', () {
      expect(
        Duplicates.find([
          tx('a', 3000, TxDirection.out, TxCategory.utilities, merchant: 'Zuku', ref: 'UKZZ123456'),
          tx('b', 3000, TxDirection.out, TxCategory.utilities, merchant: 'Zuku', ref: 'UKZZ654321'),
        ]),
        isEmpty,
      );
    });
  });
}
