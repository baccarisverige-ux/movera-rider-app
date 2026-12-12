part of 'finding_drivers.dart';

/// MOCKUP ONLY (owner 2026-12-12, build 116: "too much text" on Finding
/// your driver): two shorter tops for the searching sheet, drawn only when
/// [FindingDrivers.debugSheetLook] is set (screenshots). Same functions
/// reachable: add money, add a stop, the trip menu. The app draws the sheet
/// as it was. Texts not in the app yet ("Faster pickup", "Add money") are
/// English mockup text.
enum SearchingSheetLook {
  a,
  b,

  /// Owner 2026-12-12: "same design, only less text". Today's rows, cards
  /// and sizes, with shorter words.
  shortText,
}

const Color _cInk = Color(0xFF111111);
const Color _cGrey = Color(0xFF6E6E73);
const Color _cLine = Color(0xFFECECEE);
const Color _cWash = Color(0xFFF5F5F7);
const Color _cAccent = Color(0xFF1A4FD6);

extension _FindingDriversCompactSheet on _FindingDriversState {
  bool get _shortText =>
      FindingDrivers.debugSheetLook == SearchingSheetLook.shortText;

  String get _languageCode => L10n.code;

  /// The steady title. en and sv use the app's own text; fr gets a shorter
  /// one than "Nous recherchons un chauffeur pour vous…" (mockup text).
  String get _shortTitle => switch (_languageCode) {
    'fr' => 'Recherche de votre chauffeur',
    _ => L10n.current.findingDriver,
  };

  /// The raise row's label without the price (owner 2026-12-12:
  /// "Need faster pickup" with the down chevron; mockup text).
  String get _fasterPickup => switch (_languageCode) {
    'sv' => 'Behöver du snabbare upphämtning',
    'fr' => 'Besoin d\'une prise en charge plus rapide',
    _ => 'Need faster pickup',
  };

  /// Owner 2026-12-12: the picture cards BIG, one under the other: full
  /// card width, a tall picture (300), a bold short title and one line, a
  /// light card background, rounded corners. Mockup: replaces the stack.
  List<Widget> _bigCards(List<SearchingCardSettings> cards, String lang) => [
    for (final card in cards) ...[
      const SizedBox(height: 14),
      Container(
        key: ValueKey('finding-big-card-${card.id}'),
        decoration: BoxDecoration(
          color: _cWash,
          borderRadius: BorderRadius.circular(22),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 300,
              child: searchingImage(
                card.image,
                Image.asset(
                  SearchingCardStack.builtInImages[card.id] ??
                      SearchingCardStack.builtInImages['safety']!,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.titleIn(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: _cInk,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    card.textIn(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _c(14, color: _cGrey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  ];

  TextStyle _c(double size, {bool strong = false, Color color = _cInk}) =>
      GoogleFonts.roboto(
        fontSize: size,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
        color: color,
        height: 1.25,
      );

  /// The short pickup: the street only ("Klockarvägen 37").
  String get _shortPickup {
    final place = _shortPlace(_pickupAddress);
    final comma = place.indexOf(',');
    return comma < 0 ? place : place.substring(0, comma).trim();
  }

  Widget _compactCar() => SizedBox(
    width: 52,
    height: 36,
    child: FittedBox(
      child: RidePicture(
        rideId: widget.rideType.trim().toLowerCase(),
        imageKey: widget.rideType,
      ),
    ),
  );

  Widget _iconButton(IconData icon, VoidCallback? onTap, String label) =>
      Semantics(
        button: true,
        label: label,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: _cWash,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: _cInk),
          ),
        ),
      );

  Widget _moneyChip(String label) => Material(
    color: _cWash,
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.bolt_rounded, size: 16, color: _cAccent),
            const SizedBox(width: 4),
            Text(label, style: _c(13, color: _cInk)),
          ],
        ),
      ),
    ),
  );

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: _cLine),
  );

  /// The sheet's top (title down to the trip card) in [look].
  List<Widget> _compactSheetTop(
    SearchingSheetLook look, {
    required String headline,
    required String subtitle,
    required String price,
  }) {
    final raise = _match.showPriceBump || _match.showRaiseEntry;
    // One steady title: the rotating headlines are part of the "too much
    // text" (build 116 showed "Hang tight — we're working on your ride").
    final title = Text(
      L10n.current.findingDriver,
      style: GoogleFonts.poppins(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: _cInk,
      ),
    );
    final progress = ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (context, _, _) => SearchProgressLine(
        value: (_match.elapsedSeconds / 90).clamp(0.08, 0.86),
      ),
    );
    final stop = _iconButton(
      Icons.add_location_alt_outlined,
      () => unawaited(_changeRoute(null, RouteChangeEntry.newStop)),
      'Add stop',
    );
    final menu = _iconButton(Icons.more_horiz_rounded, _openDetails, 'More');
    switch (look) {
      case SearchingSheetLook.a:
        return [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: title,
          ),
          const SizedBox(height: 12),
          progress,
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: _cardDecoration,
            child: Row(
              children: [
                _compactCar(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              rideNameFor(widget.rideType),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _c(15, strong: true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(price, style: _c(15, strong: true)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _shortPickup,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _c(13, color: _cGrey),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                stop,
                const SizedBox(width: 6),
                menu,
              ],
            ),
          ),
          if (raise) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: _moneyChip('Faster pickup'),
            ),
          ],
        ];
      case SearchingSheetLook.shortText:
        // Drawn by the map panel itself (today's rows, shorter words).
        return const [];
      case SearchingSheetLook.b:
        return [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(child: title),
                if (raise) _moneyChip('Add money'),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(subtitle, style: _c(13.5, color: _cGrey)),
          ),
          const SizedBox(height: 12),
          progress,
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
            decoration: _cardDecoration,
            child: Column(
              children: [
                Row(
                  children: [
                    _compactCar(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${rideNameFor(widget.rideType)} · $price',
                        style: _c(15, strong: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(height: 1, color: _cLine),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.radio_button_checked_rounded,
                      size: 16,
                      color: Color(0xFF079A60),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _shortPickup,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _c(14),
                      ),
                    ),
                    stop,
                    const SizedBox(width: 6),
                    menu,
                  ],
                ),
              ],
            ),
          ),
        ];
    }
  }
}
