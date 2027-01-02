import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart'
    show savedPlaceTitle;
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';

/// One place of Home's top row: Home, Work or a place the rider saved.
@immutable
class HomePlace {
  const HomePlace({
    required this.id,
    required this.title,
    required this.target,
    this.address,
    this.saved,
  });

  /// Home, Work, then the rider's own places.
  static List<HomePlace> listOf(
    AppLocalizations l10n, {
    required String? home,
    required String? work,
    required List<SavedPlaceData> saved,
  }) => [
    HomePlace(id: 'home', title: l10n.placeHome, target: 'home', address: home),
    HomePlace(id: 'work', title: l10n.placeWork, target: 'work', address: work),
    for (final p in saved)
      HomePlace(
        id: 'custom-${p.id ?? '${p.type}-${p.address}'}',
        title: savedPlaceTitle(p.title, p.type),
        target: 'custom',
        address: p.address,
        saved: p,
      ),
  ];

  final String id;
  final String title;
  final String target;
  final String? address;
  final SavedPlaceData? saved;

  HomeGlyph get line => switch (target) {
    'home' => HomeGlyph.houseLine,
    'work' => HomeGlyph.bagLine,
    _ => HomeGlyph.placeLine,
  };
}

/// Home's top row (owner, "New rider design"): Home / Work / + New and the
/// rider's own places after them, a blue bar under the chosen one. A tap
/// chooses whose address stands first in the card below; "+ New" adds one.
class HomePlaceTabs extends StatefulWidget {
  const HomePlaceTabs({
    super.key,
    required this.places,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onAdd,
    this.rightRoom = 0,
  });

  final List<HomePlace> places;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<HomePlace> onEdit;
  final VoidCallback onAdd;

  /// Kept free at the right (the menu button stands there at the top).
  final double rightRoom;

  /// From the row's top to the line under it, at normal text.
  static double get height => HomeDesign.s(68);

  @override
  State<HomePlaceTabs> createState() => _HomePlaceTabsState();
}

