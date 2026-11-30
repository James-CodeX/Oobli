import '../data/models/category.dart';
import '../data/models/transaction.dart';

/// One payment that was saved more than once, because several messages told
/// of it (banks often send two for a loan repayment), or because it was read
/// again in a later sync.
class DuplicateGroup {
  const DuplicateGroup(this.keep, this.extra);

  /// The copy that stays: the best reading of the payment.
  final Transaction keep;

  /// The copies to remove.
  final List<Transaction> extra;
}

/// Spots copies of one payment. Matching is on the money itself (same
/// amount, same direction, minutes apart, same lender, bank or biller), not
/// on how the message was worded or read. Three kinds of copy:
/// * banks and lenders sending two messages for one loan or savings payment;
/// * M-Pesa and a bank, lender or biller both reporting one payment, with
///   the same M-Pesa code;
/// * the same, without a shared code: a lender or biller confirming a payment
///   M-Pesa reported, minutes apart and naming the same business.
abstract final class Duplicates {
  /// How far apart two messages about one payment can be.
  static const window = Duration(minutes: 5);

  /// Where banks send several messages for one payment.
  static const _kinds = {TxCategory.debt, TxCategory.savings};

  /// Two sides of moving your own money, never copies of each other.
  static const _ownMoves = {TxCategory.ownTransfer, TxCategory.bankWithdrawal};

  /// Words that name a product, not who holds the money.
  static const _filler = {
    'loan', 'loans', 'mobile', 'mobi', 'bank', 'account', 'savings', 'saving', 'to', 'from', 'the', 'of',
    'for', 'payment', 'repayment', 'm', 'pesa', 'mpesa', 'ltd', 'limited', 'kenya', 'plc', 'advance', 'salary',
    'fees', 'group', 'co', 'company',
  };
  static final _digits = RegExp(r'^\d+$');

  /// The lender, bank or savings place a merchant names: "KCB Mobi Loan" and
  /// "KCB loan" are both {kcb}.
  static Set<String> institution(String merchant) => Transaction.merchantKey(merchant)
      .split(' ')
      .where((w) => w.length >= 2 && !_filler.contains(w) && !_digits.hasMatch(w))
      .toSet();

  static bool _crossSource(Transaction a, Transaction b) =>
      {a.source, b.source}.containsAll(const {TxSource.mpesa, TxSource.bank});

  /// Whether [a] and [b] are the same payment.
  static bool same(Transaction a, Transaction b) {
    if (a.id == b.id || a.direction != b.direction) return false;
    if ((a.amount - b.amount).abs() >= 0.5) return false;
    // M-Pesa and the other side both quote the M-Pesa code.
    if (_crossSource(a, b) && a.reference != null && a.reference == b.reference) return true;
    if (a.occurredAt.difference(b.occurredAt).abs() > window) return false;
    // Every M-Pesa code is its own payment: two codes are two payments.
    final twoCodes = a.source == TxSource.mpesa &&
        b.source == TxSource.mpesa &&
        a.reference != null &&
        b.reference != null &&
        a.reference != b.reference;
    if (twoCodes) return false;
    if (institution(a.merchant).intersection(institution(b.merchant)).isEmpty) return false;
    if (_kinds.contains(a.category) && _kinds.contains(b.category)) return true;
    // A lender or biller confirming what M-Pesa reported. Money moved between
    // M-Pesa and the user's own bank is two records on purpose.
    return _crossSource(a, b) && !_ownMoves.contains(a.category) && !_ownMoves.contains(b.category);
  }

  /// Groups of copies in [transactions], each with the copy to keep.
  static List<DuplicateGroup> find(Iterable<Transaction> transactions) {
    final sorted = transactions.toList()..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    final groupOf = <String, List<Transaction>>{};
    void join(Transaction a, Transaction b) {
      final ga = groupOf[a.id], gb = groupOf[b.id];
      if (ga == null && gb == null) {
        final g = [a, b];
        groupOf[a.id] = g;
        groupOf[b.id] = g;
      } else if (gb == null) {
        ga!.add(b);
        groupOf[b.id] = ga;
      } else if (ga == null) {
        gb.add(a);
        groupOf[a.id] = gb;
      } else if (!identical(ga, gb)) {
        ga.addAll(gb);
        for (final t in gb) {
          groupOf[t.id] = ga;
        }
      }
    }

    // Shared M-Pesa codes, however far apart the messages arrived.
    final byCode = <String, List<Transaction>>{};
    for (final t in sorted) {
      if (t.reference != null) (byCode[t.reference!] ??= []).add(t);
    }
    for (final g in byCode.values) {
      for (var i = 0; i < g.length; i++) {
        for (var j = i + 1; j < g.length; j++) {
          if (same(g[i], g[j])) join(g[i], g[j]);
        }
      }
    }
    // Everything else: minutes apart.
    for (var i = 0; i < sorted.length; i++) {
      final a = sorted[i];
      for (var j = i + 1; j < sorted.length; j++) {
        final b = sorted[j];
        if (b.occurredAt.difference(a.occurredAt) > window) break;
        if (same(a, b)) join(a, b);
      }
    }
    final groups = <List<Transaction>>{for (final g in groupOf.values) g};
    return [
      for (final g in groups)
        () {
          final ranked = [...g]..sort(_better);
          return DuplicateGroup(ranked.first, ranked.skip(1).toList());
        }(),
    ];
  }

  /// Best copy first: one with a transaction code, then one read on the
  /// phone (not guessed by the AI), then M-Pesa's own record, then the
  /// earliest.
  static int _better(Transaction a, Transaction b) {
    int score(Transaction t) => (t.reference != null ? 2 : 0) + (t.aiCategorized ? 0 : 1);
    final byScore = score(b) - score(a);
    if (byScore != 0) return byScore;
    final mpesa = (b.source == TxSource.mpesa ? 1 : 0) - (a.source == TxSource.mpesa ? 1 : 0);
    if (mpesa != 0) return mpesa;
    final byTime = a.occurredAt.compareTo(b.occurredAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }
}
