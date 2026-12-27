import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/menu_look.dart';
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

  /// The bottom edge of the panel: straight (owner 2026-12-24,
  /// rpp4-pin.png; it was 28 round).
  static const double bottomRadius = 0;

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
        child: Material(
          key: const ValueKey('places-popup'),
          color: Colors.white,
          elevation: 12,
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(bottomRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // T15 (APPROVED-saved-places): a very light top, no blue.
              gradient: RiderSky.lightTop(media.padding.top),
            ),
            child: Material(
              type: MaterialType.transparency,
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
                        padding: const EdgeInsets.fromLTRB(20, 14, 14, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.menuSavedPlaces,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            _TopPill(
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
                                  14,
                                  20,
                                  4,
                                ),
                                child: Text(
                                  l10n.recentAddresses,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    letterSpacing: 0,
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
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                        // T15: the Where to of the approved Home (grey box,
                        // white Later square).
                        child: KeyedSubtree(
                          key: const ValueKey('places-popup-where-to'),
                          child: MenuWhereTo(
                            onWhereTo: () => pick(const PickWhereTo()),
                            onLater: () => pick(const PickLater()),
                            laterKey: const ValueKey('places-popup-later'),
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
                              color: const Color(0xFFC9D3E0),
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
    return InkWell(
      key: key,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(sticker == null ? 16 : 20, 9, 16, 9),
            child: Row(
              children: [
                if (sticker != null) ...[
                  RiderStickerInRoom(sticker, room: 24, size: 34),
                  const SizedBox(width: 14),
                ] else ...[
                  // T15: the thin clock of Home's recent places; the words
                  // start where they did.
                  SvgPicture.asset(
                    AppAssets.clockLine,
                    width: 32,
                    height: 32,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 20),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          letterSpacing: 0,
                          fontWeight: FontWeight.w500,
                          color: _ink,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            letterSpacing: 0,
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
          const Divider(
            height: 1,
            thickness: 1,
            indent: 20,
            endIndent: 20,
            color: Color(0xFFE6E8EC),
          ),
        ],
      ),
    );
  }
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

/// T15 (owner, APPROVED-saved-places.png): the menu lines and the pin with
/// its small arrow up in ONE grey pill (#EAEBEE), no white around it and no
/// shadow. 90.5 x 35.3 in the picture; each half answers its own tap in the
/// header's full height.
class _TopPill extends StatelessWidget {
  const _TopPill({required this.onMenuTap, required this.onPlacesTap});

  final VoidCallback onMenuTap;
  final VoidCallback onPlacesTap;

  static const Color fill = Color(0xFFEAEBEE);
  static const double width = 272 / 3;
  static const double height = 106 / 3;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SizedBox(
      width: width,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: Container(
              key: const ValueKey('home-top-capsule'),
              width: width,
              height: height,
              decoration: const ShapeDecoration(
                color: fill,
                shape: StadiumBorder(),
              ),
              child: const Stack(
                children: [
                  // Measured on the picture: the lines' middle 23 pt from
                  // the pill's left, the pin's 59.5, the arrow's 77.5.
                  Positioned(
                    left: 23 - 19 / 2,
                    top: (height - 19) / 2,
                    child: Icon(
                      Icons.menu_rounded,
                      size: 19,
                      color: RiderLook.ink,
                    ),
                  ),
                  Positioned(
                    left: 59.5 - 12,
                    top: (height - 24) / 2,
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: RiderStickerInRoom(
                        RiderSticker.pin,
                        room: 24,
                        size: 25,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 77.5 - 6,
                    top: (height - 12) / 2,
                    child: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      key: ValueKey('home-places-up'),
                      size: 12,
                      color: RiderLook.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: MoveraHitArea(
                  key: const ValueKey('home-menu'),
                  label: l10n.menu,
                  onTap: onMenuTap,
                  minWidth: 0,
                  minHeight: 46,
                  child: const SizedBox.expand(),
                ),
              ),
              Expanded(
                child: MoveraHitArea(
                  key: const ValueKey('home-places'),
                  label: l10n.menuSavedPlaces,
                  onTap: onPlacesTap,
                  minWidth: 0,
                  minHeight: 46,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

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
            height: 28,
            // 153 wide in English, as in the picture.
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 22.5, 0),
            decoration: const ShapeDecoration(
              color: Colors.white,
              shape: StadiumBorder(side: BorderSide(color: RiderLook.ink)),
              shadows: [
                BoxShadow(
                  color: Color(0x24000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: 14, color: RiderLook.ink),
                const SizedBox(width: 8.5),
                ExcludeSemantics(
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: RiderLook.ink,
                      fontSize: 15.5,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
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
