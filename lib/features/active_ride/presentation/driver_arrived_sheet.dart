import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/trip_pin_card.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/l10n/l10n.dart';

const Color _ink = RiderLook.ink;
const Color _muted = RiderLook.sheetSubtitle;

/// Announced once, when the driver reaches the pickup point.
///
/// The rider may have the phone in a pocket, so this has to interrupt rather
/// than quietly change a line of text on the map.
///
/// [onRoute] receives the sheet's own route so the caller can close exactly
/// this sheet later, whatever has been pushed above it (NAV-9). [covers]:
/// the Google logo of the map under it stands on this sheet too (point 18).
Future<void> showDriverArrivedSheet(
  BuildContext context, {
  MatchedDriver? driver,
  Future<void> Function()? onWay,
  ValueChanged<Route<Object?>>? onRoute,
  String? pin,
  MapCovers? covers,
}) {
  return MoveraSheet.show<void>(
    context: context,
    builder: (sheetContext) {
      final route = ModalRoute.of(sheetContext);
      if (route != null) onRoute?.call(route);
      final sheet = DriverArrivedSheet(driver: driver, onWay: onWay, pin: pin);
      return covers == null ? sheet : MapCover(covers: covers, child: sheet);
    },
  );
}

/// Closes [route] if it is still on its navigator: popped when it is on
/// top, otherwise removed without touching the routes above it.
void closeRouteByReference(Route<Object?>? route) {
  if (route == null || !route.isActive) return;
  final navigator = route.navigator;
  if (navigator == null) return;
  if (route.isCurrent) {
    navigator.pop();
  } else {
    navigator.removeRoute(route);
  }
}

class DriverArrivedSheet extends StatelessWidget {
  const DriverArrivedSheet({super.key, this.driver, this.onWay, this.pin});

  final MatchedDriver? driver;

  /// G6: the trip PIN to tell the driver (null = no PIN on this trip).
  final String? pin;
  final Future<void> Function()? onWay;

