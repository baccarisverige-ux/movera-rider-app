import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/features/saved_places/application/quick_save.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// One saved place as the pop-up lists it.
class PopupPlace {
  const PopupPlace({
    required this.kind,
    required this.title,
    required this.address,
    this.type,
  });

  /// home | work | custom.
  final String kind;
  final String title;
  final String address;

  /// A custom place's type (gym, school, ...).
  final String? type;

  String get iconType => kind == 'custom' ? (type ?? 'other') : kind;
}

/// What the rider chose in the pop-up.
sealed class PlacesPopupChoice {
  const PlacesPopupChoice();
}

class PickSavedPlace extends PlacesPopupChoice {
  const PickSavedPlace(this.place);
  final PopupPlace place;
}

class PickRecent extends PlacesPopupChoice {
  const PickRecent(this.address);
  final String address;
}

class PickAddPlace extends PlacesPopupChoice {
  const PickAddPlace();
}

class PickWhereTo extends PlacesPopupChoice {
  const PickWhereTo();
}

class PickLater extends PlacesPopupChoice {
  const PickLater();
}

/// Saved-places design step 2 (owner 2026-11-18, P2-3 in
/// mock/step2-popup.png): a full-width solid white sheet slides down from
/// under the status bar, with a big title, the capsule (pin chip open,
/// arrow up), "Sparade platser" (Hem, Jobb, the other places), "Lägg till
/// plats", "Senaste adresser" and the "Vart vill du åka?" bar with
/// "Senare" at the bottom. The list scrolls; the map behind is dimmed. A
/// tap on the dim, the capsule, the grab handle or a swipe up closes it.
/// The look: owner 2027-01-02, "New rider design", 15-sparade-platser.png.
class PlacesPopup extends StatelessWidget {
  const PlacesPopup({
    super.key,
    required this.places,
    required this.recent,
    this.onMenuTap,
  });

  final List<PopupPlace> places;
  final List<String> recent;
  final VoidCallback? onMenuTap;

  static const _ink = RiderLook.ink;
  static const _muted = RiderLook.muted;

