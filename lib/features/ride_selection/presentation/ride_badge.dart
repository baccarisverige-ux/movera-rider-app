import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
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

  /// New rider design: the pill inside the chosen card is 19 tall.
  static const double lineHeight = 19;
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

  /// Large text (job C7, session A 18:45): from this text scale the word
  /// grows with the text and the pill with it; below, as before.
  static const _largeFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeFrom;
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
          horizontal: widget.variant == RideBadgeVariant.line ? 9 : 8,
          vertical: large ? 3 : 0,
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            widget.word,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            textScaler: large
                ? MediaQuery.textScalerOf(context)
                : MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
            style: widget.variant == RideBadgeVariant.line
                ? moveraFont(
                    color: ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.42,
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
        child: large
            // The pill grows with its word (never "…"); only a word wider
            // than the room is made smaller, inside its own line.
            ? ConstrainedBox(
                constraints: BoxConstraints(minHeight: _height),
                child: _closing(
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: body,
                  ),
                ),
              )
            : SizedBox(height: _height, child: _closing(body)),
      ),
    );
  }

  double get _height => switch (widget.variant) {
    RideBadgeVariant.edge => RideBadge.edgeHeight,
    RideBadgeVariant.line => RideBadge.lineHeight,
    RideBadgeVariant.pill => RideBadge.height,
  };

  /// The badge closing from the right (when it does not stay).
  Widget _closing(Widget body) => ClipRect(
    child: AnimatedBuilder(
      animation: _open,
      builder: (context, child) => Align(
        alignment: Alignment.centerLeft,
        widthFactor: _closes ? _open.value : 1,
        child: child,
      ),
      child: body,
    ),
  );
}
