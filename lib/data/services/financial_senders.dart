/// What kind of money service sent a message.
enum InstitutionKind { mpesa, bank, microfinance, sacco, lender, wallet, fund }

/// A money service Oobli knows by its SMS sender id.
class Institution {
  const Institution(this.name, this.kind, this.ids);

  /// How it is shown ("I&M Bank").
  final String name;
  final InstitutionKind kind;

  /// Normalised pieces of its sender ids ("imbank", "iandm"). One starting
  /// with `=` must match the whole sender id.
  final List<String> ids;

  /// Lenders: their messages are about loans even when they don't say so.
  bool get lends => kind == InstitutionKind.lender;
}

/// Which SMS senders Oobli reads. Matching is on a normalised (alphanumeric,
/// lower-case) sender id, so "M-PESA", "MPESA" and "Mpesa" all match.
///
/// Three layers, so new banks, SACCOs and loan apps work without an update:
/// 1. known services by name (below);
/// 2. sender ids that say what they are ("...BANK", "...SACCO", "...MFB");
/// 3. any other business sender (never a phone number) whose message talks
///    about an account, a wallet or a loan.
/// Personal chats come from phone numbers and are never read.
abstract final class FinancialSenders {
  static const known = <Institution>[
    Institution('M-Pesa', InstitutionKind.mpesa, ['=mpesa']),
    // Banks
    Institution('Absa', InstitutionKind.bank, ['absa', 'barclays']),
    Institution('Access Bank', InstitutionKind.bank, ['accessbank']),
    Institution('Bank of Africa', InstitutionKind.bank, ['bankofafrica', 'boakenya']),
    Institution('Bank of Baroda', InstitutionKind.bank, ['baroda']),
    Institution('Bank of India', InstitutionKind.bank, ['bankofindia']),
    Institution('Citibank', InstitutionKind.bank, ['citibank']),
    Institution('Consolidated Bank', InstitutionKind.bank, ['consolidated']),
    Institution('Co-op Bank', InstitutionKind.bank, ['coop', 'cooperative', 'mcoopcash']),
    Institution('Credit Bank', InstitutionKind.bank, ['creditbank']),
    Institution('DIB Bank', InstitutionKind.bank, ['dibkenya', 'dibbank', 'dubaiislamic']),
    Institution('DTB', InstitutionKind.bank, ['dtb', 'diamondtrust']),
    Institution('Ecobank', InstitutionKind.bank, ['ecobank']),
    Institution('Equity Bank', InstitutionKind.bank, ['equity', 'equitel']),
    Institution('Family Bank', InstitutionKind.bank, ['familybank', 'pesapap']),
    Institution('First Community Bank', InstitutionKind.bank, ['firstcommunity', 'fcbkenya']),
    Institution('GTBank', InstitutionKind.bank, ['gtbank', 'guarantytrust']),
    Institution('Guardian Bank', InstitutionKind.bank, ['guardianbank']),
    Institution('Gulf African Bank', InstitutionKind.bank, ['gulfbank', 'gulfafrican']),
    Institution('Habib Bank', InstitutionKind.bank, ['habib']),
    Institution('HF Group', InstitutionKind.bank, ['hfgroup', 'housingfinance', 'hfwhizz']),
    Institution('I&M Bank', InstitutionKind.bank, ['imbank', 'iandm', 'imkenya']),
    Institution('KCB M-Pesa', InstitutionKind.lender, ['kcbmpesa']),
    Institution('KCB', InstitutionKind.bank, ['kcb']),
    Institution('Kingdom Bank', InstitutionKind.bank, ['kingdombank']),
    Institution('Mayfair Bank', InstitutionKind.bank, ['mayfair']),
    Institution('Middle East Bank', InstitutionKind.bank, ['middleeastbank', 'mebkenya']),
    Institution('M Oriental Bank', InstitutionKind.bank, ['moriental', 'orientalbank']),
    Institution('National Bank', InstitutionKind.bank, ['nationalbank', 'nbk']),
    Institution('NCBA', InstitutionKind.bank, ['ncba', '=loop', 'loopkenya']),
    Institution('Paramount Bank', InstitutionKind.bank, ['paramount']),
    Institution('Postbank', InstitutionKind.bank, ['postbank']),
    Institution('Premier Bank', InstitutionKind.bank, ['premierbank']),
    Institution('Prime Bank', InstitutionKind.bank, ['primebank']),
    Institution('SBM Bank', InstitutionKind.bank, ['sbmbank', '=sbm']),
    Institution('Sidian Bank', InstitutionKind.bank, ['sidian']),
    Institution('Stanbic', InstitutionKind.bank, ['stanbic']),
    Institution('Standard Chartered', InstitutionKind.bank, ['stanchart', 'standardchartered']),
    Institution('UBA', InstitutionKind.bank, ['=uba', 'ubakenya']),
    Institution('Victoria Bank', InstitutionKind.bank, ['victoriabank']),
    // Microfinance
    Institution('Faulu', InstitutionKind.microfinance, ['faulu']),
    Institution('KWFT', InstitutionKind.microfinance, ['kwft', 'kenyawomen']),
    Institution('Rafiki', InstitutionKind.microfinance, ['rafiki']),
    Institution('SMEP', InstitutionKind.microfinance, ['smep']),
    Institution('Caritas', InstitutionKind.microfinance, ['caritas']),
    Institution('Sumac', InstitutionKind.microfinance, ['sumac']),
    Institution('LOLC', InstitutionKind.microfinance, ['lolc']),
    Institution('Maisha', InstitutionKind.microfinance, ['maishamfb', 'maishabank']),
    Institution('U&I', InstitutionKind.microfinance, ['uandi', 'uimfb']),
    Institution('Uwezo', InstitutionKind.microfinance, ['uwezo']),
    Institution('Musoni', InstitutionKind.microfinance, ['musoni']),
    // SACCOs whose ids don't say "sacco"
    Institution('Unaitas', InstitutionKind.sacco, ['unaitas']),
    Institution('Kenya Police Sacco', InstitutionKind.sacco, ['kenpol', 'kenyapolice']),
    Institution('Imarisha', InstitutionKind.sacco, ['imarisha']),
    Institution('Kimisitu', InstitutionKind.sacco, ['kimisitu']),
    Institution('Hazina', InstitutionKind.sacco, ['hazina']),
    Institution('Ukulima', InstitutionKind.sacco, ['ukulima']),
    Institution('Mwalimu', InstitutionKind.sacco, ['mwalimu']),
    Institution('Stima', InstitutionKind.sacco, ['stima']),
    // Loan apps and lenders
    Institution('Tala', InstitutionKind.lender, ['tala']),
    Institution('Branch', InstitutionKind.lender, ['branch']),
    Institution('Zenka', InstitutionKind.lender, ['zenka']),
    Institution('Okash', InstitutionKind.lender, ['okash']),
    Institution('Timiza', InstitutionKind.lender, ['timiza']),
    Institution('Zidisha', InstitutionKind.lender, ['zidisha']),
    Institution('iPesa', InstitutionKind.lender, ['ipesa']),
    Institution('Opesa', InstitutionKind.lender, ['opesa']),
    Institution('Kashway', InstitutionKind.lender, ['kashway']),
    Institution('Haraka', InstitutionKind.lender, ['haraka']),
    Institution('Berry', InstitutionKind.lender, ['berrycredit', 'berryloan']),
    Institution('M-Kopa', InstitutionKind.lender, ['mkopa']),
    Institution('Watu', InstitutionKind.lender, ['=watu', 'watucredit']),
    Institution('Mogo', InstitutionKind.lender, ['mogo']),
    Institution('Platinum Credit', InstitutionKind.lender, ['platinumcredit']),
    Institution('Letshego', InstitutionKind.lender, ['letshego']),
    Institution('Okolea', InstitutionKind.lender, ['okolea']),
    Institution('Stawika', InstitutionKind.lender, ['stawika']),
    Institution('Hustler Fund', InstitutionKind.lender, ['hustler']),
    Institution('Lipa Later', InstitutionKind.lender, ['lipalater']),
    // Wallets and payments
    Institution('Airtel Money', InstitutionKind.wallet, ['airtelmoney']),
    Institution('T-Kash', InstitutionKind.wallet, ['tkash']),
    Institution('PesaLink', InstitutionKind.wallet, ['pesalink']),
    // Money market and unit trust funds
    Institution('Ziidi', InstitutionKind.fund, ['ziidi']),
    Institution('Etica', InstitutionKind.fund, ['etica']),
  ];

