import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_place_tabs.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';

/// Home's address card (owner, "New rider design"): the chosen place of the
/// top row first, then the newest recent destinations. When another place is
/// chosen the first row keeps its place: the old words blur away, the new
/// ones come.
class HomeAddressCard extends StatelessWidget {
  const HomeAddressCard({
    super.key,
    required this.place,
    required this.recent,
    required this.onPlace,
    required this.onEditPlace,
    required this.onRecent,
  });

  /// How many recent destinations stand under the place. The search page
  /// keeps showing all of them.
  static const int recentRows = 2;

  final HomePlace place;
  final List<String> recent;
  final ValueChanged<HomePlace> onPlace;
  final ValueChanged<HomePlace> onEditPlace;
  final ValueChanged<String> onRecent;

  /// The rows' recents: blanks left out, and not the place already on top.
  static List<String> recentFor(HomePlace place, List<String> recent) => [
    for (final a in HomeRecentPlaces.shown(recent))
      if (a.trim().toLowerCase() != place.address?.trim().toLowerCase()) a,
  ].take(recentRows).toList();

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final rows = recentFor(place, recent);
    return SilverBox(
      key: const ValueKey('home-address-card'),
      radius: s(18),
      stops: SilverEdge.places,
      shadows: const [
        BoxShadow(
          color: Color(0x0D1E222C),
          offset: Offset(0, 8),
          blurRadius: 24,
          spreadRadius: -4,
        ),
        BoxShadow(color: HomeDesign.line, spreadRadius: -1),
      ],
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(s(18)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _Row(
              key: const ValueKey('home-address-place'),
              spoken: '${place.title}, ${place.address ?? _unset(context)}',
              onTap: () => onPlace(place),
              onLongPress: () => onEditPlace(place),
              child: _PlaceChange(
                place: place,
                builder: (p, blur, seen) => _Words(
                  icon: p.line,
                  title: p.title,
                  detail: p.address ?? _unset(context),
                  blur: blur,
                  seen: seen,
                ),
              ),
            ),
            for (final (i, address) in rows.indexed) ...[
              Container(
                height: 1,
                margin: EdgeInsets.only(left: s(54), right: s(18)),
                color: HomeDesign.line,
              ),
              _recentRow(i, address),
            ],
          ],
        ),
      ),
    );
  }

  String _unset(BuildContext context) => switch (place.target) {
    'home' => context.l10n.placeSetHome,
    'work' => context.l10n.placeSetWork,
    _ => '',
  };

  Widget _recentRow(int i, String address) {
    final p = HomeRecentPlaces.split(address);
    return _Row(
      key: ValueKey('home-recent-$i'),
      spoken: p.detail.isEmpty ? p.name : '${p.name}, ${p.detail}',
      onTap: () => onRecent(address),
      child: _Words(
        titleKey: ValueKey('home-recent-name-$i'),
        icon: HomeGlyph.clockLine,
        title: p.name,
        detail: p.detail,
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.spoken,
    required this.onTap,
    required this.child,
    this.onLongPress,
  });

  final String spoken;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          // With the line between two rows: 58.
          constraints: BoxConstraints(minHeight: s(57.34)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(s(18), s(7), s(18), s(7)),
            child: Row(
              children: [
                Expanded(child: child),
                HomeGlyphIcon(
                  HomeGlyph.chevron,
                  size: s(16),
                  color: const Color(0xFFB9BDC4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({
    required this.icon,
    required this.title,
    required this.detail,
    this.titleKey,
    this.blur = 0,
    this.seen = 1,
  });

  final HomeGlyph icon;
  final String title;
  final Key? titleKey;
  final String detail;
  final double blur;
  final double seen;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    Widget child = Row(
      children: [
        SizedBox(
          width: s(22),
          child: Center(child: HomeGlyphIcon(icon, size: s(20))),
        ),
        SizedBox(width: s(14)),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                key: titleKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HomeDesign.display(
                  15.5,
                  weight: FontWeight.w600,
                  spacing: -.2,
                ),
              ),
              if (detail.isNotEmpty) ...[
                SizedBox(height: s(.4)),
                Text(
                  detail,
                  maxLines: large ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: HomeDesign.display(13.5, color: HomeDesign.rowGrey),
                ),
                SizedBox(height: s(2.6)),
              ],
            ],
          ),
        ),
      ],
    );
    if (blur > .01) {
      child = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.decal,
        ),
        child: child,
      );
    }
    return seen >= 1 ? child : Opacity(opacity: seen, child: child);
  }
}

/// The old place's words out, the new ones in, on the same spot.
class _PlaceChange extends StatefulWidget {
  const _PlaceChange({required this.place, required this.builder});

  final HomePlace place;
  final Widget Function(HomePlace place, double blur, double seen) builder;

  @override
  State<_PlaceChange> createState() => _PlaceChangeState();
}

class _PlaceChangeState extends State<_PlaceChange>
    with SingleTickerProviderStateMixin {
  static const double _all = .5;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: 1,
  );
  HomePlace? _old;

  @override
  void didUpdateWidget(_PlaceChange old) {
    super.didUpdateWidget(old);
    if (old.place.id == widget.place.id) return;
    if (MoveraMotion.reduced(context)) {
      _old = null;
      _c.value = 1;
      return;
    }
    _old = old.place;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final old = _old;
      if (old == null || _c.value >= 1) {
        return widget.builder(widget.place, 0, 1);
      }
      final t = _c.value * _all;
      final out = HomeDesign.smooth(t / .30);
      final come = HomeDesign.smooth((t - .13) / .36);
      final blur = HomeDesign.s(7);
      return Stack(
        alignment: Alignment.centerLeft,
        children: [
          widget.builder(old, blur * out, 1 - out),
          widget.builder(widget.place, blur * (1 - come), come),
        ],
      );
    },
  );
}
