import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/home/presentation/widgets/short_address.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Owner 2026-11-02: every card in the row is the Home card's size.
const double _cardIconSize = 12.3;
const double _cardIconGap = 8;

/// The card's drawing. It is bigger than the room the old small icon had and
/// is painted over the free space around it, so the words stay in place.
class _PlaceSticker extends StatelessWidget {
  const _PlaceSticker(this.sticker);

  /// null: Home, the thin black house of the tab bar. Business: Work, a thin
  /// black bag beside it (owner 2026-12-27).
  final RiderSticker? sticker;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: ResSize.w * _cardIconSize,
    child: OverflowBox(
      maxWidth: 24,
      maxHeight: 24,
      child: switch (sticker) {
        RiderSticker.business => SvgPicture.asset(
          AppAssets.workLine,
          width: 18.4,
          height: 18.4,
          excludeFromSemantics: true,
        ),
        final sticker? => RiderStickerIcon(sticker, size: 24),
        null => SvgPicture.asset(
          AppAssets.tabHomeOutline,
          width: 19.2,
          height: 19.2,
          colorFilter: const ColorFilter.mode(
            Color(0xFF15161A),
            BlendMode.srcIn,
          ),
          excludeFromSemantics: true,
        ),
      },
    ),
  );
}

/// The horizontally-scrolling Home / Work / Add / custom-place row.
class SavedPlacesRow extends StatelessWidget {
  const SavedPlacesRow({
    super.key,
    required this.homeAddress,
    required this.workAddress,
    required this.savedPlaces,
    required this.onUseSavedPlace,
    required this.onAddPlace,
    this.onEditSavedPlace,
    this.onEditCustomPlace,
    this.reveal = 1,
  });

  final String? homeAddress;
  final String? workAddress;
  final List<SavedPlaceData> savedPlaces;
  final void Function(
    String? address, {
    required String target,
    String? customType,
  })
  onUseSavedPlace;
  final VoidCallback onAddPlace;

  /// Long-press on a place to change its address.
  final void Function(String target, {String? customType})? onEditSavedPlace;

  /// Long-press on a custom place: change that place's address. Several
  /// places can share a kind, so it is named by the place itself
  /// (rider-41). Without it the long-press falls back to [onEditSavedPlace].
  final void Function(SavedPlaceData place)? onEditCustomPlace;

  /// 0 → hidden, 1 → shown. The cards come in one after the other.
  final double reveal;

