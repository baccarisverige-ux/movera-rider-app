import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_person_filled.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/payments/presentation/payment_opening_ring.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-6 (owner pictures Bs, 6a, 6b, 2026-12-15): the
/// "Personal ⌄" / "Business ⌄" chip at the right of a pay row. It SHOWS
/// the rider's current profile. On Choose a ride a tap switches it (owner
/// 2026-12-25, [business] and [turns]); elsewhere it reads the profile
/// ([RideProfileChoice]) and a tap does what a tap on the row does.
///
/// Shown only while the Business profile is switched on
/// (`flags.businessProfile`). [reload] makes it read the profile again,
/// e.g. after the rider comes back from the payment page.
class RideProfileChip extends StatefulWidget {
  const RideProfileChip({
    super.key,
    this.onTap,
    this.reload,
    this.compact = false,
    this.dense = false,
    this.business,
    this.turns = 0,
    this.waiting = false,
    this.filledPerson = false,
  });

  /// T13 (APPROVED-ride-choice, ride choice only): Personal shows the person
  /// of line_user.svg filled royal blue instead of the sticker. New rider
  /// design (owner 2027-01-02): Business shows the all black briefcase there.
  final bool filledPerson;

  /// The profile to show; null: the chip reads it itself.
  final bool? business;

  /// A new number: the rider switched, the chip moves to [business]
  /// (choose-ride-switch-1.mp4). Else it changes without movement.
  final int turns;

  /// The switch waits for the other profile's method: a small ring in the
  /// arrow's place.
  final bool waiting;

  /// The film's 0.45 s.
  static const Duration glide = Duration(milliseconds: 450);

  final VoidCallback? onTap;
  final Listenable? reload;

  /// A narrow phone: the icon and the arrow only (the colour and the icon
  /// still show the profile; a screen reader says its name).
  final bool compact;

  /// Payment screens D-7 (owner picture 6a / 6f): the chip at the picture's
  /// size on Choose a ride, about 25 pt tall with a thin outline; the same
  /// icon, word, arrow, colours and semantics. Its tap target stays at least
  /// [denseTapHeight] tall (taps just outside the outline count). Off (the
  /// default), the chip is exactly as before.
  final bool dense;

  /// The smallest tap target of the dense chip.
  static const double denseTapHeight = 44;

  /// Personal and Business: the same light grey and black, no line; only
  /// the drawing and the word differ (business-luxury.png, 2026-12-24).
  static const Color fill = RiderLook.softButton;
  static const Color ink = RiderLook.ink;

  /// Whether the chip shows at all (the flag; tests switch it).
  static bool Function() enabled = _flagOn;

  static bool _flagOn() => AppScope.instance.flags.businessProfile;

  /// The saved profile (tests answer without a phone store).
  static Future<bool> Function() loadBusiness = RideProfileChoice.load;
  static Future<void> Function(bool business) saveBusiness =
      RideProfileChoice.save;

  @override
  State<RideProfileChip> createState() => _RideProfileChipState();
}

