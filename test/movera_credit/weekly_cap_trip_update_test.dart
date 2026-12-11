import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/driver_arriving/application/driver_tracking_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lane B job 1 (contract 0.18.209 `moveraCredit.weeklyCap.apply`, owner D6,
/// and `moveraCredit.order`, owner D4): over the driver's weekly cap the
/// server lowers the Movera part of the trip and the rider pays the
/// difference in the car, and "the rider's trip view shows the price before
/// the trip is completed". So the trip screen follows the server's
/// `moveraCredit` and `cashToCollect` on every trip update: lower than first
/// said, or gone (then the screen is today's exactly).
const _line = ValueKey<String>('trip-pay-in-car');

void _noop() {}

Map<String, Object?> _sek(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

class _Feed implements RideRealtime {
  final _events = StreamController<RideRealtimeEvent>.broadcast();
  int _sequence = 0;

  /// A whole projection (as ApiRideRealtime sends it) unless [whole] is off.
  void add({Map<String, Object?> payload = const {}, bool whole = true}) {
    _sequence += 1;
    _events.add(
      RideRealtimeEvent(
        tripId: 'trp_cap',
        status: RideStatus.tripInProgress,
        sequence: _sequence,
        version: _sequence,
        kind: RealtimeKind.tripProjection,
        driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
        payload: {if (whole) wholeProjectionKey: true, ...payload},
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

Future<void> _flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// The in-trip panel as WaitingForDriver builds it from the tracking state.
Widget _panel(DriverTrackingController? tracking) => MaterialApp(
  home: Scaffold(
    body: RiderInTripPanel(
      destinationAddress: 'Genetaleden 9, Malmö',
      rideType: 'Movera',
      paymentMethod: 'cash',
      price: 150,
      currency: 'SEK',
      moveraCredit: tracking?.moveraCredit,
      payInCar: tracking?.payInCar,
      driver: null,
      rideId: 'trp_cap',
      status: RideStatus.tripInProgress,
      onOpenProfile: _noop,
      onCall: _noop,
      onCancel: _noop,
    ),
  ),
);

/// Every widget of the panel with its text and style, in order: two panels
/// with the same list are the same screen.
List<String> _screen(WidgetTester tester) => [
  for (final widget in tester.widgetList(
    find.descendant(
      of: find.byType(RiderInTripPanel),
      matching: find.byWidgetPredicate((_) => true),
    ),
  ))
    widget is Text
        ? 'Text(${widget.data ?? widget.textSpan?.toPlainText()}, '
              '${widget.key}, ${widget.style})'
        : '${widget.runtimeType}(${widget.key})',
];

String? _text(WidgetTester tester) {
  final found = find.byKey(_line);
  if (found.evaluate().isEmpty) return null;
  return tester.widget<Text>(found).data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  DriverTrackingController start(_Feed feed) {
    final tracking = DriverTrackingController(
      realtime: feed,
      pickupLat: 59.33,
      pickupLng: 18.06,
      persistRideSnapshot: false,
    );
    addTearDown(() {
      tracking.dispose();
      feed.dispose();
    });
    tracking.start(rideId: 'trp_cap');
    return tracking;
  }

  test('tracking follows the server on every trip update: a lowered credit, '
      'then none', () async {
    final feed = _Feed();
    final tracking = start(feed);

    feed.add(payload: {moveraCreditKey: _sek(1500)});
    await _flush();
    expect(tracking.moveraCredit, const Money(1500, 'SEK'));
    expect(tracking.payInCar, isNull);

    // Weekly cap: only 5 of the 15 are left for this driver this week.
    feed.add(
      payload: {moveraCreditKey: _sek(500), tripCashToCollectKey: _sek(14500)},
    );
    await _flush();
    expect(tracking.moveraCredit, const Money(500, 'SEK'));
    expect(tracking.payInCar, const Money(14500, 'SEK'));

    // An event that is not a whole projection says nothing about money.
    feed.add(whole: false);
    await _flush();
    expect(tracking.moveraCredit, const Money(500, 'SEK'));
    expect(tracking.payInCar, const Money(14500, 'SEK'));

    // The cap is used up: the projection no longer carries a credit.
    feed.add();
    await _flush();
    expect(tracking.moveraCredit, isNull);
    expect(tracking.payInCar, isNull);
  });

  testWidgets('trip screen: a trip update with a lowered Movera part shows '
      'the higher pay-in-car amount', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final feed = _Feed();
    late DriverTrackingController tracking;
    await tester.runAsync(() async {
      tracking = start(feed);
      feed.add(payload: {moveraCreditKey: _sek(1500)});
      await _flush();
    });
    await tester.pumpWidget(_panel(tracking));
    expect(_text(tester), 'Pay the driver 135,00 kr in the car');

    await tester.runAsync(() async {
      feed.add(payload: {moveraCreditKey: _sek(500)});
      await _flush();
    });
    await tester.pumpWidget(_panel(tracking));
    expect(_text(tester), 'Pay the driver 145,00 kr in the car');

    // The same with the server's own pay-in-car amount on the update.
    await tester.runAsync(() async {
      feed.add(
        payload: {
          moveraCreditKey: _sek(200),
          tripCashToCollectKey: _sek(14800),
        },
      );
      await _flush();
    });
    await tester.pumpWidget(_panel(tracking));
    expect(_text(tester), 'Pay the driver 148,00 kr in the car');
  });

  testWidgets('trip screen: a trip update without moveraCredit is today\'s '
      'screen exactly', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Today's screen: the panel as it is built with no Movera fields at all.
    await tester.pumpWidget(_panel(null));
    final today = _screen(tester);
    expect(find.byKey(_line), findsNothing);
    expect(today.where((w) => w.startsWith('Text(')), isNotEmpty);

    final feed = _Feed();
    late DriverTrackingController tracking;
    await tester.runAsync(() async {
      tracking = start(feed);
      feed.add(payload: {moveraCreditKey: _sek(1500)});
      await _flush();
    });
    await tester.pumpWidget(_panel(tracking));
    expect(find.byKey(_line), findsOneWidget);
    expect(_screen(tester), isNot(today));

    await tester.runAsync(() async {
      feed.add();
      await _flush();
    });
    await tester.pumpWidget(_panel(tracking));
    expect(find.byKey(_line), findsNothing);
    expect(_screen(tester), today);

    // A server that never sends moveraCredit (the switch OFF): today's too.
    final offFeed = _Feed();
    late DriverTrackingController off;
    await tester.runAsync(() async {
      off = start(offFeed);
      offFeed.add();
      offFeed.add(payload: {tripCashToCollectKey: _sek(15000)});
      await _flush();
    });
    await tester.pumpWidget(_panel(off));
    expect(_screen(tester), today);
  });

  test('the projection\'s moveraCredit and cashToCollect reach the event; '
      'without them the event has neither', () async {
    Future<RideRealtimeEvent> eventFor(Map<String, Object?> extra) async {
      final server = InProcessMockClient();
      final api = ApiClient(client: server);
      final id = await _book(api);
      server.rides[id]!
        ..['status'] = 'in_trip'
        ..addAll(extra);
      final realtime = ApiRideRealtime(
        api: api,
        pollInterval: const Duration(days: 1),
      );
      addTearDown(realtime.dispose);
      final events = <RideRealtimeEvent>[];
      final sub = realtime.subscribe(id).listen(events.add);
      addTearDown(sub.cancel);
      await realtime.reconnectAndResync(id);
      for (var i = 0; i < 200 && events.isEmpty; i++) {
        await pumpEventQueue();
      }
      expect(events, isNotEmpty);
      return events.last;
    }

    final withCredit = await eventFor({
      'moveraCredit': _sek(1000),
      'walletApplied': _sek(9000),
      'cashToCollect': _sek(0),
    });
    expect(withCredit.moveraCredit, const Money(1000, 'SEK'));
    expect(withCredit.tripCashToCollect, const Money(0, 'SEK'));
    expect(withCredit.payload[wholeProjectionKey], isTrue);

    final without = await eventFor(const {});
    expect(without.moveraCredit, isNull);
    expect(without.tripCashToCollect, isNull);
    expect(without.payload[wholeProjectionKey], isTrue);
  });
}

Future<String> _book(ApiClient api) async {
  const at = {
    'pickupLat': 59.3293,
    'pickupLng': 18.0686,
    'destinationLat': 59.3326,
    'destinationLng': 18.0649,
  };
  final quote =
      (await api.post(
            '/api/v1/quotes',
            body: {'rideType': 'economy', ...at},
          ))['quote']
          as Map;
  final created = await api.post(
    '/api/v1/rides',
    body: {
      'categoryId': 'economy',
      'fare': {'amountMinor': quote['totalMinor'], 'currency': 'SEK'},
      'paymentMethodId': 'card',
      'pickupAddress': 'Pickup',
      'destinationAddress': 'Destination',
      ...at,
      'quoteId': quote['id'],
      'quoteSignedPayload': quote['signedPayload'],
      'quoteExpiresAt': quote['expiresAt'],
      'quoteTotalMinor': quote['totalMinor'],
    },
  );
  return (created['ride'] as Map)['id'] as String;
}
