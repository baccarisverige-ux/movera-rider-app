import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/driver_arriving/presentation/driver_photo_avatar.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The rider's sheet from accept until pickup, approved by the owner on
/// 2026-12-25 (Rules repo, plan/pictures/rider-account/SPEC-DRIVER-HERE.md).
/// Sizes and colours are those of driver-here-classy.cjs.
abstract final class HereLook {
  static const ink = Color(0xFF1B1D21);
  static const quiet = Color(0xFF6B7280);

  /// The list under the fixed head.
  static const ground = Color(0xFFF7F8FB);
  static const button = Color(0xFFF3F5F9);
  static const buttonMark = Color(0xFF3C4046);
  static const closeMark = Color(0xFF5B6470);
  static const paleBlue = Color(0xFFEEF5FF);
  static const blue = Color(0xFF2B8DF0);
  static const switchBlue = Color(0xFF3E9BF5);
  static const barStart = Color(0xFF8CCBFF);

  /// The map behind the open sheet.
  static const dim = Color(0xFF101626);
  static const dimOpacity = .46;

  static const radius = 28.0;
  static const cardRadius = 20.0;
  static const gap = 10.0;

  /// The head without large text.
  static const head = 100.0;

  /// How much of the next card shows under the last whole one.
  static const peek = 24.0;
  static const openPeek = 72.0;

  static const sheetShadow = [
    BoxShadow(color: Color(0x2918223A), blurRadius: 34, offset: Offset(0, -10)),
  ];
  static const cardShadow = [
    BoxShadow(color: Color(0x0D1B1D21), spreadRadius: .5),
    BoxShadow(color: Color(0x0E263454), blurRadius: 20, offset: Offset(0, 6)),
  ];
  static const headShadow = [
    BoxShadow(color: Color(0x1218223A), blurRadius: 20, offset: Offset(0, 8)),
  ];
  static const letter = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6C87A3), Color(0xFF33475D)],
  );

  static TextStyle text(
    double size, {
    double? line,
    FontWeight weight = FontWeight.w400,
    Color color = ink,
    double spacing = 0,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: line == null ? null : line / size,
    letterSpacing: spacing,
  );

  /// Large text, or a phone of 320: what stands beside the words goes
  /// under them.
  static bool tight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= 1.45 ||
      MediaQuery.sizeOf(context).width < 350;
}

/// A white card of the list.
class HereCard extends StatelessWidget {
  const HereCard({super.key, required this.child, this.onTap, this.tapKey});

  final Widget child;
  final VoidCallback? onTap;
  final Key? tapKey;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(HereLook.cardRadius),
      boxShadow: HereLook.cardShadow,
    ),
    child: Material(
      type: MaterialType.transparency,
      child: onTap == null
          ? child
          : InkWell(
              key: tapKey,
              onTap: onTap,
              borderRadius: BorderRadius.circular(HereLook.cardRadius),
              child: child,
            ),
    ),
  );
}

/// A round button, [size] to see and at least 48 to tap.
class HereRoundButton extends StatelessWidget {
  const HereRoundButton({
    super.key,
    this.tapKey,
    required this.label,
    required this.size,
    required this.onTap,
    required this.child,
  });

