// Guest booking R7/R8 (contract.json#guestBooking privacy): the guest's name
// is another person's data: never stored on the phone, never in logs,
// breadcrumbs, crash reports or Sentry.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/core/observability/sentry_scrub.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoActive implements ActiveTripRepository {
  @override
  Future<RideSnapshot?> fetchActive() async => null;
}

const _name = 'Ali Omar';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final printed = <String>[];
  late DebugPrintCallback saved;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    GuestRiderDraft.instance.clear();
    GuestNames.instance.clearForTest();
    CrashBreadcrumbs.instance.clear();
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle;
    printed.clear();
    saved = debugPrint;
    debugPrint = (m, {wrapWidth}) => printed.add(m ?? '');
  });
  tearDown(() {
    debugPrint = saved;
    AppScope.instance.ride.restoreFromBackend(RideStatus.idle);
    AppScope.instance.ride.rideId = null;
  });

  Future<void> bookFor(int status) async {
    final api = ApiClient(
      client: MockClient((req) async {
        final sent = jsonDecode(req.body) as Map;
        return status == 201
            ? http.Response(
                jsonEncode({
                  'ride': {
                    'id': 'r1',
                    'status': 'searching',
                    'version': 1,
                    'guestName': sent['guestName'],
                  },
                }),
                201,
              )
            : http.Response(
                jsonEncode({'code': 'invalid_request', 'guestName': _name}),
                status,
              );
      }),
      env: AppEnv.current,
    );
    GuestRiderDraft.instance.choose(_name);
    try {
      await BookingCoordinator(
        api: api,
        activeTrips: _NoActive(),
      ).submitFinding(
        pickupAddress: 'A',
        destinationAddress: 'B',
        pickupLat: 59.3293,
        pickupLng: 18.0686,
        destinationLat: 59.34,
        destinationLng: 18.07,
        rideType: 'standard',
        price: 120,
        paymentMethod: 'cash',
        quoteId: 'q1',
        quoteSignedPayload: 'sig',
        quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
        quoteTotalMinor: 12000,
      );
    } catch (_) {}
  }

  for (final status in [201, 400, 503]) {
    test('booking answered $status: no name in logs, breadcrumbs or the '
        'phone', () async {
      await bookFor(status);
      expect(printed.join('\n'), isNot(contains(_name)));
      expect(
        CrashBreadcrumbs.instance.items.map((b) => b.message).join('\n'),
        isNot(contains(_name)),
      );
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains(_name)), reason: k);
      }
    });
  }

  test('a trip read: memory only, no snapshot field', () {
    final snap = RideProjection.toSnapshot({
      'tripId': 't1',
      'kind': 'live',
      'status': 'searching',
      'version': 1,
      'categoryId': 'economy',
      'pickup': {'address': 'A', 'lat': 59.3, 'lng': 18.0},
      'dropoff': {'address': 'B', 'lat': 59.4, 'lng': 18.1},
      'paymentMethod': 'cash',
      'guestName': _name,
    });
    expect(jsonEncode(snap?.toJson()), isNot(contains(_name)));
  });

  test('Sentry: guestName is a risky key; toString never shows a name', () {
    expect(sentryRiskyKey('guestName'), isTrue);
    expect(
      jsonEncode(scrubSentryMap({'guestName': _name, 'note': 'x'})),
      isNot(contains(_name)),
    );
    GuestRiderDraft.instance.choose(_name);
    GuestNames.instance.remember('t1', _name);
    expect('${GuestRiderDraft.instance}', isNot(contains(_name)));
    expect('${GuestNames.instance}', isNot(contains(_name)));
  });

  test('sign-out wipe forgets every guest name', () {
    GuestRiderDraft.instance.choose(_name);
    GuestNames.instance.remember('t1', _name);
    UserDataWipe.resetInMemory();
    expect(GuestRiderDraft.instance.name, isNull);
    expect(GuestRiderDraft.instance.offered, isNull);
    expect(GuestNames.instance.of('t1'), isNull);
  });
}
