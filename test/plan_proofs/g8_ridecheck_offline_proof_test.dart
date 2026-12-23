import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/safety/domain/ride_check_monitor.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';

/// Session G, G8: row L-RIDECHECK-WEB-OFFLINE, rider part. PROOF ONLY, no
/// change. Question: does the rider app have the driver web page's gap,
/// "car standing, no connection, nobody asks after a long stop"?
///
/// Answer of this test: YES, the same gap by design. The rider app learns
/// the car's place only from the live feed; without a connection no new
/// position comes, and the long-stop clock grows only up to the newest
/// position, never on the clock alone (ride_check_monitor.dart checkStill:
/// "The server asks when it knows"). Online the server asks.
void main() {
  const settings = RideCheckTriggerSettings(
    offRouteEnabled: false,
    longerEnabled: false,
  );
  const plan = RideCheckPlan(
    pickup: GeoPoint(59.3300, 18.0600),
    destination: GeoPoint(59.3600, 18.0000),
  );
  const stop = GeoPoint(59.3450, 18.0300);
  final t0 = DateTime.utc(2026, 12, 22, 15);
  final longStop = Duration(minutes: settings.longStopMinutes);

  RideCheckMonitor standing(Duration seen) {
    final monitor = RideCheckMonitor(settings: settings, plan: plan);
    for (var s = 0; s <= seen.inSeconds; s += 5) {
      expect(
        monitor.addSample(
          RideCheckSample(
            point: stop,
            at: t0.add(Duration(seconds: s)),
          ),
        ),
        isNull,
        reason: 'not yet a long stop',
      );
    }
    return monitor;
  }

  test('control: online, positions keep coming, the long stop is asked', () {
    final monitor = standing(const Duration(minutes: 1));
    RideCheckDetection? hit;
    for (
      var s = 65;
      s <= (longStop + const Duration(minutes: 1)).inSeconds && hit == null;
      s += 5
    ) {
      hit = monitor.addSample(
        RideCheckSample(
          point: stop,
          at: t0.add(Duration(seconds: s)),
        ),
      );
    }
    expect(hit?.trigger, RideCheckTrigger.longStop);
  });

  test(
    'GAP: no connection after 1 minute standing, nobody asks in the app',
    () {
      final monitor = standing(const Duration(minutes: 1));
      // The connection is gone: no new position. The in-trip screen still
      // calls checkStill on its timer; the car stands far past the limit.
      for (var i = 0; i < 30; i++) {
        expect(monitor.checkStill(), isNull);
      }
      // Even long after: still no question from the app itself.
      expect(longStop, greaterThan(const Duration(minutes: 1)));
      expect(monitor.checkStill(), isNull);
    },
  );
}
