import 'dart:math' as math;

import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Announced once, when the driver reaches the pickup point.
///
/// The rider may have the phone in a pocket, so this has to interrupt rather
/// than quietly change a line of text on the map.
///
/// [onRoute] receives the sheet's own route so the caller can close exactly
/// this sheet later, whatever has been pushed above it (NAV-9). [covers]:
/// the Google logo of the map under it stands on this sheet too (point 18).
/// [livePin]: the code as it comes and goes while the sheet is open (T20:
/// opened from the saved status, the code comes with the first live
/// answer); it wins over [pin].
Future<void> showDriverArrivedSheet(
  BuildContext context, {
  MatchedDriver? driver,
  Future<void> Function()? onWay,
  ValueChanged<Route<Object?>>? onRoute,
  String? pin,
  ValueListenable<String?>? livePin,
  MapCovers? covers,
}) {
  return MoveraSheet.show<void>(
    context: context,
    barrierColor: const Color(0x4D121214),
    radius: HereLook.radius,
    builder: (sheetContext) {
      final route = ModalRoute.of(sheetContext);
      if (route != null) onRoute?.call(route);
      final Widget sheet = livePin == null
          ? DriverArrivedSheet(driver: driver, onWay: onWay, pin: pin)
          : ValueListenableBuilder<String?>(
              valueListenable: livePin,
              builder: (_, code, _) =>
                  DriverArrivedSheet(driver: driver, onWay: onWay, pin: code),
            );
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
    // M1 (large text, from 1.6): the plate stands above the car.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final d = driver;
    final name = d?.firstName;
    final plate = d?.plate?.trim() ?? '';
    final car = [
      [
        d?.vehicleMake,
        d?.vehicleModel,
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' '),
      d?.vehicleColor ?? '',
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    final carText = Text(
      car,
      textAlign: TextAlign.center,
      style: HereLook.text(14, line: 20, weight: FontWeight.w500),
    );

    // Owner 2026-12-25 (driver-here-popup.png): plain white, a grey row for
    // the code, a black button. The same words and functions as before.
    return PointerInterceptor(
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, math.max(16, inset)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Very large text scrolls; the button always stands.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SwingingBell(),
                      const SizedBox(height: 2),
                      Text(
                        name == null
                            ? context.l10n.driverIsHere
                            : context.l10n.nameIsHere(name),
                        textAlign: TextAlign.center,
                        style: HereLook.text(
                          21.5,
                          line: 28,
                          weight: FontWeight.w600,
                          spacing: -.5,
                        ),
                      ),
                      Text(
                        context.l10n.driverWaitingAtPickup,
                        textAlign: TextAlign.center,
                        style: HereLook.text(
                          14,
                          line: 22,
                          color: HereLook.quiet,
                        ),
                      ),
                      if (plate.isNotEmpty || car.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        (large ? Column.new : Row.new)(
                          key: const ValueKey('arrived-car-row'),
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (plate.isNotEmpty)
                              if (large)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: HerePlate(plate, small: true),
                                )
                              else
                                HerePlate(plate, small: true),
                            if (plate.isNotEmpty && car.isNotEmpty)
                              SizedBox.square(dimension: large ? 6 : 9),
                            if (car.isNotEmpty)
                              if (large) carText else Flexible(child: carText),
                          ],
                        ),
                      ],
                      if (pin case final code?) ...[
                        const SizedBox(height: 10),
                        _code(context, code, large),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: double.infinity,
                  minHeight: 50,
                ),
                child: FilledButton(
                  key: const ValueKey('driver-arrived-on-way'),
                  onPressed: () => _sendOnWayAndClose(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1B1C20),
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    context.l10n.imOnTheWay,
                    textAlign: TextAlign.center,
                    style: HereLook.text(
                      16,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _code(BuildContext context, String code, bool large) {
    final tell = Text(
      context.l10n.tripPinTellDriver,
      style: HereLook.text(14.5, line: 20, weight: FontWeight.w500),
    );
    final digits = HereCode(code, spacing: 5);
    return Semantics(
      container: true,
      label: '${context.l10n.tripPinTellDriver}: ${code.split('').join(' ')}',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('trip-pin-card'),
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 46),
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F3F5),
          borderRadius: BorderRadius.circular(16),
        ),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  tell,
                  FittedBox(fit: BoxFit.scaleDown, child: digits),
                ],
              )
            : Row(
                children: [
                  Expanded(child: tell),
                  const SizedBox(width: 10),
                  digits,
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