  /// B5 (finder 2026-11-07): the tap always closes the sheet. Before, a
  /// failing POST /on-the-way (offline, or 409 because the trip already
  /// moved on) threw out of the button and left the sheet open with no
  /// message. A 409 closes quietly (the trip stream shows where the ride
  /// is now); any other failure says Movera could not be reached.
  Future<void> _sendOnWayAndClose(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final unreachable = context.l10n.apiUnreachable;
    var failed = false;
    try {
      await onWay?.call();
    } catch (error, stackTrace) {
      AppLog.error(
        'ride.on_the_way_failed',
        error: error,
        stackTrace: stackTrace,
      );
      failed = !(error is ApiError && error.statusCode == 409);
    }
    if (context.mounted) Navigator.of(context).pop();
    if (failed) {
      messenger?.showSnackBar(SnackBar(content: Text(unreachable)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    // M1 (large text, from 1.6): the plate and car wrap, and the button
    // grows with its words. Below 1.6 exactly as before.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final onWayButton = FilledButton(
      key: const ValueKey('driver-arrived-on-way'),
      onPressed: () => _sendOnWayAndClose(context),
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        shape: const StadiumBorder(),
      ),
      child: Text(
        context.l10n.imOnTheWay,
        textAlign: large ? TextAlign.center : null,
        style: moveraFont(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
    final d = driver;
    final name = d?.firstName;
    final plate = d?.plate;
    final car = [
      d?.vehicleColor,
      d?.vehicleMake,
      d?.vehicleModel,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');

    // Owner 2026-11-30 ("Now build all", arrived-popup-small.mp4): the
    // same content, compact: a 42 px ringer with a swinging bell, title 19,
    // subtitle 13, the white plate badge + car, the grey PIN row with the
    // white PIN badge, a black 46 px "Jag är på väg".
    return PointerInterceptor(
      // The sheet itself keeps its corners and its size.
      child: Container(
        decoration: const BoxDecoration(gradient: RiderSky.sheet),
        padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SwingingBell(),
            const SizedBox(height: 8),
            Text(
              name == null
                  ? context.l10n.driverIsHere
                  : context.l10n.nameIsHere(name),
              textAlign: TextAlign.center,
              style: moveraFont(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.l10n.driverWaitingAtPickup,
              textAlign: TextAlign.center,
              style: moveraFont(fontSize: 13, color: _muted),
            ),
            if (d != null &&
                ((plate != null && plate.isNotEmpty) || car.isNotEmpty)) ...[
              const SizedBox(height: 12),
              if (large)
                Wrap(
                  key: const ValueKey('arrived-car-row'),
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    if (plate != null && plate.isNotEmpty)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SwedishPlate(text: plate, small: true),
                      ),
                    if (car.isNotEmpty)
                      Text(
                        car,
                        textAlign: TextAlign.center,
                        style: moveraFont(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: _ink,
                        ),
                      ),
                  ],
                )
              else
                Row(
                  key: const ValueKey('arrived-car-row'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (plate != null && plate.isNotEmpty)
                      SwedishPlate(text: plate, small: true),
                    if (car.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          car,
                          maxLines: 2,
                          style: moveraFont(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
            ],
            if (pin case final code?) ...[
              const SizedBox(height: 10),
              TripPinCard(pin: code, compact: true),
            ],
            const SizedBox(height: 14),
            if (large)
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: 46,
                ),
                child: onWayButton,
              )
            else
              ButtonMinHeight(
                width: double.infinity,
                height: 46,
                child: onWayButton,
              ),
          ],
        ),
      ),
    );
  }
}

/// Owner 2026-11-30: a bell swinging left and right (no pulse rings), still
/// with reduce motion. 2026-12-24: the yellow bell of the new look, in the
/// 42 px of the ringer before it.
class SwingingBell extends StatefulWidget {
  const SwingingBell({super.key});

  @override
  State<SwingingBell> createState() => _SwingingBellState();
}

class _SwingingBellState extends State<SwingingBell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _swing
        ..stop()
        ..value = 0.5;
    } else if (!_swing.isAnimating) {
      // About 20 s of swinging, then still (the popup is read by then).
      _swing.repeat(reverse: true, count: 22);
    }
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    key: const ValueKey('arrived-pin'),
    dimension: 42,
    child: AnimatedBuilder(
      animation: _swing,
      builder: (context, child) => Transform.rotate(
        alignment: const Alignment(0, -0.8),
        angle: (Curves.easeInOut.transform(_swing.value) - 0.5) * 0.6,
        child: child,
      ),
      // The drawing has air around the bell: 53 points of it show a bell as
      // big as the old ring, in the same place.
      child: const OverflowBox(
        maxWidth: 53,
        maxHeight: 53,
        child: RiderStickerIcon(
          RiderSticker.bell,
          key: ValueKey('arrived-bell'),
          size: 53,
        ),
      ),
    ),
  );
}

/// C1: the navy pin standing on two soft blue rings that widen calmly.
class ArrivedPin extends StatefulWidget {
  const ArrivedPin({super.key});

  @override
  State<ArrivedPin> createState() => _ArrivedPinState();
}

class _ArrivedPinState extends State<ArrivedPin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rings = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _played = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _rings
        ..stop()
        ..value = 0.5;
    } else if (!_rings.isAnimating && !_played) {
      // A few calm waves, then still (never an endless motion).
      _played = true;
      _rings.repeat(count: 3);
    }
  }

  @override
  void dispose() {
    _rings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('arrived-pin'),
      width: 210,
      height: 96,
      child: AnimatedBuilder(
        animation: _rings,
        builder: (context, _) => CustomPaint(
          painter: _RingsPainter(_rings.value),
          child: const Align(
            alignment: Alignment(0, -0.45),
            child: Icon(Icons.location_on, size: 64, color: Color(0xFF061B44)),
          ),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.78);
    for (final phase in [t, (t + 0.5) % 1]) {
      final w = 70 + 130 * phase;
      canvas.drawOval(
        Rect.fromCenter(center: c, width: w, height: w * 0.3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(
            0xFF9CC3E0,
          ).withValues(alpha: 0.9 * (1 - phase)),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t;
}
