/// A saved card: only the brand, the last four digits, the expiry and the
/// name; never a full number. The payment partner's vault holds the card
/// and this is a reference to it. In the demo it is [SavedCard.demo].
class SavedCard {
  const SavedCard({
    required this.id,
    required this.brand,
    required this.last4,
    required this.expMonth,
    required this.expYear,
    required this.holder,
  });

  final String id;

  /// 'visa' or 'mastercard'.
  final String brand;
  final String last4;
  final int expMonth;

  /// Four digits, e.g. 2028.
  final int expYear;
  final String holder;

  /// Fable plan step 16 (owner order): the demo's one fixed fake saved card
  /// (Visa •••• 4242, the payment partner's public test number's last four).
  static const demo = SavedCard(
    id: 'demo-visa-4242',
    brand: 'visa',
    last4: '4242',
    expMonth: 12,
    expYear: 2034,
    // No name: the demo card belongs to no one and the name is never shown.
    holder: '',
  );

  /// A card is usable through the last day of its expiry month.
  static bool expiryInFuture(int month, int year, {DateTime? now}) {
    final today = now ?? DateTime.now();
    if (year > today.year) return true;
    if (year < today.year) return false;
    return month >= today.month;
  }

  /// Payment screens D-1: past its expiry month (a card is valid through
  /// the end of that month).
  bool expiredAt(DateTime now) => !expiryInFuture(expMonth, expYear, now: now);

  /// [expiredAt] today.
  bool get expired => expiredAt(DateTime.now());

  /// The payment-method brand used across ride selection: `card:<id>`.
  String get methodBrand => 'card:$id';

  /// "Visa •••• 4242".
  String get displayName => '${brandLabel(brand)} •••• $last4';

  /// "08/28".
  String get expiryLabel =>
      '${expMonth.toString().padLeft(2, '0')}/'
      '${(expYear % 100).toString().padLeft(2, '0')}';

  static String brandLabel(String brand) {
    switch (brand) {
      case 'visa':
        return 'Visa';
      case 'mastercard':
        return 'Mastercard';
      default:
        return 'Card';
    }
  }

  Map<String, Object> toJson() => {
    'id': id,
    'brand': brand,
    'last4': last4,
    'expMonth': expMonth,
    'expYear': expYear,
    'holder': holder,
  };

  static SavedCard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final brand = raw['brand'];
    final last4 = raw['last4'];
    final expMonth = raw['expMonth'];
    final expYear = raw['expYear'];
    final holder = raw['holder'];
    if (id is! String ||
        brand is! String ||
        last4 is! String ||
        expMonth is! int ||
        expYear is! int ||
        holder is! String) {
      return null;
    }
    return SavedCard(
      id: id,
      brand: brand,
      last4: last4,
      expMonth: expMonth,
      expYear: expYear,
      holder: holder,
    );
  }
}
