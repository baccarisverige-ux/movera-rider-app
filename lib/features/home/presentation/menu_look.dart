import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/home/presentation/menu_fixed_search.dart';
import 'package:movera_rider/features/home/presentation/widgets/menu_robot.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';

/// The menu's cards (owner, "New rider design"): white, with the silver edge
/// and a light shadow.
const Color menuCard = Colors.white;

/// Their corners.
const double menuRadius = 19;

/// The room between the menu's cards.
const double menuGap = 28 / 3;

/// From this text size the cards stand under each other.
bool menuLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.35;

/// The menu page (owner, "New rider design", 04-menu and the film
/// menu-scroll): the owner's road with the back arrow, over its white end
/// Where to ([field]), then [children] at the sides and [rows] over the
/// whole width. Its own scroll view, so a pull down at the top can stretch
/// the road ([MenuFixedSearch]).
class MenuSheetBody extends StatefulWidget {
  const MenuSheetBody({
    super.key,
    required this.back,
    required this.field,
    required this.rows,
    required this.children,
  });

  final Widget back;
  final Widget field;
  final List<Widget> children;

  /// Under [children], over the whole width.
  final List<Widget> rows;

  @override
  State<MenuSheetBody> createState() => _MenuSheetBodyState();
}

class _MenuSheetBodyState extends State<MenuSheetBody>
    with SingleTickerProviderStateMixin {
  final _stretch = ValueNotifier<double>(0);

  /// The finger's way down past the top.
  double _finger = 0;
  late final AnimationController _back =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 260),
      )..addListener(() {
        _stretch.value = _from * (1 - Curves.easeOut.transform(_back.value));
      });
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    _stretch.dispose();
    super.dispose();
  }

  /// More pull, less stretch: never more than [MenuFixedSearch.stretchMost].
  void _pullTo(double finger) {
    _finger = math.max(0, finger);
    const most = MenuFixedSearch.stretchMost;
    _stretch.value = most * (1 - math.exp(-_finger / (2 * most)));
  }

  void _letGo() {
    if (_stretch.value == 0) return;
    _finger = 0;
    _from = _stretch.value;
    _back.forward(from: 0);
  }

  bool _onScroll(Notification n) {
    switch (n) {
      case OverscrollIndicatorNotification(depth: 0, leading: true):
        // The banner stretches instead of Android's own stretch.
        n.disallowIndicator();
      case OverscrollNotification(
            depth: 0,
            dragDetails: _?,
            :final overscroll,
            :final metrics,
          )
          when overscroll < 0 && metrics.pixels <= metrics.minScrollExtent:
        if (_back.isAnimating) _back.stop();
        _pullTo(_finger - overscroll);
      case ScrollUpdateNotification(
            depth: 0,
            dragDetails: _?,
            :final scrollDelta?,
            :final context?,
          )
          when scrollDelta > 0 && _finger > 0:
        // Up again: the stretch goes first, the page waits at its top.
        final undone = math.min(scrollDelta, _finger);
        final position = Scrollable.maybeOf(context)?.position;
        position?.correctPixels(position.pixels - undone);
        _pullTo(_finger - undone);
      case ScrollEndNotification(depth: 0):
        _letGo();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    return NotificationListener<Notification>(
      onNotification: _onScroll,
      child: Listener(
        onPointerUp: (_) => _letGo(),
        onPointerCancel: (_) => _letGo(),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: MenuFixedSearch(
            inset: inset,
            stretch: _stretch,
            head: const MenuBanner(),
            back: widget.back,
            field: widget.field,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: MenuFixedSearch.fieldHeight),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: RiderLook.side,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: widget.children,
                  ),
                ),
                ...widget.rows,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where to on the menu: Home's own white box with the red calendar. Its
/// height is fixed, so its words grow only as far as they fit.
class MenuSearchBox extends StatelessWidget {
  const MenuSearchBox({
    super.key,
    required this.onWhereTo,
    required this.onLater,
  });

  final VoidCallback onWhereTo;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.35,
    child: WhereToCard(
      whereToKey: const ValueKey('menu-where-to'),
      laterKey: const ValueKey('menu-later-square'),
      // LOW 16: its own label, not just "Later".
      laterLabel: context.l10n.scheduleForLaterChip,
      destinationAddress: null,
      onDestinationTap: onWhereTo,
      onOpenSchedule: onLater,
    ),
  );
}

/// Where to in the saved places' sheet (APPROVED-home-3): the grey rounded box with the
/// small soft shadow, "Later" a white rounded square with our calendar.
class MenuWhereTo extends StatelessWidget {
  const MenuWhereTo({
    super.key,
    required this.onWhereTo,
    required this.onLater,
    required this.laterKey,
  });

  /// The older look of this box, kept for the sheet only.
  static const double _height = 176 / 3;
  static const double _corner = 9;
  static const Color _fill = Color(0xFFEFEEF1);

  final VoidCallback onWhereTo;
  final VoidCallback onLater;

  /// The Later square's key (Saved Places has its own).
  final Key laterKey;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(_corner);
    return Semantics(
      button: true,
      label: context.l10n.whereTo,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: RiderLook.barShadow,
        ),
        child: Material(
          color: _fill,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onWhereTo,
            child: SizedBox(
              height: _height,
              // UI-10: the Later square may take what the label leaves
              // free, so large text shrinks it instead of overflowing.
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    const SizedBox(width: 17),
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
                        child: _laterSquare(context),
                      ),
                    ),
                    const SizedBox(width: 9.5),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _laterSquare(BuildContext context) => Material(
    key: laterKey,
    color: Colors.white,
    borderRadius: BorderRadius.circular(6.5),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onLater,
      excludeFromSemantics: true,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10.5),
        // LOW 16: the square is read by its own label only, not "… Later".
        child: ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LaterCalendarIcon(size: 14.5),
                const SizedBox(width: 6),
                Text(
                  context.l10n.later,
                  maxLines: 1,
                  // APPROVED-menu-page-2: the word 25 pt wide.
                  style: moveraFont(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.1,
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

/// A tappable card heard as [label] (and [hint], words the picture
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
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(menuRadius)),
          boxShadow: [
            BoxShadow(
              color: Color(0x08000000),
              offset: Offset(0, 4),
              blurRadius: 20,
            ),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: const _MenuEdge(),
          child: Material(
            color: menuCard,
            borderRadius: BorderRadius.circular(menuRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: child),
          ),
        ),
      ),
    ),
  );
}

