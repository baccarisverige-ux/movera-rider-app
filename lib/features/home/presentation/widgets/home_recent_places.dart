import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// HOME-RECENT (owner 2026-12-12; mockup look 2, rows in one soft white
/// card): the rider's last destinations on Home, under "Schedule a ride".
/// One tap starts a booking to that place. Shown only when there is at
/// least one recent destination; at most [maxShown], newest first.
class HomeRecentPlaces extends StatelessWidget {
  const HomeRecentPlaces({
    super.key,
    required this.addresses,
    required this.onTap,
    this.rowsKey,
    this.listKey,
    this.listMaxHeight,
  });

  /// On: "Recent" replaces "Your month" + "Start your journey". Off: Home
  /// is exactly as before (Rule 21). Build define MOVERA_HOME_RECENT
  /// (default on, in TestFlight and release alike); tests set it directly.
  static bool enabled = const bool.fromEnvironment(
    'MOVERA_HOME_RECENT',
    defaultValue: true,
  );

  /// Owner 2026-12-12 ("The recent can be more than 3 and can scroll
  /// down", button "10"): up to ten, as many as the controller keeps.
  static const int maxShown = 10;

  /// How often Home changed the rows' cap (tests: it settles, no loop).
  /// Counted only inside an `assert` (never in a release build).
  @visibleForTesting
  static int debugCapChanges = 0;

  /// Counts a cap change (debug builds only).
  static void noteCapChange() {
    assert(() {
      debugCapChanges++;
      return true;
    }());
  }

  /// The rows shown for [recent] (newest first): blanks left out, at most
  /// [maxShown].
  static List<String> shown(List<String> recent) => [
    for (final a in recent)
      if (a.trim().isNotEmpty) a,
  ].take(maxShown).toList();

  /// The recent destinations, newest first (already cut to [maxShown]).
  final List<String> addresses;
  final void Function(String address) onTap;

  /// Measures the rows at their natural height (also while capped).
  final Key? rowsKey;

  /// On the capped area, so Home can tell a drag that starts on it (the
  /// list then drives the drag, as the page scroll does at large text).
  final Key? listKey;

  /// Owner 2026-12-12 (short phones, "scroll only the addresses"): when set,
  /// the rows sit in an area of this height and scroll there; the Home page
  /// itself does not scroll. Null: the rows at their natural height.
  final double? listMaxHeight;

  /// The confirm sheet's calm palette (Option A).
  static const Color ink = Color(0xFF111111);
  static const Color grey = Color(0xFF6E6E73);
  static const Color hairline = Color(0xFFECECEE);
  static const Color wash = Color(0xFFF5F5F7);

  /// The app's default font, as the Plan ahead card above and the journey
  /// sections it replaces (the system font on iOS, Roboto on Android).
  static TextStyle _t(double size, {bool strong = false, Color color = ink}) =>
      TextStyle(
        fontSize: size,
        fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
        color: color,
        height: 1.25,
      );

  /// A recent address as a name (up to the first comma) and the rest.
  static ({String name, String detail}) split(String address) {
    final text = address.trim();
    final comma = text.indexOf(',');
    if (comma < 0) return (name: text, detail: '');
    return (
      name: text.substring(0, comma).trim(),
      detail: text.substring(comma + 1).trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final places = shown(addresses);
    if (places.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('home-recent-places'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Semantics(
            header: true,
            child: Text(context.l10n.recent, style: _t(16, strong: true)),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 14,
                offset: Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.white,
            child: _rowsArea(
              Column(
                key: rowsKey,
                children: [
                  for (var i = 0; i < places.length; i++) ...[
                    if (i > 0)
                      Container(
                        height: 1,
                        margin: const EdgeInsets.only(left: 60),
                        color: hairline,
                      ),
                    _row(i, places[i]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _rowsArea(Widget rows) {
    final max = listMaxHeight;
    if (max == null) return rows;
    return KeyedSubtree(
      key: listKey,
      child: SizedBox(
        key: const ValueKey('home-recent-list'),
        height: max,
        child: _ScrollingRows(child: rows),
      ),
    );
  }

  Widget _row(int i, String address) {
    final p = split(address);
    final spoken = p.detail.isEmpty ? p.name : '${p.name}, ${p.detail}';
    // Screen reader: one button per row, its name and address.
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('home-recent-$i'),
        onTap: () => onTap(address),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: wash,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.schedule_rounded,
                  size: 17,
                  color: grey,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A long name: two lines at most, then "…".
                    Text(
                      p.name,
                      key: ValueKey('home-recent-name-$i'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _t(15),
                    ),
                    if (p.detail.isNotEmpty)
                      Text(
                        p.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _t(12.5, color: grey),
                      ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: Color(0xFFB0B0B5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rows scrolling inside their own area. They use the sheet's own
/// scroll controller (the page never scrolls while they do), so the sheet
/// hands drags over as it does for its content: a drag down with the list
/// at its top moves the sheet down, a drag up below full moves the sheet up
/// first. The drag starts where the finger went down (no touch slop lost,
/// so a drag on a row moves the sheet as far as one on Plan ahead). The thin
/// bar shows while the list moves; a soft fade at the bottom edge says more
/// rows are below, gone at the end.
class _ScrollingRows extends StatefulWidget {
  const _ScrollingRows({required this.child});

  final Widget child;

  @override
  State<_ScrollingRows> createState() => _ScrollingRowsState();
}

class _ScrollingRowsState extends State<_ScrollingRows> {
  bool _atEnd = false;

  bool _onMetrics(ScrollMetrics m) {
    final atEnd = m.extentAfter < 1;
    if (atEnd != _atEnd) setState(() => _atEnd = atEnd);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = PrimaryScrollController.maybeOf(context);
    Widget list = SingleChildScrollView(
      key: const ValueKey('home-recent-list-scroll'),
      primary: controller != null,
      physics: const ClampingScrollPhysics(),
      dragStartBehavior: DragStartBehavior.down,
      child: widget.child,
    );
    if (controller != null) {
      list = RawScrollbar(
        controller: controller,
        thickness: 3,
        radius: const Radius.circular(2),
        thumbColor: const Color(0x33000000),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: list,
      );
    }
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onMetrics(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _onMetrics(n.metrics),
        child: Stack(
          children: [
            list,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 18,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  key: const ValueKey('home-recent-list-fade'),
                  opacity: _atEnd ? 0 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
