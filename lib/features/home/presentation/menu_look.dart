import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/home/presentation/menu_fixed_search.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';

/// The room between the menu's cards.
const double menuGap = 28 / 3;

/// From this text size the cards stand under each other.
bool menuLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.35;

/// The menu: [head] on the blue, the city with the car, Where to ([field])
/// half over the road and [children] on white. [field] and [back] stay at the
/// top while the page scrolls ([MenuFixedSearch]).
class MenuCityBody extends StatelessWidget {
  const MenuCityBody({
    super.key,
    required this.head,
    required this.back,
    required this.field,
    required this.rows,
    required this.children,
  });

  final Widget head;
  final Widget back;
  final Widget field;
  final List<Widget> children;

  /// Under [children], over the whole width.
  final List<Widget> rows;

  /// How far Where to reaches up over the road.
  static const _over = 52 / 3;

  static double _share(double wide) => math.min(wide / 402, 1.6);
  static double _city(double wide) => 400 / 3 * _share(wide);
  static double _fieldTop(double wide) => _city(wide) - _over;

  @override
  Widget build(BuildContext context) => MenuFixedSearch(
    inset: MediaQuery.paddingOf(context).top,
    restInBody: _fieldTop,
    head: head,
    back: back,
    field: field,
    body: _body(),
  );

  Widget _body() => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth;
      final share = _share(wide);
      final city = _city(wide);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: city - 1,
                bottom: 0,
                child: const ColoredBox(color: Colors.white),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: city,
                child: SvgPicture.asset(
                  RiderPicture.city.asset,
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomCenter,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: city - (22 + 190 / 3) * share,
                child: Center(
                  child: SvgPicture.asset(
                    RiderSticker.car.asset,
                    width: 250 / 3 * share,
                    height: 190 / 3 * share,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: _fieldTop(wide) + MenuFixedSearch.restHeight,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: RiderLook.side,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                    ...rows,
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

/// The white Where to pill with the grey Later chip.
class MenuWhereTo extends StatelessWidget {
  const MenuWhereTo({
    super.key,
    required this.onWhereTo,
    required this.onLater,
  });

  final VoidCallback onWhereTo;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n.whereTo,
    child: DecoratedBox(
      decoration: const ShapeDecoration(
        color: Colors.white,
        shape: StadiumBorder(),
        shadows: [
          BoxShadow(
            color: Color(0x24141E32),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: Color(0xFFE3E7EE))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onWhereTo,
          child: SizedBox(
            height: MenuFixedSearch.restHeight,
            // UI-10: the Later chip may take what the label leaves free, so
            // large text shrinks it instead of overflowing.
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  const SizedBox(width: 18),
                  const RiderSearchMark(),
                  const SizedBox(width: 12),
                  // The whole question fits: it shrinks a little on narrow
                  // phones instead of being cut.
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        context.l10n.whereTo,
                        maxLines: 1,
                        style: moveraFont(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.4,
                          color: RiderLook.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.max(48, box.maxWidth - 150),
                    ),
                    child: MoveraHitArea(
                      // LOW 16: its own label, not just "Later".
                      label: context.l10n.scheduleForLaterChip,
                      onTap: onLater,
                      minWidth: 0,
                      child: _laterChip(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _laterChip(BuildContext context) => Material(
    color: RiderLook.card,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onLater,
      excludeFromSemantics: true,
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        // LOW 16: the chip is read by its own label only, not "… Later".
        child: ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LaterCalendarIcon(size: 17),
                const SizedBox(width: 7),
                Text(
                  context.l10n.later,
                  maxLines: 1,
                  style: moveraFont(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.2,
                    color: RiderLook.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A tappable grey card heard as [label] (and [hint], words the picture
/// leaves out or shows small).
class MenuTap extends StatelessWidget {
  const MenuTap({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.hint,
  });

  final String label;
  final String? hint;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    hint: hint,
    onTap: onTap,
    child: ExcludeSemantics(
      child: RiderGreyCard(margin: EdgeInsets.zero, onTap: onTap, child: child),
    ),
  );
}

/// Wallet and Support: words at the left, a big sticker at the right.
class MenuWideCard extends StatelessWidget {
  const MenuWideCard({
    super.key,
    required this.title,
    required this.sticker,
    this.below,
    this.blue = false,
  });

  final String title;

  /// Null keeps its line empty (the balance is on its way).
  final String? below;
  final bool blue;
  final RiderSticker sticker;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 236 / 3),
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 15, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: moveraFont(
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.3,
                    color: RiderLook.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  below ?? '',
                  style: moveraFont(
                    fontSize: 43 / 3,
                    letterSpacing: 0,
                    color: blue ? const Color(0xFF1B65C5) : RiderLook.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox.square(
            dimension: 56,
            child: FittedBox(child: RiderStickerIcon(sticker, size: 56)),
          ),
        ],
      ),
    ),
  );
}

/// Ride History, Notifications, Saved Places: three in a row, under each
/// other with large text.
class MenuTiles extends StatelessWidget {
  const MenuTiles({super.key, required this.tiles});

  final List<(Key?, String icon, String label, VoidCallback onTap)> tiles;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth));

  Widget _build(BuildContext context, double width) {
    final large = menuLargeText(context);
    // What a tile's words may use: a third of the row less its own room.
    final words = large
        ? width - 63
        : (width - menuGap * (tiles.length - 1)) / tiles.length - 18;
    Widget tile((Key?, String, String, VoidCallback) t) {
      final icon = AppIconAsset(t.$2, size: 25, color: const Color(0xFF35383F));
      final label = Text(
        t.$3,
        style: RiderWholeWords.fitting(
          context,
          t.$3,
          moveraFont(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: -.2,
            color: RiderLook.ink,
          ),
          words,
        ),
      );
      return KeyedSubtree(
        key: t.$1,
        child: MenuTap(
          label: t.$3,
          onTap: t.$4,
          child: large
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      icon,
                      const SizedBox(width: 14),
                      Expanded(child: label),
                    ],
                  ),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 226 / 3),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 6, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [icon, const SizedBox(height: 8), label],
                    ),
                  ),
                ),
        ),
      );
    }

    final gap = large
        ? const SizedBox(height: menuGap)
        : const SizedBox(width: menuGap);
    final all = [
      for (final (i, t) in tiles.indexed) ...[
        if (i > 0) gap,
        large ? tile(t) : Expanded(child: tile(t)),
      ],
    ];
    return large
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: all)
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: all,
            ),
          );
  }
}

