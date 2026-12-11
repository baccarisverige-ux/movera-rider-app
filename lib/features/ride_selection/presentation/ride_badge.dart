import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/styles/contrast.dart';

/// Where the badge sits on the selected ride row (plan R2).
enum RideBadgeVariant {
  /// `always: false`: a pill before the description.
  pill,

  /// `always: true`: on the selected frame's top edge.
  edge,

  /// Owner after TestFlight 92 ("like the others"): a small pill on its own
  /// line inside the selected frame, radius 4, 20 tall.
  line,
}

/// A ride's badge (contract 0.18.208, CHOOSE-RIDE-REDESIGN R-3a).
///
/// [always] keeps it open while the ride is selected; otherwise it holds
/// for [hold] and then closes towards the left in [close], ease-out. With
/// reduce motion on (R6) it is drawn still and never closes. Its height is
/// always [height], open or closed, so the tile never changes size, and
/// the word is in the semantics tree from the first frame.
class RideBadge extends StatefulWidget {
  const RideBadge({
    super.key,
    required this.word,
    required this.colour,
    required this.always,
    this.variant = RideBadgeVariant.pill,
    this.tileColour = kBadgeInkLight,
  });

  /// The word as shown (already in capitals and in the app's language).
  final String word;
  final Color colour;
  final bool always;
  final RideBadgeVariant variant;

  /// The tile behind the badge; a badge colour under 3:1 against it gets
  /// a 1 pt outline in the ink colour (Fable round 3, fix 2).
  final Color tileColour;

  static const double height = 20;

  /// Exact-v2 mockup: the frame-edge badge is 15 pt tall, fully rounded.
  static const double edgeHeight = 15;
  static const hold = Duration(milliseconds: 1600);
  static const close = Duration(milliseconds: 450);

  @override
  State<RideBadge> createState() => _RideBadgeState();
}

class _RideBadgeState extends State<RideBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: RideBadge.hold + RideBadge.close,
  );

  /// 1 = open, 0 = closed: held at 1 for [RideBadge.hold], then eased out.
  late final Animation<double> _open = Tween<double>(begin: 1, end: 0).animate(
    CurvedAnimation(
      parent: _controller,
      curve: Interval(
        RideBadge.hold.inMicroseconds /
            (RideBadge.hold + RideBadge.close).inMicroseconds,
        1,
        curve: Curves.easeOut,
      ),
    ),
  );

  bool _started = false;

  bool get _closes =>
      !widget.always &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(restart: !_started);
  }

  @override
  void didUpdateWidget(RideBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync(
      restart:
          oldWidget.word != widget.word || oldWidget.always != widget.always,
    );
  }

  void _sync({required bool restart}) {
    if (!_closes) {
      _controller.stop();
      _controller.value = 0;
      return;
    }
    if (restart || !_started) {
      _started = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = badgeInkFor(widget.colour);
    // The line pill (light grey on white, owner) has no outline.
    final outline =
        widget.variant != RideBadgeVariant.line &&
        badgeNeedsOutline(widget.colour, tile: widget.tileColour);
    final radius = switch (widget.variant) {
      RideBadgeVariant.pill => RideBadge.height / 2,
      RideBadgeVariant.edge => RideBadge.edgeHeight / 2,
      RideBadgeVariant.line => 4.0,
    };
    final body = DecoratedBox(
      key: const ValueKey('ride-badge-body'),
      decoration: BoxDecoration(
        color: widget.colour,
        borderRadius: BorderRadius.circular(radius),
        border: outline ? Border.all(color: ink, width: 1) : null,
      ),
      child: Padding(
        // choose-ride-badge-inside-frame.png: the line pill is wider (about
        // 113 pt for RECOMMENDED).
        padding: EdgeInsets.symmetric(
          horizontal: widget.variant == RideBadgeVariant.line ? 10 : 8,
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            widget.word,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.3),
            style: widget.variant == RideBadgeVariant.line
                ? GoogleFonts.inter(
                    color: ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    height: 1,
                  )
                : TextStyle(
                    color: ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    height: 1,
                  ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: widget.word,
      child: ExcludeSemantics(
        child: SizedBox(
          height: widget.variant == RideBadgeVariant.edge
              ? RideBadge.edgeHeight
              : RideBadge.height,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _open,
              builder: (context, child) => Align(
                alignment: Alignment.centerLeft,
                widthFactor: _closes ? _open.value : 1,
                child: child,
              ),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}