  /// Sender ids that say what they are, for services not listed above.
  static const _kindWords = <String, InstitutionKind>{
    'sacco': InstitutionKind.sacco,
    'microfinance': InstitutionKind.microfinance,
    'mfb': InstitutionKind.microfinance,
    'mfi': InstitutionKind.microfinance,
    'bank': InstitutionKind.bank,
    'loan': InstitutionKind.lender,
    'lend': InstitutionKind.lender,
    'mkopo': InstitutionKind.lender,
    'credit': InstitutionKind.lender,
    'finance': InstitutionKind.microfinance,
    'capital': InstitutionKind.lender,
    'wallet': InstitutionKind.wallet,
    'mmf': InstitutionKind.fund,
    'unittrust': InstitutionKind.fund,
  };

  /// Betting and gaming wallets: their deposits and wins mirror M-Pesa
  /// payments and are not money in the user's accounts.
  static final _never = RegExp(excluded.join('|'));

  /// What a message from an unknown business must mention to be read.
  static final _aboutAccounts = RegExp(
    r'\bloans?\b|disburs|repay|\ba/c\b|\byour (?:account|acc|wallet|savings)\b|\bcredited\b|\bdebited\b',
    caseSensitive: false,
  );

  static String normalise(String sender) => sender.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Phone numbers: people, not services.
  static bool isPerson(String sender) {
    final s = sender.replaceAll(RegExp(r'[\s+()-]'), '');
    return RegExp(r'^\d{7,}$').hasMatch(s);
  }