class _HomePlaceTabsState extends State<HomePlaceTabs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );
  final GlobalKey _row = GlobalKey();
  final Map<String, GlobalKey> _keys = {};
  final ScrollController _scroll = ScrollController();

  /// Where the bar came from (left, right); null before the first move.
  (double, double)? _from;
  int _before = 0;

  @override
  void didUpdateWidget(HomePlaceTabs old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    _before = old.selected;
    _from = _barNow(old.places, old.selected);
    if (MoveraMotion.reduced(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
    final chosen = widget.selected < widget.places.length
        ? _keyOf(widget.places[widget.selected])
        : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = chosen?.currentContext;
      if (!mounted || at == null) return;
      // Only this row scrolls, never the page around it.
      final box = at.findRenderObject();
      if (box != null && _scroll.hasClients) {
        _scroll.position.ensureVisible(
          box,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
        _scroll.position.ensureVisible(
          box,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    });
  }

  @override
  void dispose() {
    _move.dispose();
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyOf(HomePlace p) => _keys.putIfAbsent(p.id, GlobalKey.new);

  double get _seconds => _move.isAnimating
      ? _move.value * _move.duration!.inMicroseconds / 1e6
      : 10;

  (double, double)? _place(List<HomePlace> places, int index) {
    if (index >= places.length) return null;
    final tab = _keyOf(places[index]).currentContext?.findRenderObject();
    final row = _row.currentContext?.findRenderObject();
    if (tab is! RenderBox || row is! RenderBox) return null;
    if (!tab.hasSize || !row.hasSize) return null;
    final x = tab.localToGlobal(Offset.zero, ancestor: row).dx;
    // The line goes a little past the word, as drawn.
    return (x, x + tab.size.width + HomeDesign.s(2));
  }

  (double, double)? _barNow(List<HomePlace> places, int index) {
    final to = _place(places, index);
    final from = _from;
    if (to == null || from == null) return to;
    return _between(from, to, _seconds);
  }

  /// The edge that leads goes first, the other one follows.
  static (double, double) _between(
    (double, double) from,
    (double, double) to,
    double t,
  ) {
    final lead = HomeDesign.spring(t, 20);
    final lag = HomeDesign.spring(t - .03, 12);
    final right = to.$1 >= from.$1;
    return (
      from.$1 + (to.$1 - from.$1) * (right ? lag : lead),
      from.$2 + (to.$2 - from.$2) * (right ? lead : lag),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    return AnimatedBuilder(
      animation: _move,
      builder: (context, _) {
        final t = _seconds;
        final k = HomeDesign.clamp01(t / .2);
        Widget tab(int i) {
          final p = widget.places[i];
          final on = i == widget.selected;
          final blue = on ? k : (i == _before && t < .2 ? 1 - k : 0.0);
          final color = Color.lerp(HomeDesign.tabGrey, HomeDesign.blue, blue)!;
          final word = Color.lerp(
            HomeDesign.tabGrey,
            HomeDesign.blueWord,
            blue,
          )!;
          final shake = on ? HomeDesign.shake(t) : 0.0;
          return _Tab(
            key: ValueKey('home-place-tab-${p.id}'),
            barKey: _keyOf(p),
            label: p.title,
            selected: on,
            color: word,
            weight: on ? FontWeight.w600 : FontWeight.w500,
            icon: Transform.translate(
              offset: Offset(s(2.1) * shake, 0),
              child: Transform.rotate(
                angle: 5 * math.pi / 180 * shake,
                child: HomeGlyphIcon(
                  switch (p.target) {
                    'home' => HomeGlyph.house,
                    'work' => HomeGlyph.bag,
                    _ => HomeGlyph.placeLine,
                  },
                  size: s(22),
                  color: color,
                ),
              ),
            ),
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onSelect(i);
            },
            onLongPress: () => widget.onEdit(p),
          );
        }

        return Padding(
          padding: EdgeInsets.only(right: widget.rightRoom),
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: s(20)),
            child: CustomPaint(
              foregroundPainter: _BarPainter(
                // Read while painting: the row is laid out then.
                bar: () {
                  final to = _place(widget.places, widget.selected);
                  final from = _from;
                  return to == null || from == null
                      ? to
                      : _between(from, to, t);
                },
                token: (t, widget.selected, widget.places.length),
                height: s(3),
              ),
              child: Row(
                key: _row,
                children: [
                  for (var i = 0; i < 2 && i < widget.places.length; i++) ...[
                    tab(i),
                    SizedBox(width: s(24)),
                  ],
                  _Tab(
                    key: const ValueKey('home-place-tab-add'),
                    label: context.l10n.homePlaceNew,
                    spoken:
                        '${context.l10n.placeAdd}, ${context.l10n.placeNew}',
                    color: HomeDesign.tabGrey,
                    weight: FontWeight.w500,
                    gap: s(5),
                    icon: HomeGlyphIcon(
                      HomeGlyph.plus,
                      size: s(20),
                      color: HomeDesign.tabGrey,
                    ),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onAdd();
                    },
                  ),
                  for (var i = 2; i < widget.places.length; i++) ...[
                    SizedBox(width: s(24)),
                    tab(i),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.label,
    required this.color,
    required this.weight,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.selected,
    this.barKey,
    this.gap,
    this.spoken,
  });

  final String label;
  final String? spoken;
  final Color color;
  final FontWeight weight;
  final Widget icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool? selected;
  final Key? barKey;
  final double? gap;

  @override
  Widget build(BuildContext context) => MoveraHitArea(
    label: spoken ?? label,
    selected: selected,
    onTap: onTap,
    minWidth: 0,
    minHeight: 48,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: ExcludeSemantics(
        child: Container(
          key: barKey,
          height: double.infinity,
          // The words stand a little lower than the middle, near the line.
          padding: EdgeInsets.only(top: HomeDesign.s(8)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              SizedBox(width: gap ?? HomeDesign.s(7)),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: HomeDesign.display(
                  16.5,
                  weight: weight,
                  color: color,
                  spacing: -.3,
                  height: 21 / 16.5,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.bar,
    required this.token,
    required this.height,
  });

  final (double, double)? Function() bar;
  final Object token;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    final b = bar();
    if (b == null) return;
    canvas.drawRRect(
      RRect.fromLTRBR(
        b.$1,
        size.height - height,
        b.$2,
        size.height,
        const Radius.circular(2),
      ),
      Paint()..color = HomeDesign.blue,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.token != token || old.height != height;
}
