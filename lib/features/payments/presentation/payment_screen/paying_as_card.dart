import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_rows.dart';

/// Payment screens D-2 (pictures 1a / 1i): "Paying as Personal / Business"
/// with "Switch" and, small and grey under it, the other profile. Business
/// shows a briefcase. Rider look 2026-12-24: the first row of the card with
/// Movera balance.
///
/// Owner 2026-12-25 ("Okay, I pick A, the first one. A.",
/// payment-switch-four.mp4): on a touch "Switch" glides down into the small
/// word's place and the small word goes up into Switch's, becoming the other
/// profile on its way. They stay there until the next touch, which goes back
/// the same way. The icon and the name at the left change softly.
class PayingAsCard extends StatefulWidget {
  const PayingAsCard({
    super.key,
    required this.business,
    required this.onSwitch,
  });

  final bool business;
  final VoidCallback onSwitch;

  /// The film's 0.6 s.
  static const Duration glide = Duration(milliseconds: 600);

  @override
  State<PayingAsCard> createState() => _PayingAsCardState();
}

class _PayingAsCardState extends State<PayingAsCard>
    with SingleTickerProviderStateMixin {
  /// Large text (job C3): from this text scale "Switch" sits under
  /// "Paying as" (as the app's other large-text layouts, 1.6).
  static const _stackedFrom = 1.6;

  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: PayingAsCard.glide,
    value: 1,
  );

  /// The profile and the places at the end (1) of [_turn].
  late bool _to = widget.business;
  bool _toSwapped = false;

  /// He touched the button: the change that follows is shown moving. Any
  /// other (the page reads the profile) comes without movement.
  bool _touched = false;

  @override
  void didUpdateWidget(PayingAsCard old) {
    super.didUpdateWidget(old);
    if (old.business == widget.business) return;
    final touched = _touched;
    _touched = false;
    if (!touched || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _to = widget.business;
      _turn.value = 1;
    } else if (_turn.isAnimating) {
      // Touched while it moves: back the way it came.
      _to == widget.business ? _turn.forward() : _turn.reverse();
    } else {
      // At 0 (a touch taken back) the places of the start count.
      if (_turn.value == 1) _toSwapped = !_toSwapped;
      _to = widget.business;
      _turn.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _touch() {
    _touched = true;
    unawaited(HapticFeedback.lightImpact());
    widget.onSwitch();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _turn, builder: (context, _) => _row(context));

  String _nameOf(bool business) =>
      business ? context.l10n.profileBusiness : context.l10n.profilePersonal;

  /// The old layer leaves up, the new one comes from below; [move] false:
  /// only a fade (large text).
  Widget _soft(
    Widget Function(bool business) of, {
    required bool move,
    double shrink = 0,
  }) {
    if (!_turn.isAnimating) return of(widget.business);
    final at = _turn.value;
    final leaves = _smooth(at / .5);
    final comes = Curves.easeOutQuart.transform(((at - .28) / .72).clamp(0, 1));
    Widget layer(bool business, double gone, double dy) => Opacity(
      opacity: 1 - gone,
      child: Transform.translate(
        offset: Offset(0, move ? dy * gone : 0),
        child: Transform.scale(
          scale: 1 - shrink * gone,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: 1.3 * gone,
              sigmaY: 1.3 * gone,
            ),
            enabled: gone > 0 && gone < 1,
            child: of(business),
          ),
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [layer(!_to, leaves, -6), layer(_to, 1 - comes, 7)],
    );
  }

  static double _smooth(double x) {
    final t = x.clamp(0.0, 1.0);
    return t * t * t * (t * (6 * t - 15) + 10);
  }

  Widget _row(BuildContext context) {
    final l10n = context.l10n;
    final business = widget.business;
    // Large text (job C3): from text 1.6 (the app's large text) "Switch"
    // goes under "Paying as" and the profile's name may wrap, so nothing
    // overflows. Below, one row as before.
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= _stackedFrom;
    final icon = SizedBox(
      width: RiderCalmLook.lead,
      child: Center(
        child: _soft(
          (business) => RiderFlatIcon(
            business ? RiderFlatMark.business : RiderFlatMark.person,
          ),
          move: false,
          shrink: .13,
        ),
      ),
    );
    final texts = Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.payingAs, style: RiderCalmLook.subtitle),
          const SizedBox(height: 1),
          _soft(
            (business) => Text(
              _nameOf(business),
              maxLines: stacked ? null : 1,
              overflow: stacked ? null : TextOverflow.ellipsis,
              style: RiderCalmLook.title,
            ),
            move: !stacked,
          ),
        ],
      ),
    );
    final switchButton = Semantics(
      container: true,
      button: true,
      // The same words in both places.
      label: l10n.switchToProfile(_nameOf(!business)),
      onTap: _touch,
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('paying-as-switch'),
        onTap: _touch,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            widthFactor: 1,
            heightFactor: 1,
            child: _places(context, stacked),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      child: Container(
        key: ValueKey(business ? 'paying-as-business' : 'paying-as-personal'),
        padding: const EdgeInsetsDirectional.only(end: 15),
        constraints: const BoxConstraints(minHeight: RiderCalmLook.rowHeight),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      icon,
                      Expanded(child: texts),
                    ],
                  ),
                  Align(alignment: Alignment.centerRight, child: switchButton),
                ],
              )
            : Row(
                children: [
                  icon,
                  Expanded(child: texts),
                  const SizedBox(width: 8),
                  // Half the room each, so a long word wraps in its own half.
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: switchButton,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  static final _switchStyle = RiderCalmLook.title.copyWith(
    color: RiderCalmLook.blue,
    fontWeight: FontWeight.w600,
    fontSize: 15.5,
    height: 19 / 15.5,
  );

  /// "Switch" and the small word, in their two places. The room is that of
  /// both under each other, so nothing around them moves.
  Widget _places(BuildContext context, bool stacked) {
    final moving = _turn.isAnimating;
    final at = moving ? _smooth(_turn.value) : (_turn.value < 1 ? 0.0 : 1.0);
    final swaps = !stacked;
    // 0: Switch above; 1: Switch below.
    final down = !swaps ? 0.0 : (_toSwapped ? at : 1 - at);
    final arc = swaps && moving ? math.sin(math.pi * at) : 0.0;
    Widget placed(double y, double dx, double scale, Widget child) =>
        Positioned.fill(
          child: Align(
            alignment: AlignmentDirectional(1, y),
            child: Transform.translate(
              offset: Offset(dx, 0),
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.centerRight,
                child: child,
              ),
            ),
          ),
        );
    Widget word(bool business) => Text(
      _nameOf(business),
      textAlign: TextAlign.end,
      style: RiderCalmLook.subtitle,
    );
    Widget room(String text, TextStyle style) => RichText(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textAlign: TextAlign.end,
    );
    final up = 1 - down * 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Only the room: never seen.
        Opacity(
          opacity: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              room(context.l10n.scUpgradeSwitch, _switchStyle),
              Stack(
                alignment: AlignmentDirectional.centerEnd,
                children: [
                  for (final business in const [true, false])
                    room(_nameOf(business), RiderCalmLook.subtitle),
                ],
              ),
            ],
          ),
        ),
        placed(
          -up,
          -14.5 * arc,
          1 + .03 * arc,
          Text(
            context.l10n.scUpgradeSwitch,
            textAlign: TextAlign.end,
            style: _switchStyle,
          ),
        ),
        // The small word names the other profile.
        if (!moving)
          placed(up, 0, 1, word(!widget.business))
        else ...[
          placed(
            up,
            11 * arc,
            1 - .05 * arc,
            Opacity(opacity: 1 - _smooth(at / .52), child: word(_to)),
          ),
          placed(
            up,
            11 * arc,
            1 - .05 * arc,
            Opacity(opacity: _smooth((at - .48) / .52), child: word(!_to)),
          ),
        ],
      ],
    );
  }
}
