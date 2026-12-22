import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../fixtures/open_cancel_via_menu.dart';
import '../proof/waiting_play.dart';

/// A refused step answers with the ride as it is now. In the driver app that
/// ride was stored, and the event with the same content was then dropped as
/// an echo. The rider app keeps only the version number of a refusal: the
/// news must still reach the screen.
void main() {
  setUpWaitingPlay();

  /// The ride at 74 s: the driver is away, the trip version is the same.
  Map<String, dynamic> awayRide() => Map<String, dynamic>.from(
    ((recordedWaits['normal'] as Map)['reads'] as List).firstWhere(
          (r) => ((r as Map)['s'] as num) == 74,
        )['body']
        as Map,
  );

  for (final (name, version) in [('the same', 7), ('a newer', 8)]) {
    testWidgets('a refused payment change brought the pause ($name version): '
        'the event after it still shows it', (t) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 69);
      await p.run();
      p.refusal = {...awayRide(), 'version': version};
      Object? error;
      PaymentSwitchController(api: p.api, session: AppScope.instance.ride)
          .switchMethod(tripId: 'trip-1', paymentMethod: 'cash')
          .then(
            (_) {},
            onError: (Object e) {
              error = e;
            },
          );
      await t.pump(const Duration(milliseconds: 100));
      expect(error, isA<PaymentSwitchException>());
      expect(p.refused, ['PATCH /api/v1/trips/trip-1']);
      expect(AppScope.instance.ride.projectionVersionOf('trip-1'), version);
      await p.step(); // 70 s: the event "paused", version 7.
      final paused = [...p.paused];
      await p.close();
      expect(paused, [(70, true)]);
    });
  }

  testWidgets('a refused cancel brought the pause: the screen shows it at '
      'once, and its end', (t) async {
    final p = WaitingPlay(t, 'normal', stream: true, until: 69);
    AppScope.instance.ride
      ..rideId = 'trip-1'
      ..restoreFromBackend(RideStatus.driverWaiting);
    await p.run();
    p.refusal = awayRide();
    await openCancelViaMenu(t);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Cancel trip').last);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(p.refused, ['POST /api/v1/trips/trip-1/cancel']);
    final atOnce = find
        .text(L10n.current.waitingPausedDriverAway)
        .evaluate()
        .length;
    while (p.second < 171) {
      await p.step();
    }
    final paused = [...p.paused];
    await p.close();
    expect(atOnce, 1);
    expect(paused, [(70, true), (170, false)]);
  });
}