  final Key? tapKey;
  final String label;
  final double size;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final air = size >= 48 ? 0.0 : (48 - size) / 2;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: tapKey,
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.all(air),
              child: Ink(
                width: size,
                height: size,
                decoration: const ShapeDecoration(
                  color: HereLook.button,
                  shape: CircleBorder(),
                ),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The share mark of the head's round button.
class HereShareMark extends StatelessWidget {
  const HereShareMark({super.key});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/images/share_arrow.svg',
    width: 21,
    height: 21,
    excludeFromSemantics: true,
  );
}

/// The blue line of the head: how far the ride has come to the pickup.
class HereProgress extends StatelessWidget {
  const HereProgress({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: ColoredBox(
      color: value >= 1 ? Colors.transparent : RiderLook.track,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0, 1),
          child: const SizedBox(
            height: 3,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [HereLook.barStart, HereLook.switchBlue],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Car type, "+ Stop", where to meet, the payment, and the only three dots.
class HereTripCard extends StatelessWidget {
  const HereTripCard({
    super.key,
    required this.rideName,
    required this.place,
    required this.payment,
    required this.onMore,
    this.onAddStop,
    this.lines = const [],
  });

  final String rideName;
  final String place;
  final String payment;
  final VoidCallback onMore;

  /// Small lines under the payment, each only when it applies (T20: the
  /// stop price, a paused stop wait, the longer ride, the amount to pay in
  /// the car).
  final List<Widget> lines;

  /// Null where the route cannot change now.
  final VoidCallback? onAddStop;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.45;
    final name = Text(
      rideName,
      style: HereLook.text(13.5, line: 24, color: HereLook.quiet),
    );
    final add = switch (onAddStop) {
      final onTap? => _AddStop(onTap: onTap),
      null => null,
    };
    return HereCard(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 7, 0),
        child: Row(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (large)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 2),
                            child: Wrap(
                              spacing: 9,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [name, ?add],
                            ),
                          )
                        else
                          const SizedBox(height: 40),
                        Text(
                          place,
                          maxLines: large ? 4 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: HereLook.text(
                            16,
                            line: 22,
                            weight: FontWeight.w600,
                            spacing: -.3,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          payment,
                          key: const ValueKey('here-trip-payment'),
                          style: HereLook.text(
                            13.5,
                            line: 19,
                            color: HereLook.quiet,
                          ),
                        ),
                        for (final line in lines) ...[
                          const SizedBox(height: 4),
                          line,
                        ],
                      ],
                    ),
                  ),
                  // The touch of "+ Stop" is higher than the line it stands
                  // on.
                  if (!large)
                    PositionedDirectional(
                      top: 0,
                      start: 0,
                      end: 0,
                      height: 46,
                      child: Row(
                        children: [
                          Flexible(
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.45,
                              child: name,
                            ),
                          ),
                          if (add != null) ...[const SizedBox(width: 9), add],
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            HereRoundButton(
              tapKey: const ValueKey('waiting-more'),
              label: context.l10n.moreOptions,
              size: 38,
              onTap: onMore,
              child: const Icon(
                Icons.more_horiz_rounded,
                size: 23,
                color: HereLook.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 25 high to see, 46 to tap.
class _AddStop extends StatelessWidget {
  const _AddStop({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.l10n.addStop,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      key: const ValueKey('here-add-stop'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              color: HereLook.paleBlue,
              shape: StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '+ ${context.l10n.searchAddStopChip}',
                style: HereLook.text(
                  13.5,
                  line: 25,
                  weight: FontWeight.w600,
                  color: RiderLook.blueText,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The driver: photo or first letter, name, badge, stars, car and plate. A
/// touch opens the profile.
class HereDriverCard extends StatelessWidget {
  const HereDriverCard({
    super.key,
    required this.driver,
    required this.onTap,
    this.now,
  });

  final MatchedDriver driver;
  final VoidCallback onTap;
  final DateTime? now;

  /// Tests only: the day the "Since" year counts from when [now] is not
  /// given (the pages do not pass one). Null = the real clock.
  @visibleForTesting
  static DateTime? debugNow;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final d = driver;
    final tight = HereLook.tight(context);
    final years = d.yearsOnMovera;
    final since = years == null
        ? null
        : (now ?? debugNow ?? DateTime.now()).year - years;
    final trips = d.tripCount == null
        ? null
        : since != null
        ? l.dpTripsSince('${d.tripCount}', '$since')
        : l.driverTripCount(d.tripCount!);
    final car = [
      [
        d.vehicleMake,
        d.vehicleModel,
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' '),
      d.vehicleColor ?? '',
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    final plate = (d.plate ?? '').trim();
    // A narrow phone: the plate, a little smaller, beside the name. Large
    // text: under the car.
    final narrow = tight && MediaQuery.textScalerOf(context).scale(1) < 1.45;
    final badge = plate.isEmpty ? null : HerePlate(plate, small: narrow);
    final small = HereLook.text(13, line: 18, color: HereLook.quiet);
    final name = Text(
      d.displayFirstName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: HereLook.text(
        17.5,
        line: 24,
        weight: FontWeight.w600,
        spacing: -.3,
      ),
    );
    final rating = d.ratingLabel;
    return Semantics(
      button: true,
      label: l.dpOpenProfile,
      child: HereCard(
        key: const ValueKey('driver-on-way-card'),
        tapKey: const ValueKey('driver-on-way-open-profile'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              HerePhoto(driver: d, size: 52, letter: 21),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: narrow
                                    ? FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: name,
                                      )
                                    : name,
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: RiderLook.blueText,
                                semanticLabel: l.dpVerified,
                              ),
                            ],
                          ),
                        ),
                        if (narrow && badge != null) ...[
                          const SizedBox(width: 8),
                          badge,
                        ],
                      ],
                    ),
                    if (rating != null || trips != null)
                      _stars(tight && !narrow, rating, trips),
                    if (car.isNotEmpty) Text(car, style: small),
                    if (tight && !narrow && badge != null) ...[
                      const SizedBox(height: 6),
                      FittedBox(fit: BoxFit.scaleDown, child: badge),
                    ],
                  ],
                ),
              ),
              if (!tight && badge != null) ...[
                const SizedBox(width: 10),
                badge,
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The stars, and small behind them the trips and the year; on one line
  /// beside the plate.
  static Widget _stars(bool tight, String? rating, String? trips) {
    final line = Text.rich(
      TextSpan(
        children: [
          if (rating != null) ...[
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsetsDirectional.only(end: 3),
                child: Icon(
                  Icons.star_rounded,
                  size: 15,
                  color: Color(0xFFFFC83D),
                ),
              ),
            ),
            TextSpan(
              text: rating,
              style: HereLook.text(13, line: 18, weight: FontWeight.w600),
            ),
          ],
          if (trips != null)
            TextSpan(text: rating == null ? trips : ' · $trips'),
        ],
      ),
      style: HereLook.text(12, line: 18, color: HereLook.quiet),
    );
    if (tight) return line;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: line,
    );
  }
}

/// The driver's photo; without one the first letter.
class HerePhoto extends StatelessWidget {
  const HerePhoto({
    super.key,
    required this.driver,
    required this.size,
    required this.letter,
  });

  final MatchedDriver driver;
  final double size;
  final double letter;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: HereLook.letter,
    ),
    child: DriverPhotoAvatar(
      driver: driver,
      radius: size / 2,
      backgroundColor: Colors.transparent,
      fallback: ExcludeSemantics(
        child: driver.initial.isEmpty
            ? Icon(
                Icons.person_outline_rounded,
                size: letter * 1.3,
                color: Colors.white,
              )
            : Text(
                driver.initial,
                textScaler: TextScaler.noScaling,
                style: HereLook.text(
                  letter,
                  weight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
      ),
    ),
  );
}

/// The number plate: white with a thin black line.
class HerePlate extends StatelessWidget {
  const HerePlate(this.text, {super.key, this.small = false});

  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('swedish-plate'),
    constraints: BoxConstraints(minHeight: small ? 27 : 34),
    padding: EdgeInsets.symmetric(horizontal: small ? 9 : 12, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(small ? 8 : 9),
      border: Border.all(color: HereLook.ink, width: 1.2),
    ),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        text.toUpperCase(),
        maxLines: 1,
        style: HereLook.text(
          small ? 14 : 14.5,
          weight: FontWeight.w600,
          spacing: small ? 1.3 : 1.7,
        ),
      ),
    ),
  );
}

/// A row of the list in its own white card: drawing, words, and what stands
/// at its end.
class HereRow extends StatelessWidget {
  const HereRow({
    super.key,
    required this.drawing,
    this.drawingSize = 28,
    required this.title,
    this.lines = const [],
    this.end,
    this.endUnder = false,
    this.onTap,
    this.tapKey,
  });