class _RideProfileChipState extends State<RideProfileChip>
    with SingleTickerProviderStateMixin {
  late bool _business = widget.business ?? false;

  /// From the profile before a switch (0) to the one after it (1).
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: RideProfileChip.glide,
    value: 1,
  );

  /// The profile at the end (1) of [_turn].
  late bool _to = _business;

  /// A touch while it still moves goes back the way it came.
  void _move() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _to = _business;
      _turn.value = 1;
    } else if (_turn.isAnimating) {
      _to == _business ? _turn.forward() : _turn.reverse();
    } else {
      _to = _business;
      _turn.forward(from: 0);
    }
  }

  int _reads = 0;

  @override
  void initState() {
    super.initState();
    widget.reload?.addListener(_read);
    _read();
  }

  @override
  void didUpdateWidget(RideProfileChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final business = widget.business;
    if (business != null && business != _business) {
      _business = business;
      if (oldWidget.turns != widget.turns) {
        _move();
      } else {
        _to = business;
        _turn.value = 1;
      }
    }
    if (oldWidget.reload != widget.reload) {
      oldWidget.reload?.removeListener(_read);
      widget.reload?.addListener(_read);
    }
  }

  @override
  void dispose() {
    widget.reload?.removeListener(_read);
    _turn.dispose();
    super.dispose();
  }

  void _read() {
    if (widget.business != null) return;
    final read = ++_reads;
    unawaited(
      RideProfileChip.loadBusiness().then((business) {
        // Only the newest read counts; an older, slower one is dropped.
        if (!mounted || read != _reads || business == _business) return;
        setState(() => _to = _business = business);
      }),
    );
  }

  /// One small vibration for a touch that switches.
  VoidCallback? get _tap {
    final onTap = widget.onTap;
    if (onTap == null || widget.business == null) return onTap;
    return () {
      unawaited(HapticFeedback.lightImpact());
      onTap();
    };
  }

  /// The two layers of a switch: the old one glides up and fades, the new
  /// one comes from below.
  Widget _layers(
    Widget Function(bool business) of, {
    required double up,
    required double below,
    double shrink = 0,
  }) {
    if (!_turn.isAnimating) return of(_business);
    final moves = _RideProfileMoves(_turn.value);
    Widget layer(bool business, double seen, double dy) => Opacity(
      opacity: seen,
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Transform.scale(
          scale: 1 - shrink * (1 - seen),
          child: of(business),
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      alignment: AlignmentDirectional.centerStart,
      children: [
        layer(!_to, 1 - moves.leaves, -up * moves.leaves),
        layer(_to, moves.comes, below * (1 - moves.comes)),
      ],
    );
  }

  // The sticker keeps the old icon's room and is drawn larger.
  Widget _icon(bool dense) => _layers(
    (business) => !business && widget.filledPerson
        // The person's ink 12.6 pt wide, as in the approved picture.
        ? SizedBox.square(
            dimension: dense ? 15 : 17,
            child: const OverflowBox(
              maxWidth: 17,
              maxHeight: 17,
              child: CustomPaint(
                size: Size.square(17),
                painter: RiderPersonFilled(),
              ),
            ),
          )
        : widget.filledPerson
        ? SizedBox.square(
            dimension: dense ? 15 : 17,
            child: const OverflowBox(
              maxWidth: 27,
              maxHeight: 27,
              child: RiderFlatIcon(RiderFlatMark.business, scale: .72),
            ),
          )
        : RiderStickerInRoom(
            business ? RiderSticker.business : RiderSticker.person,
            room: dense ? 15 : 17,
            size: 21,
          ),
    up: 7,
    below: 8,
    shrink: .15,
  );

  Widget _word(BuildContext context, bool dense) {
    final l10n = context.l10n;
    final style = GoogleFonts.roboto(
      fontSize: dense ? 13 : 14.5,
      fontWeight: FontWeight.w600,
      color: RideProfileChip.ink,
      height: 1.2,
    );
    String wordOf(bool business) =>
        business ? l10n.rideProfileBusiness : l10n.rideProfilePersonal;
    Widget word(bool business) => Text(
      wordOf(business),
      maxLines: 1,
      softWrap: false,
      // No "…" that comes and goes while the width follows.
      overflow: _turn.isAnimating ? TextOverflow.clip : TextOverflow.ellipsis,
      style: style,
    );
    if (!_turn.isAnimating) return word(_business);
    double widthOf(bool business) {
      final painter = TextPainter(
        text: TextSpan(
          text: wordOf(business),
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    // The button grows or shrinks with the word.
    return SizedBox(
      width: lerpDouble(
        widthOf(!_to),
        widthOf(_to),
        _RideProfileMoves(_turn.value).grows,
      ),
      child: _layers(word, up: 8.7, below: 8.7),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final business = _business;
    const ink = RideProfileChip.ink;
    final label = business
        ? l10n.rideProfileBusiness
        : l10n.rideProfilePersonal;
    final dense = widget.dense;
    final chip = AnimatedBuilder(
      animation: _turn,
      builder: (context, _) => Transform.scale(
        scale:
            1 - _RideProfileMoves.press * _RideProfileMoves(_turn.value).push,
        child: Material(
          key: ValueKey(
            business
                ? 'ride-profile-chip-business'
                : 'ride-profile-chip-personal',
          ),
          color: RideProfileChip.fill,
          shape: const StadiumBorder(),
          clipBehavior: _turn.isAnimating ? Clip.antiAlias : Clip.none,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: _tap,
            child: ConstrainedBox(
              // The whole pay row around it is the larger tap target.
              constraints: BoxConstraints(minHeight: dense ? 25 : 36),
              child: Padding(
                padding: dense
                    ? const EdgeInsets.symmetric(horizontal: 8, vertical: 2)
                    : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _icon(dense),
                    if (!widget.compact) ...[
                      SizedBox(width: dense ? 5 : 6),
                      Flexible(child: _word(context, dense)),
                    ],
                    const SizedBox(width: 2),
                    if (widget.waiting)
                      PaymentOpeningRing(
                        key: const ValueKey('ride-profile-chip-waiting'),
                        size: dense ? 15 : 18,
                      )
                    else
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: dense ? 15 : 18,
                        color: ink,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final switches = widget.business != null;
    return Semantics(
      // A button of its own when it switches, not a part of the pay row.
      container: switches,
      button: true,
      label: switches
          ? l10n.switchToProfile(
              business ? l10n.rideProfilePersonal : l10n.rideProfileBusiness,
            )
          : label,
      value: switches ? label : null,
      onTap: switches ? _tap : null,
      excludeSemantics: true,
      child: dense
          // A tap just above or below the thin chip still counts: the
          // target is at least [RideProfileChip.denseTapHeight] tall.
          ? GestureDetector(
              key: const ValueKey('ride-profile-chip-tap-area'),
              behavior: HitTestBehavior.opaque,
              onTap: _tap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: RideProfileChip.denseTapHeight,
                ),
                child: Center(widthFactor: 1, child: chip),
              ),
            )
          : chip,
    );
  }
}

/// The film's curves (choose-ride-switch-1.cjs) at [at], 0 to 1.
class _RideProfileMoves {
  const _RideProfileMoves(this.at);

  final double at;

  /// How far the button gives under the finger.
  static const press = .035;

  double get push => at >= 1 ? 0 : math.sin(math.pi * (at / .7).clamp(0, 1));

  double get leaves => Curves.easeInOutCubic.transform((at / .55).clamp(0, 1));

  double get comes =>
      Curves.easeOutCubic.transform(((at - .3) / .7).clamp(0, 1));

  double get grows => Curves.easeInOutCubic.transform(at.clamp(0, 1));
}

/// The rider's profile as a plain word, only to read (owner 2026-12-23,
/// decisions 232 and 237: Set pickup). No tap, no arrow, no frame.
class RideProfileWord extends StatefulWidget {
  const RideProfileWord({super.key, required this.style});

  final TextStyle style;

  @override
  State<RideProfileWord> createState() => _RideProfileWordState();
}

class _RideProfileWordState extends State<RideProfileWord> {
  late final Future<bool> _business = RideProfileChip.loadBusiness();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _business,
    builder: (context, read) => Text(
      read.data ?? false
          ? context.l10n.rideProfileBusiness
          : context.l10n.rideProfilePersonal,
      textAlign: TextAlign.right,
      style: widget.style,
    ),
  );
}