/// One of the cards two in a row (Safety checkup, Greener rides).
class MenuHalf {
  const MenuHalf({
    required this.title,
    required this.body,
    required this.sticker,
    required this.onTap,
    this.isNew = false,
  });

  final String title;
  final String body;
  final RiderSticker sticker;
  final VoidCallback onTap;
  final bool isNew;
}

class MenuHalves extends StatelessWidget {
  const MenuHalves({super.key, required this.cards});

  final List<MenuHalf> cards;

  @override
  Widget build(BuildContext context) {
    final each = menuLargeText(context) ? 1 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i += each) ...[
          if (i > 0) const SizedBox(height: menuGap),
          if (each == 1)
            _card(context, cards[i])
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _card(context, cards[i])),
                  const SizedBox(width: menuGap),
                  Expanded(
                    child: i + 1 < cards.length
                        ? _card(context, cards[i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _card(BuildContext context, MenuHalf card) => MenuTap(
    label: card.title,
    hint: card.body,
    onTap: card.onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 392 / 3),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(13, 13, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      card.title,
                      style: moveraFont(
                        fontSize: 47 / 3,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -.25,
                        color: RiderLook.ink,
                      ),
                    ),
                    if (card.isNew) RiderBluePill(context.l10n.newBadge),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  card.body,
                  style: moveraFont(
                    fontSize: 38 / 3,
                    height: 49 / 38,
                    letterSpacing: 0,
                    color: RiderLook.muted,
                  ),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: RiderStickerIcon(card.sticker, size: 40),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The back arrow, in its 44 pt round; it takes a touch on 48.
class MenuBack extends StatelessWidget {
  const MenuBack({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MoveraHitArea(
    label: context.l10n.back,
    onTap: onTap,
    minWidth: 48,
    minHeight: 48,
    child: Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        child: const SizedBox(
          key: ValueKey('menu-back'),
          width: 44,
          height: 44,
          child: Center(child: RiderBackMark()),
        ),
      ),
    ),
  );
}

/// The plain row at the end of the menu; [heard] is not drawn any more
/// (approved 2026-12-24) but still said by a screen reader.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.heard,
    required this.onTap,
    this.value,
    this.last = false,
  });

  final String icon;
  final String title;
  final String heard;
  final String? value;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: title,
    hint: heard,
    onTap: onTap,
    child: ExcludeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: RiderThinRow(
          icon: AppIconAsset(icon, size: 25, color: const Color(0xFF35383F)),
          title: title,
          value: value,
          onTap: onTap,
          last: last,
        ),
      ),
    ),
  );
}

/// The three tiles' icons.
abstract final class MenuIcons {
  static const history = AppAssets.solarHistory;
  static const bell = AppAssets.solarBell;
  static const pin = AppAssets.solarMapPoint;
}
