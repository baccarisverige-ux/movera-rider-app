import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_sheet.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/open_cancel_via_menu.dart';

/// A trip feed the test drives: each event carries the payload it is given.
class _Feed implements RideRealtime {
  final _events = StreamController<RideRealtimeEvent>.broadcast();
  int _sequence = 0;

  void add(RideStatus status, {Map<String, Object?> payload = const {}}) {
    _sequence += 1;
    _events.add(
      RideRealtimeEvent(
        tripId: 'noshow-65',
        status: status,
        sequence: _sequence,
        version: _sequence,
        driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
        payload: payload,
      ),
    );
  }

  @override
  bool get supportsRiderSignals => false;

  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => _events.stream;

  @override
  Future<void> reconnectAndResync(String rideId) async {}

  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}

  @override
  void unsubscribe() {}

  @override
  void cancelRide() {}

  @override
  void researchAfterDriverCancel() {}

  @override
  void dispose() => unawaited(_events.close());
}

Map<String, Object?> _money(int minor, String c) => {
  'amountMinor': minor,
  'currency': c,
};

/// L-NOSHOW-65: the driver came from another ride, so the customer may cancel
/// free from the server's own `chain.freeCancelAt`. The server charges 0 from
/// that moment, but a preview it sent before still names the no-show fee.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    L10n.use('en');
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() {
    LiveDataOnly.on = false;
    L10n.use('en');
  });

  /// Opens the cancel sheet after an update with [status] and [payload].
  Future<String?> sheetNote(
    WidgetTester tester,
    Map<String, Object?> payload, {
    RideStatus status = RideStatus.driverWaiting,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final feed = _Feed();
    addTearDown(feed.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'Vasagatan 1',
          destinationAddress: 'Kungsgatan 2',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3326, 18.0649),
          rideType: 'Movera',
          categoryId: 'economy',
          price: 300,
          currency: 'SEK',
          paymentMethod: 'Cash',
          rideId: 'noshow-65',
          driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
          realtime: feed,
          persistRideSnapshot: false,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final accepted = DateTime.now().toUtc().subtract(
      const Duration(minutes: 10),
    );
    feed.add(
      status,
      payload: {acceptedAtKey: WireTime.format(accepted), ...payload},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await openCancelViaMenu(tester);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(CancelReasonSheet), findsOneWidget);
    final note = tester.widget<CancelReasonSheet>(
      find.byType(CancelReasonSheet),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    return note.note;
  }

  /// The driver waits, the free waiting is over: 65 kr when the preview was
  /// made. The free cancel starts [freeIn] from now.
  Map<String, Object?> chained(Duration freeIn) => {
    wholeProjectionKey: true,
    waitingArrivedAtKey: WireTime.format(
      DateTime.now().toUtc().subtract(const Duration(minutes: 6)),
    ),
    cancelPreviewKey: {'feeNow': _money(6500, 'SEK'), 'kind': 'no_show'},
    chainKey: {
      'queued': false,
      'freeCancelAt': WireTime.format(DateTime.now().toUtc().add(freeIn)),
    },
  };

  testWidgets('the free moment has passed: no fee, as the server charges', (
    tester,
  ) async {
    LiveDataOnly.on = true;
    final note = await sheetNote(tester, chained(const Duration(minutes: -1)));
    expect(note, L10n.current.noFeeToCancel);
  });

  testWidgets('the same while the driver is on the way', (tester) async {
    LiveDataOnly.on = true;
    final note = await sheetNote(
      tester,
      chained(const Duration(minutes: -1))
        ..remove(waitingArrivedAtKey)
        ..[cancelPreviewKey] = {
          'feeNow': _money(5000, 'SEK'),
          'kind': 'cancel',
        },
      status: RideStatus.driverArriving,
    );
    expect(note, L10n.current.noFeeToCancel);
  });

  testWidgets('it passes while the ride is open, with no new event', (
    tester,
  ) async {
    LiveDataOnly.on = true;
    final start = DateTime.now();
    WaitingForDriver.cancelFeeClock = () =>
        start.add(const Duration(minutes: 5));
    addTearDown(() => WaitingForDriver.cancelFeeClock = DateTime.now);
    final note = await sheetNote(tester, chained(const Duration(minutes: 4)));
    expect(note, L10n.current.noFeeToCancel);
  });

  testWidgets('before the free moment the server fee stays', (tester) async {
    LiveDataOnly.on = true;
    final note = await sheetNote(tester, chained(const Duration(minutes: 5)));
    expect(note, contains('65,00'));
    expect(note, contains('no-show'));
  });

  testWidgets('a ride that was not chained keeps the server fee', (
    tester,
  ) async {
    LiveDataOnly.on = true;
    final note = await sheetNote(
      tester,
      chained(Duration.zero)..remove(chainKey),
    );
    expect(note, contains('65,00'));
  });
}
