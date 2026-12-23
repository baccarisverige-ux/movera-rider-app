/// Contract v0.18.192 `RiderAppConfig.searchingSheet` (owner 2026-11-30
/// "Ok so now build", `contract.json#searchingSheet`): the searching sheet
/// cards of the zone, the auto-advance seconds (one round), the game switch
/// and the popup picture. The server always serves it complete; the app still
/// reads every value defensively (a missing or bad one = the default).
class SearchingCardSettings {
  const SearchingCardSettings({
    required this.id,
    this.on = true,
    this.image,
    required this.title,
    required this.text,
    required this.button,
  });

  /// `safety`, `payment`, `places` or `game`.
  final String id;
  final bool on;

  /// An https link or a `data:image/...;base64,` picture; null = built-in.
  /// Set by the app itself, never by the server: an `assets/` picture.
  final String? image;
  final Map<String, String> title;
  final Map<String, String> text;
  final Map<String, String> button;

  String _pick(Map<String, String> m, String lang) =>
      m[lang] ?? m['en'] ?? m.values.first;
  String titleIn(String lang) => _pick(title, lang);
  String textIn(String lang) => _pick(text, lang);
  String buttonIn(String lang) => _pick(button, lang);
}

class SearchingSheetSettings {
  const SearchingSheetSettings({
    this.autoAdvanceSeconds = 10,
    this.gameOn = true,
    this.popupImage,
    this.cards = defaultCards,
  });

  /// The zone's settings as last read (the sheets after accept read it).
  static SearchingSheetSettings current = const SearchingSheetSettings();

  static const ids = ['safety', 'payment', 'places', 'game'];

  /// configDefaults.searchingSheet (the owner's order and texts).
  static const defaultCards = <SearchingCardSettings>[
    SearchingCardSettings(
      id: 'safety',
      title: {
        'sv': 'Din trygghet',
        'fr': 'Votre sécurité',
        'en': 'Your safety',
      },
      text: {
        'sv': 'Kolla registreringsnummer och förarens namn.',
        'fr': 'Vérifiez la plaque et le nom du chauffeur.',
        'en': "Check the plate number and the driver's name.",
      },
      button: {'sv': 'Säkerhet', 'fr': 'Sécurité', 'en': 'Safety'},
    ),
    SearchingCardSettings(
      id: 'payment',
      title: {
        'sv': 'Betala i bilen',
        'fr': 'Payer à bord',
        'en': 'Pay in the car',
      },
      text: {
        'sv': 'Kort, mobil eller kontant när resan är klar.',
        'fr': 'Carte, mobile ou espèces à la fin de la course.',
        'en': 'Card, phone or cash when the ride is over.',
      },
      button: {
        'sv': 'Så funkar det',
        'fr': 'Comment ça marche',
        'en': 'How it works',
      },
    ),
    SearchingCardSettings(
      id: 'places',
      title: {
        'sv': 'Spara dina platser',
        'fr': 'Enregistrez vos adresses',
        'en': 'Save your places',
      },
      text: {
        'sv': 'Lägg till Hem och Jobb.',
        'fr': 'Ajoutez Domicile et Travail.',
        'en': 'Add Home and Work.',
      },
      button: {
        'sv': 'Sparade platser',
        'fr': 'Adresses enregistrées',
        'en': 'Saved places',
      },
    ),
    SearchingCardSettings(
      id: 'game',
      title: {'sv': 'Movera Race', 'fr': 'Movera Race', 'en': 'Movera Race'},
      text: {
        'sv': 'Väj för bilarna och ta M-mynten.',
        'fr': 'Évitez les voitures et attrapez les pièces M.',
        'en': 'Dodge the cars and take the M coins.',
      },
      button: {'sv': 'Spela', 'fr': 'Jouer', 'en': 'Play'},
    ),
  ];

  /// 0 = no auto-advance; else 3-60 s, one round.
  final int autoAdvanceSeconds;
  final bool gameOn;
  final String? popupImage;

  /// Every card, in the order shown (switched-off ones included).
  final List<SearchingCardSettings> cards;

  /// The cards the stack shows: on, and the game only when [gameOn].
  List<SearchingCardSettings> get shown => [
    for (final c in cards)
      if (c.on && (c.id != 'game' || gameOn)) c,
  ];

  /// [shown] for one ride: "Pay in the car" only on a ride paid in the car.
  List<SearchingCardSettings> shownFor({required bool payInCar}) => [
    for (final c in shown)
      if (payInCar || c.id != 'payment') c,
  ];

  static bool validImage(Object? v) {
    if (v is! String) return false;
    if (v.startsWith('https://')) return v.length <= 2048 && !v.contains(' ');
    return RegExp(
          r'^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$',
        ).hasMatch(v) &&
        v.length <= 150000;
  }

  static Map<String, String> _lang(
    Object? raw,
    Map<String, String> base,
    int max,
  ) {
    final out = Map<String, String>.of(base);
    if (raw is Map) {
      for (final lang in const ['sv', 'fr', 'en']) {
        final v = raw[lang];
        if (v is String && v.trim().isNotEmpty && v.length <= max) {
          out[lang] = v;
        }
      }
    }
    return out;
  }

  factory SearchingSheetSettings.fromWire(Object? raw) {
    if (raw is! Map) return const SearchingSheetSettings();
    final seen = <String>{};
    final cards = <SearchingCardSettings>[];
    final list = raw['cards'];
    if (list is List) {
      for (final c in list) {
        if (c is! Map) continue;
        final id = c['id'];
        if (id is! String || !ids.contains(id) || seen.contains(id)) continue;
        seen.add(id);
        final base = {for (final d in defaultCards) d.id: d}[id]!;
        cards.add(
          SearchingCardSettings(
            id: id,
            on: c['on'] is bool ? c['on'] as bool : true,
            image: validImage(c['image']) ? c['image'] as String : null,
            title: _lang(c['title'], base.title, 80),
            text: _lang(c['text'], base.text, 160),
            button: _lang(c['button'], base.button, 30),
          ),
        );
      }
    }
    for (final d in defaultCards) {
      if (!seen.contains(d.id)) cards.add(d);
    }
    final secs = raw['autoAdvanceSeconds'];
    return SearchingSheetSettings(
      autoAdvanceSeconds:
          secs is int && (secs == 0 || (secs >= 3 && secs <= 60)) ? secs : 10,
      gameOn: raw['gameOn'] is bool ? raw['gameOn'] as bool : true,
      popupImage: validImage(raw['popupImage'])
          ? raw['popupImage'] as String
          : null,
      cards: cards,
    );
  }
}
