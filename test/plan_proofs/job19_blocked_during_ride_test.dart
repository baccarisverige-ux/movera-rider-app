import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/app.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan job 19, safety: a blocked rider whose app restarts during a ride must
/// keep the ride on the screen (driver, chat, safety) until it has ended.
/// RED on main c2be713c: the blocked screen covers the ride. No fix here yet.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final blocked in [false, true]) {
    testWidgets('the app restarts during a ride, rider blocked: $blocked: '
        'the ride can be seen and used', (tester) async {
      SharedPreferences.setMockInitialValues({});
      RideSnapshotStore.epoch = 0;
      AppScope.instance.ride
        ..rideId = null
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..restoreFromBackend(RideStatus.idle);
      addTearDown(() => RiderModeration.current.value = RiderModeration.none);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await RideSnapshotStore.save(
        RideSnapshot(
          status: RideStatus.tripInProgress,
          savedAt: DateTime.now(),
          pickupAddress: 'A',
          destinationAddress: 'B',
          pickupLat: 59.3293,
          pickupLng: 18.0686,
          destinationLat: 59.3326,
          destinationLng: 18.0649,
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          rideId: 'trp_going',
          driver: const MatchedDriver(id: 'd1', firstName: 'Driver'),
          version: 12,
        ),
      );
      await tester.pumpWidget(const MoveraApp());
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(WaitingForDriver), findsOneWidget, reason: 'setup');
      // The profile read of the app's start.
      final profile = SyncedProfileRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://api.staging.movera.example',
          ),
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'riderId': 'r1',
                'version': 1,
                'firstName': 'R',
                if (blocked) 'status': 'suspended',
                if (blocked)
                  'moderation': {'level': 'banned', 'reason': 'Unpaid fees'},
              }),
              200,
            ),
          ),
        ),
      );
      await profile.hydrate();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final centre = tester.getCenter(find.byType(MaterialApp));
      final onTop = tester.hitTestOnBinding(centre).path.map((e) => e.target);
      final ride = tester.renderObject(find.byType(WaitingForDriver));
      final seen = onTop.contains(ride);
      final gate = find
          .byKey(const ValueKey('account-status-support'))
          .evaluate()
          .isNotEmpty;
      AppScope.instance.rideRealtime.cancelRide();
      expect(gate, isFalse, reason: 'the blocked screen covers the ride');
      expect(seen, isTrue, reason: 'the ride cannot be touched');
    });
  }
}