  Widget _staggered(int index, Widget child) {
    final start = (index * 0.12).clamp(0.0, 0.5);
    final t = ((reveal - start) / (1 - start)).clamp(0.0, 1.0);
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      SizedBox(
        width: ResSize.w * 108,
        child: _QuickPlaceCard(
          sticker: null,
          title: context.l10n.placeHome,
          subtitle: homeAddress == null
              ? context.l10n.placeSetHome
              : shortAddress(homeAddress, maxLength: 15),
          onTap: () => onUseSavedPlace(homeAddress, target: 'home'),
          onLongPress: onEditSavedPlace == null
              ? null
              : () => onEditSavedPlace!('home'),
        ),
      ),
      8.width,
      SizedBox(
        width: ResSize.w * 108,
        child: _QuickPlaceCard(
          sticker: RiderSticker.business,
          title: context.l10n.placeWork,
          subtitle: workAddress == null
              ? context.l10n.placeSetWork
              : shortAddress(workAddress, maxLength: 15),
          onTap: () => onUseSavedPlace(workAddress, target: 'work'),
          onLongPress: onEditSavedPlace == null
              ? null
              : () => onEditSavedPlace!('work'),
        ),
      ),
      8.width,
      SizedBox(
        width: ResSize.w * 108,
        child: _QuickPlaceCard(
          sticker: RiderSticker.plusWhite,
          title: context.l10n.placeAdd,
          subtitle: context.l10n.placeNew,
          onTap: onAddPlace,
        ),
      ),
    ];
    for (final place in savedPlaces) {
      cards
        ..add(8.width)
        ..add(
          SizedBox(
            width: ResSize.w * 108,
            child: _CustomPlaceCard(
              place: place,
              onTap: () => onUseSavedPlace(
                place.address,
                target: 'custom',
                customType: place.type,
              ),
              onLongPress: onEditCustomPlace != null
                  ? () => onEditCustomPlace!(place)
                  : onEditSavedPlace == null
                  ? null
                  : () => onEditSavedPlace!('custom', customType: place.type),
            ),
          ),
        );
    }
    // UI-2: a minimum, not a fixed height, so large text grows the row.
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: ResSize.h * 46),
      // One box for all of them, no gaps (owner 2026-12-27); more places
      // scroll inside it. It comes in with the first card.
      child: Center(
        heightFactor: 1,
        child: Container(
          key: const ValueKey('home-places-box'),
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: RiderLook.homeBox.withValues(alpha: reveal.clamp(0, 1)),
            borderRadius: BorderRadius.circular(RiderLook.cardRadius),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(RiderLook.cardRadius),
            border: reveal <= 0
                ? null
                : Border.lerp(null, RiderLook.homeBoxLine, reveal.clamp(0, 1)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: Row(
              children: [
                for (var i = 0; i < cards.length; i++)
                  _staggered((i + 1) ~/ 2, cards[i]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Solar linear icon for a saved-place type, matching the Home chips.
String placeIconAssetFor(String type) {
  switch (type) {
    case 'gym':
      return AppAssets.solarGym;
    case 'mall':
      return AppAssets.solarMall;
    case 'school':
      return AppAssets.solarSchool;
    case 'airport':
      return AppAssets.solarPlane;
    case 'family':
      return AppAssets.solarFamily;
    case 'restaurant':
      return AppAssets.solarRestaurant;
    default:
      return AppAssets.solarMapPoint;
  }
}

/// rider-42: what a custom place is called on screen. A place saved from
/// Home without a name stores its type key as the title ("gym"); that is
/// shown as the type's label in the app language.
String savedPlaceTitle(String title, String type) {
  final clean = title.trim();
  return clean.isEmpty || clean == type ? placeLabelFor(type) : clean;
}

/// Label for a custom saved place type ("gym" → "Gym").
String placeLabelFor(String type) {
  switch (type) {
    case 'gym':
      return L10n.current.placeGym;
    case 'mall':
      return L10n.current.placeMall;
    case 'school':
      return L10n.current.placeSchool;
    case 'airport':
      return L10n.current.placeAirport;
    case 'family':
      return L10n.current.placeFamily;
    case 'restaurant':
      return L10n.current.placeRestaurant;
    default:
      return L10n.current.placeOther;
  }
}

class _CustomPlaceCard extends StatelessWidget {
  const _CustomPlaceCard({
    required this.place,
    required this.onTap,
    this.onLongPress,
  });

  static const Color _premiumInk = RiderLook.ink;
  static const Color _premiumMuted = RiderLook.muted;

  final SavedPlaceData place;
  final VoidCallback? onLongPress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(RiderLook.cardRadius),
        child: Container(
          constraints: BoxConstraints(minHeight: ResSize.h * 44),
          padding: EdgeInsets.symmetric(horizontal: ResSize.w * 9),
          decoration: BoxDecoration(
            // Layout only (transparent): the card has no line.
            border: Border.all(color: Colors.transparent, width: 0.8),
          ),
          child: Row(
            children: [
              const _PlaceSticker(RiderSticker.pin),
              _cardIconGap.width,
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextWidget(
                      text: savedPlaceTitle(place.title, place.type),
                      color: _premiumInk,
                      fontSize: 10.5,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      fontWeight: fwSemiBold,
                    ),
                    2.height,
                    TextWidget(
                      text: shortAddress(place.address, maxLength: 15),
                      // UI-6: full strength (the 0.82 alpha gave 3.96:1).
                      color: _premiumMuted,
                      fontSize: 7.8,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      fontWeight: fwNormal,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPlaceCard extends StatelessWidget {
  const _QuickPlaceCard({
    required this.sticker,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onLongPress,
  });

  static const Color _premiumInk = RiderLook.ink;
  static const Color _premiumMuted = RiderLook.muted;

  final RiderSticker? sticker;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(RiderLook.cardRadius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: BoxConstraints(minHeight: ResSize.h * 44),
          padding: EdgeInsets.symmetric(horizontal: ResSize.w * 9),
          decoration: BoxDecoration(
            // Layout only (transparent): the card has no line.
            border: Border.all(color: Colors.transparent, width: 0.8),
          ),
          child: Row(
            children: [
              _PlaceSticker(sticker),
              _cardIconGap.width,
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextWidget(
                      text: title,
                      color: _premiumInk,
                      fontSize: 11.5,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      fontWeight: fwSemiBold,
                    ),
                    2.height,
                    TextWidget(
                      text: subtitle,
                      // UI-6: full strength (the 0.82 alpha gave 3.96:1).
                      color: _premiumMuted,
                      fontSize: 8.25,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      fontWeight: fwNormal,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