  static bool _matches(String id, String s) => id.startsWith('=') ? s == id.substring(1) : s.contains(id);

  /// The known service behind [sender], the one with the longest matching id
  /// ("KCB M-PESA" is KCB M-Pesa, not KCB).
  static Institution? institution(String sender) {
    final s = normalise(sender);
    if (s.isEmpty || _never.hasMatch(s)) return null;
    Institution? best;
    var bestLength = 0;
    for (final i in known) {
      for (final id in i.ids) {
        if (_matches(id, s) && id.length > bestLength) {
          best = i;
          bestLength = id.length;
        }
      }
    }
    return best;
  }

  /// What kind of service [sender] is, from its name; `null` when it does
  /// not say.
  static InstitutionKind? kind(String sender) {
    final known = institution(sender);
    if (known != null) return known.kind;
    final s = normalise(sender);
    if (isPerson(sender) || _never.hasMatch(s)) return null;
    for (final e in _kindWords.entries) {
      if (s.contains(e.key)) return e.value;
    }
    return null;
  }

  static bool isMpesa(String sender) => normalise(sender) == 'mpesa';

  /// Whether a message from [sender] saying [body] should be read.
  static bool accepts(String sender, String body) {
    if (isPerson(sender) || _never.hasMatch(normalise(sender))) return false;
    if (kind(sender) != null) return true;
    return _aboutAccounts.hasMatch(body);
  }

  /// Senders the reader before version 2 read. Older messages from these were
  /// already imported; a catch-up only needs the rest.
  static bool readBefore(String sender) {
    const old = [
      'equity', 'kcb', 'coop', 'ncba', 'absa', 'stanbic', 'imbank', 'familybank', 'dtb', 'stanchart',
      'standardchartered', 'nationalbank', 'sidian', 'kingdombank', 'faulu', 'hfgroup', 'gulfbank',
      'creditbank', 'primebank',
    ];
    final s = normalise(sender);
    return s == 'mpesa' || old.any(s.contains);
  }

  /// A readable name for [sender] ("KCB M-PESA" -> "KCB M-Pesa").
  static String displayName(String sender) {
    final known = institution(sender);
    if (known != null) return known.name;
    final words = sender.trim().split(RegExp(r'[\s_-]+')).where((w) => w.isNotEmpty);
    return words.map((w) => w.length <= 4 ? w.toUpperCase() : w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
  }

  /// Sender patterns for the native inbox reader: these are read whatever the
  /// message says. `=` marks an exact sender id.
  static List<String> get patterns => [
        for (final i in known) ...i.ids,
        ..._kindWords.keys,
      ];

  /// Business senders whose ids contain these are never read.
  static const excluded = ['bet', 'sportpesa', 'mozzart', 'shabiki', 'jackpot', 'lotto', 'casino', 'aviator'];
}
