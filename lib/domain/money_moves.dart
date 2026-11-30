import '../data/models/category.dart';
import '../data/models/transaction.dart';
import 'duplicates.dart';

/// Money that went out and came straight back (or the reverse): a refund, a
/// friend returning cash, a reversed payment. Neither side is real spending
/// or income.
class MoneyMove {
  const MoneyMove(this.first, this.second);

  final Transaction first;
  final Transaction second;

  List<Transaction> get both => [first, second];
}

/// Spots the user moving their own money, so it doesn't inflate spending or
/// income: sending to themselves, and out-and-back round trips.
abstract final class MoneyMoves {
  /// How far apart the two halves of a round trip can be.
  static const window = Duration(hours: 72);

  /// Categories that already describe the movement and must be kept.
  static const _meaningful = {
    TxCategory.ownTransfer,
    TxCategory.savings,
    TxCategory.debt,
    TxCategory.bankWithdrawal,
  };

  /// Whether [merchant] is the account owner, e.g. Send Money to your own
  /// second line. Needs two matching names: one name alone is too common.
  static bool isOwner(String merchant, String? ownerName) {
    if (ownerName == null || ownerName.trim().isEmpty) return false;
    final mine = _names(ownerName);
    if (mine.length < 2) return false;
    final theirs = _names(merchant);
    return mine.where(theirs.contains).length >= 2;
  }

  static Set<String> _names(String s) =>
      Transaction.merchantKey(s).split(' ').where((w) => w.length >= 2 && !_digits.hasMatch(w)).toSet();
  static final _digits = RegExp(r'^\d+$');

  /// Out-and-back pairs: same counterparty, same amount, opposite directions,
  /// within [window]. Only unconfirmed transactions are paired, so anything
  /// the user already decided stays as it is. Each transaction pairs once.
  static List<MoneyMove> roundTrips(Iterable<Transaction> transactions) {
    final candidates = transactions
        .where((t) =>
            !t.confirmed &&
            !_meaningful.contains(t.category) &&
            t.channel != TxChannel.withdraw &&
            t.channel != TxChannel.deposit &&
            Transaction.merchantKey(t.merchant).isNotEmpty)
        .toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

    final used = <String>{};
    final moves = <MoneyMove>[];
    for (var i = 0; i < candidates.length; i++) {
      final a = candidates[i];
      if (used.contains(a.id)) continue;
      final key = Transaction.merchantKey(a.merchant);
      for (var j = i + 1; j < candidates.length; j++) {
        final b = candidates[j];
        if (b.occurredAt.difference(a.occurredAt) > window) break;
        if (used.contains(b.id) || b.direction == a.direction) continue;
        if ((b.amount - a.amount).abs() > 1) continue;
        if (Transaction.merchantKey(b.merchant) != key) continue;
        used
          ..add(a.id)
          ..add(b.id);
        moves.add(MoneyMove(a, b));
        break;
      }
    }
    return moves;
  }

  /// How close a bank's loan repayment and the M-Pesa payment that funded it
  /// must be.
  static const loanWindow = Duration(hours: 3);

  /// M-Pesa payments that a bank's own message explains, with their fixed
  /// copies. Only unconfirmed transactions change.
  ///
  /// * A bank message and an M-Pesa message with the same M-Pesa code and
  ///   the money going opposite ways ("received in a/c ... M-PESA Ref X", or
  ///   "Bank to M-PESA transfer ... M-PESA Ref ID X") prove the user moved
  ///   their own money: both are own transfers, and certain. Without a shared
  ///   reference, for a top-up, the
  ///   same amount minutes apart, with the M-Pesa side naming the bank, is
  ///   just as clear.
  /// * A bank loan repayment with a same-amount M-Pesa payment to that bank
  ///   shortly before: the bank's message is the repayment, so the M-Pesa
  ///   side only moved the money there. That is a likely answer, so the
  ///   user is asked.
  static List<Transaction> explained(Iterable<Transaction> transactions) {
    final all = transactions.toList();
    final changed = <String, Transaction>{};
    // The same M-Pesa code on an M-Pesa message and a bank message, money
    // going opposite ways: own money moving between M-Pesa and the bank.
    final mpesa = <String, List<Transaction>>{};
    for (final t in all) {
      if (t.source == TxSource.mpesa && t.reference != null) (mpesa[t.reference!] ??= []).add(t);
    }
    for (final b in all) {
      if (b.source != TxSource.bank || b.reference == null) continue;
      for (final m in mpesa[b.reference] ?? const <Transaction>[]) {
        if (m.direction == b.direction || (m.amount - b.amount).abs() >= 0.5) continue;
        for (final t in [b, m]) {
          if (!t.confirmed) {
            changed[t.id] = t.copyWith(category: TxCategory.ownTransfer, aiCategorized: false, confirmed: true);
          }
        }
      }
    }
    for (final credit in all) {
      if (credit.source != TxSource.bank || credit.isOutgoing || credit.category != TxCategory.ownTransfer) continue;
      if (credit.confirmed || changed.containsKey(credit.id)) continue;
      final bank = Duplicates.institution(credit.merchant);
      for (final t in all) {
        if (t.source != TxSource.mpesa || !t.isOutgoing || changed.containsKey(t.id)) continue;
        if (t.confirmed && t.category != TxCategory.ownTransfer) continue;
        if ((t.amount - credit.amount).abs() >= 0.5) continue;
        if (t.occurredAt.difference(credit.occurredAt).abs() > Duplicates.window) continue;
        if (Duplicates.institution(t.merchant).intersection(bank).isEmpty) continue;
        changed[credit.id] = credit.copyWith(aiCategorized: false, confirmed: true);
        if (!t.confirmed) {
          changed[t.id] = t.copyWith(category: TxCategory.ownTransfer, aiCategorized: false, confirmed: true);
        }
        break;
      }
    }
    for (final repaid in all) {
      if (repaid.source != TxSource.bank || !repaid.isOutgoing || repaid.category != TxCategory.debt) continue;
      final bank = Transaction.merchantKey(repaid.merchant).split(' ').first;
      if (bank.isEmpty) continue;
      for (final t in all) {
        if (t.source != TxSource.mpesa || !t.isOutgoing || t.confirmed) continue;
        if (t.category == TxCategory.ownTransfer || changed.containsKey(t.id)) continue;
        if ((t.amount - repaid.amount).abs() > 1) continue;
        if (t.occurredAt.difference(repaid.occurredAt).abs() > loanWindow) continue;
        if (!Transaction.merchantKey(t.merchant).split(' ').contains(bank)) continue;
        changed[t.id] = t.copyWith(category: TxCategory.ownTransfer, aiCategorized: true, confirmed: false);
        break;
      }
    }
    return changed.values.toList();
  }
}