  /// Opens the pop-up over [context]; answers the rider's choice or null.
  static Future<PlacesPopupChoice?> open(
    BuildContext context, {
    required List<PopupPlace> places,
    required List<String> recent,
    VoidCallback? onMenuTap,
  }) {
    return showGeneralDialog<PlacesPopupChoice>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l10n.close,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, _, __) =>
          PlacesPopup(places: places, recent: recent, onMenuTap: onMenuTap),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween(
            begin: const Offset(0, -1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final l10n = context.l10n;
    void pick(PlacesPopupChoice c) => Navigator.of(context).pop(c);
    return Align(
      alignment: Alignment.topCenter,
      child: GestureDetector(
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -100) Navigator.of(context).pop();
        },
        child: DecoratedBox(
          decoration: const BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipRect(
            child: Material(
              key: const ValueKey('places-popup'),
              color: Colors.white,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: media.size.height * 0.72,
                ),
                child: Padding(
                  padding: EdgeInsets.only(top: media.padding.top),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 15.7, 16.3, 5.3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.menuSavedPlaces,
                                // The longest word keeps to one line at large text.
                                textScaler: MediaQuery.textScalerOf(
                                  context,
                                ).clamp(maxScaleFactor: 1.6),
                                style: _display(
                                  fontSize: 26,
                                  line: 34,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.6,
                                  color: _ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Home's own button, its arrow up.
                            PremiumTopActions(
                              placesOpen: true,
                              onMenuTap: () {
                                Navigator.of(context).pop();
                                onMenuTap?.call();
                              },
                              onPlacesTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [
                            for (final p in places)
                              _row(
                                key: ValueKey(
                                  'places-popup-place-${p.kind}-${p.title}',
                                ),
                                sticker: RiderSticker.forPlace(p.iconType),
                                title: p.title,
                                subtitle: p.address,
                                chevron: true,
                                onTap: () => pick(PickSavedPlace(p)),
                              ),
                            _AddLocation(
                              label: l10n.spAddLocation,
                              onTap: () => pick(const PickAddPlace()),
                            ),
                            if (recent.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  14.8,
                                  20,
                                  4.2,
                                ),
                                child: Text(
                                  l10n.recentAddresses,
                                  style: _display(
                                    fontSize: 13.5,
                                    line: 17,
                                    fontWeight: FontWeight.w600,
                                    color: _muted,
                                  ),
                                ),
                              ),
                              for (final (i, a) in recent.indexed)
                                _row(
                                  key: ValueKey('places-popup-recent-$i'),
                                  sticker: null,
                                  title: _head(a),
                                  subtitle: _tail(a),
                                  chevron: false,
                                  onTap: () => pick(PickRecent(a)),
                                ),
                            ],
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4.3, 20, 7.1),
                        child: KeyedSubtree(
                          key: const ValueKey('places-popup-where-to'),
                          child: WhereToCard(
                            whereToKey: const ValueKey('places-popup-search'),
                            laterKey: const ValueKey('places-popup-later'),
                            laterLabel: l10n.scheduleForLaterChip,
                            destinationAddress: null,
                            onDestinationTap: () => pick(const PickWhereTo()),
                            onOpenSchedule: () => pick(const PickLater()),
                          ),
                        ),
                      ),
                      Center(
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD9DDE2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _head(String a) {
    final i = a.indexOf(',');
    return i < 0 ? a : a.substring(0, i).trim();
  }

  static String _tail(String a) {
    final i = a.indexOf(',');
    return i < 0 ? '' : a.substring(i + 1).trim();
  }

  Widget _row({
    required Key key,
    required RiderSticker? sticker,
    required String title,
    required String subtitle,
    required bool chevron,
    required VoidCallback onTap,
  }) {
    // The words' start; the soft line starts there too.
    final words = sticker == null ? 68.0 : 58.0;
    return InkWell(
      key: key,
      onTap: onTap,
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 11, 16, 11),
              child: Row(
                children: [
                  SizedBox(
                    width: words - 20,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: sticker != null
                          ? RiderStickerInRoom(sticker, room: 24, size: 34)
                          : const CustomPaint(
                              key: ValueKey('places-popup-clock'),
                              size: Size.square(19),
                              painter: _ThinClock(),
                            ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _display(
                            fontSize: 16,
                            line: 20,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -.3,
                            color: _ink,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _display(
                              fontSize: 13.5,
                              line: 17,
                              letterSpacing: -.1,
                              color: _muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (chevron)
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: _ink,
                      size: 20,
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            left: words,
            right: 20,
            bottom: 0,
            child: const ColoredBox(
              color: Color(0xFFF1F2F4),
              child: SizedBox(height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

/// The small thin clock of a recent address (a drawing of 24 units).
class _ThinClock extends CustomPainter {
  const _ThinClock();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF3D4046);
    canvas
      ..drawCircle(const Offset(12, 12), 10, line)
      ..drawPath(
        Path()
          ..moveTo(12, 7)
          ..lineTo(12, 12)
          ..lineTo(15, 14),
        line,
      );
  }

  @override
  bool shouldRepaint(_ThinClock old) => false;
}

/// The pop-up's list from Home's places: Hem, Jobb, then the others.
List<PopupPlace> popupPlaces({
  String? home,
  String? work,
  required List<({String title, String type, String address})> others,
}) => [
  if ((home ?? '').trim().isNotEmpty)
    PopupPlace(
      kind: 'home',
      title: PlaceQuickSave.label('home'),
      address: home!,
    ),
  if ((work ?? '').trim().isNotEmpty)
    PopupPlace(
      kind: 'work',
      title: PlaceQuickSave.label('work'),
      address: work!,
    ),
  for (final o in others)
    if (o.address.trim().isNotEmpty)
      PopupPlace(
        kind: 'custom',
        title: o.title,
        address: o.address,
        type: o.type,
      ),
];

/// T15 (owner, APPROVED-saved-places.png): "Add location" is a white pill
/// with a thin black line, a black plus and black words and a soft shadow;
/// no blue. 28 pt high to look at, 44 or more to tap.
class _AddLocation extends StatelessWidget {
  const _AddLocation({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: MoveraHitArea(
          label: label,
          onTap: onTap,
          minWidth: 44,
          minHeight: 44,
          child: Container(
            key: const ValueKey('places-popup-add'),
            // Grows with large text.
            constraints: const BoxConstraints(minHeight: 28),
            padding: const EdgeInsetsDirectional.fromSTEB(13, 0, 23.5, 0),
            decoration: const ShapeDecoration(
              color: Colors.white,
              shape: StadiumBorder(side: BorderSide(color: RiderLook.ink)),
              shadows: [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CustomPaint(
                  key: ValueKey('places-popup-plus'),
                  size: Size.square(14),
                  painter: _PlainPlus(),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: ExcludeSemantics(
                    child: Padding(
                      // The words one point above the middle, as the picture.
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _display(
                          fontSize: 15.5,
                          line: 20,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.2,
                          color: RiderLook.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A plain black plus, 12 points from end to end.
class _PlainPlus extends CustomPainter {
  const _PlainPlus();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = RiderLook.ink;
    canvas
      ..drawLine(const Offset(7, 1), const Offset(7, 13), line)
      ..drawLine(const Offset(1, 7), const Offset(13, 7), line);
  }

  @override
  bool shouldRepaint(_PlainPlus old) => false;
}

/// Inter's display cut, narrower for larger words (owner 2027-01-02, "New
/// rider design", Saved Places). A letter it does not
/// have comes from Inter.
TextStyle _display({
  required double fontSize,
  required double line,
  required Color color,
  FontWeight fontWeight = FontWeight.w400,
  double letterSpacing = 0,
}) => TextStyle(
  fontFamily: 'Inter Display',
  fontFamilyFallback: const [moveraFontFamily],
  fontSize: fontSize,
  height: line / fontSize,
  leadingDistribution: TextLeadingDistribution.even,
  fontWeight: fontWeight,
  letterSpacing: letterSpacing,
  color: color,
);