  /// An asset of the rider look.
  final String drawing;
  final double drawingSize;
  final String title;

  /// Small lines under the title.
  final List<Widget> lines;
  final Widget? end;

  /// With large text [end] stands under the words.
  final bool endUnder;
  final VoidCallback? onTap;
  final Key? tapKey;

  static TextStyle get small =>
      HereLook.text(13, line: 18, color: HereLook.quiet);

  @override
  Widget build(BuildContext context) {
    final under = endUnder && MediaQuery.textScalerOf(context).scale(1) >= 1.45;
    return HereCard(
      onTap: onTap,
      tapKey: tapKey,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 16, 11),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Center(
                  child: SvgPicture.asset(
                    drawing,
                    width: drawingSize,
                    height: drawingSize,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: HereLook.text(
                        15.5,
                        line: 21,
                        weight: FontWeight.w500,
                        spacing: -.2,
                      ),
                    ),
                    ...lines,
                    if (under && end != null) ...[
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, child: end),
                    ],
                  ],
                ),
              ),
              if (!under && end != null) ...[const SizedBox(width: 12), end!],
            ],
          ),
        ),
      ),
    );
  }
}

/// The trip's code, to tell the driver.
class HereCodeRow extends StatelessWidget {
  const HereCodeRow({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '${context.l10n.tripPinTellDriver}: ${code.split('').join(' ')}',
    excludeSemantics: true,
    child: HereRow(
      key: const ValueKey('trip-pin-card'),
      drawing: RiderSticker.lock.asset,
      title: context.l10n.tripPinTellDriver,
      endUnder: true,
      end: HereCode(code, spacing: 6),
    ),
  );
}

class HereCode extends StatelessWidget {
  const HereCode(this.code, {super.key, required this.spacing});

  final String code;
  final double spacing;

  @override
  Widget build(BuildContext context) => Text(
    code,
    maxLines: 1,
    style: HereLook.text(19, weight: FontWeight.w600, spacing: spacing),
  );
}