/// The silver edge of the menu's cards: one point, light at the upper left
/// and the lower right, darker towards the two other corners.
class _MenuEdge extends CustomPainter {
  const _MenuEdge();

  static const _half = [
    (0.0, Color(0xFFF8F8FA)),
    (.25, Color(0xFFF4F5F7)),
    (.32, Color(0xFFF1F2F4)),
    (.42, Color(0xFFECEDF0)),
    (.5, Color(0xFFE8E9ED)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    // From corner to corner, whatever the card's shape: the other two
    // corners lie exactly in the middle.
    final way = Offset(.5 / size.width, .5 / size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        const Radius.circular(menuRadius),
      ).deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset.zero,
          way / way.distanceSquared,
          [
            for (final (_, c) in _half) c,
            for (final (_, c) in _half.reversed.skip(1)) c,
          ],
          [
            for (final (at, _) in _half) at,
            for (final (at, _) in _half.reversed.skip(1)) 1 - at,
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(_MenuEdge old) => false;
}

/// Wallet and Support: words at the left, the owner's picture at the right.
class MenuWideCard extends StatelessWidget {
  const MenuWideCard({
    super.key,
    required this.title,
    required this.picture,
    this.below,
    this.blue = false,
  });

  final String title;

  /// Null keeps its line empty (the balance is on its way).
  final String? below;
  final bool blue;

  /// In a 56 pt room at the right ([MenuPictures]).
  final Widget picture;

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
          SizedBox.square(dimension: 56, child: picture),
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
    required this.picture,
    required this.onTap,
    this.isNew = false,
  });

  final String title;
  final String body;

  /// At the lower end ([MenuPictures], or a sticker in demo builds).
  final Widget picture;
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
              child: card.picture,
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

/// The menu's pictures (owner, "New rider design", 04-menu), at their size
/// in the picture.
abstract final class MenuPictures {
  static const shield = 'assets/images/menu/menu_safety_flat.png';
  static const leaf = 'assets/images/menu/menu_greener_flat.png';

  /// Wallet's double arrow, 24 pt, 31 pt from the card's side.
  static Widget walletArrows() => const Align(
    alignment: AlignmentDirectional.centerEnd,
    child: Padding(
      padding: EdgeInsetsDirectional.only(end: 16),
      child: CustomPaint(
        key: ValueKey('menu-wallet-arrows'),
        size: Size.square(24),
        painter: _DoubleArrow(),
      ),
    ),
  );

  /// The support robot in its round, 54 pt.
  static Widget supportRobot({required bool bubble}) => OverflowBox(
    maxWidth: MenuRobot.size,
    maxHeight: MenuRobot.size,
    child: MenuRobot(bubble: bubble),
  );

  static Widget safetyShield() => _flat(shield, 38, 38 * 618 / 539);

  static Widget greenerLeaf() => _flat(leaf, 34, 34 * 628 / 495);

  /// 17 % smaller, in the middle of the room it had.
  static Widget _flat(String name, double width, double height) => SizedBox(
    width: width,
    height: height,
    child: Center(
      child: Image.asset(
        name,
        width: width * .83,
        height: height * .83,
        excludeFromSemantics: true,
      ),
    ),
  );

  /// A sticker as the cards had before (demo builds' cards).
  static Widget sticker(RiderSticker sticker) =>
      RiderStickerIcon(sticker, size: 40);
}

/// Two arrows of the same length, right over left (a drawing of 24 units).
class _DoubleArrow extends CustomPainter {
  const _DoubleArrow();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      Path()
        ..moveTo(2.5, 7.5)
        ..lineTo(21.5, 7.5)
        ..moveTo(17, 3)
        ..lineTo(21.5, 7.5)
        ..lineTo(17, 12)
        ..moveTo(21.5, 16.5)
        ..lineTo(2.5, 16.5)
        ..moveTo(7, 12)
        ..lineTo(2.5, 16.5)
        ..lineTo(7, 21),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF2B2D33),
    );
  }

  @override
  bool shouldRepaint(_DoubleArrow old) => false;
}
