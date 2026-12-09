class RideCatalogItem {
  const RideCatalogItem({
    required this.id,
    required this.image,
    required this.name,
    required this.note,
    required this.arrival,
    required this.etaMin,
    required this.price,
    required this.seats,
    this.badge,
    this.glyph,
    this.currency = 'SEK',
    this.line,
    this.badgeText,
    this.badgeColour,
    bool? badgeOn,
    bool? badgeAlways,
    this.badgeFromServer = false,
  }) : _badgeOn = badgeOn,
       _badgeAlways = badgeAlways;

  final String id;
  final String image;
  final String name;
  final String note;
  final String arrival;
  final int etaMin;

  /// The list price in whole units of [currency].
  final double price;

  /// ISO-4217 code of [price]. The list is not per zone: a pickup in a
  /// zone with another currency shows the quote, never this price.
  final String currency;
  final int seats;

  /// The badge key or word the list shows today (`RECOMMENDED`, `FASTER`,
  /// a legacy `/ride-types` word); null = no badge.
  final String? badge;
  final String? glyph;

  /// Contract 0.18.208: the server badge's word per language (`sv`, `en`,
  /// `fr`), shown in capitals; null for a built-in badge.
  final Map<String, String>? badgeText;

  /// The server badge's upper-case `#RRGGBB`; null = the default blue.
  final String? badgeColour;

  /// true when the server sent a badge object for this ride: its `on`
  /// decides, the built-in badge is never used (Fable round 3, fix 3).
  final bool badgeFromServer;

  final bool? _badgeOn;
  final bool? _badgeAlways;

  /// Whether a badge is shown at all.
  bool get badgeOn => _badgeOn ?? badge != null;

  /// true = permanent on the frame's top edge; false = before the
  /// description, closing after 1.6 s. Built-in: RECOMMENDED is always
  /// shown, FASTER is not (as the server seeds them).
  bool get badgeAlways => _badgeAlways ?? badge == 'RECOMMENDED';

  /// Contract v0.7.1: the sub-line the admin wrote under the car type's
  /// name, per app language (`catalog.categories[].line { sv, fr, en }`);
  /// null when the catalog has none (the built-in [note] is shown).
  final Map<String, String>? line;

  /// The sub-line in [languageCode], else null.
  String? lineIn(String languageCode) {
    final text = line?[languageCode]?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}

class RidePaymentItem {
  const RidePaymentItem({
    required this.brand,
    required this.name,
    required this.detail,
  });

  final String brand;
  final String name;
  final String detail;
}
