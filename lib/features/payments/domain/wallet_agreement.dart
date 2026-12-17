/// Payment screens D-4b (contract.json#cardPayments.walletAgreement, since
/// 0.18.226): the later-charge agreement of Apple Pay / Google Pay. [text]
/// is the server's, already in the rider's language with the wallet's name
/// filled in; the app shows it as received. [accepted]: this rider agreed
/// to this [version] of this wallet type (the server remembers it).
class WalletAgreement {
  const WalletAgreement({
    required this.version,
    required this.text,
    required this.accepted,
  });

  final int version;
  final String text;
  final bool accepted;
}
