// L-CONFIRM-CARD-BUTTON (proof D c666c8d5): the push "Confirm your card"
// (kind card_confirm_needed, cardPayments.holdRenewal: "opens
// movera-rider://trips/{tripId}") must open the booked ride, whose page has
// the "Confirm card" button (cardRenewal confirm_needed). Two gaps on rider
// main dbd86556: the bell row of that push opened nothing (only
// movera://ride/{id} was read), and a booked ride the app had not loaded
// yet (the app was closed) opened the Notifications list instead.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The push as the server sends it: a bell notice, `tripId` only in the
/// link.
const _data = {
  'notificationId': 'ntf_1',
  'kind': 'card_confirm_needed',
  'deepLink': 'movera-rider://trips/trp_1',
};

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

final _pickup = DateTime.now().toUtc().add(const Duration(days: 2));

Map<String, Object?> _trip() => {
  'tripId': 'trp_1',
  'kind': 'scheduled',
  'status': 'searching',
  'version': 4,
  'categoryId': 'economy',
  'scheduledAt': _pickup.toIso8601String(),
  'createdAt': '2026-12-20T05:00:00Z',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'stops': <Object>[],
  'fare': {'amountMinor': 24200, 'currency': 'SEK'},
  'paymentMethod': 'card',
  'paymentMethodId': 'pm_visa',
  'cardRenewal': {
    'state': 'confirm_needed',
    'payInCarAt': _pickup.subtract(const Duration(hours: 2)).toIso8601String(),
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideRestoreCoordinator.instance.authRootShowing = false;
    L10n.use('en');
  });
  tearDown(() => debugNotificationReservations = null);

  test('the bell row of the push opens its ride', () {
    final store = NotificationsRepository()
      ..ingest(
        PushPayload.fromMap(_data, title: 'Confirm your card'),
        read: false,
      );
    final row = store.all().single;
    expect(
      notificationRideTarget(rideId: row.rideId, deepLink: row.deepLink),
      'trp_1',
    );
  });

  test('every trip link the server spells is a ride; others are not', () {
    for (final link in [
      'movera-rider://trips/trp_1',
      'movera://trips/trp_1',
      'movera-rider://trip/trp_1',
      'movera://ride/trp_1',
    ]) {
      expect(notificationRideTarget(deepLink: link), 'trp_1', reason: link);
    }
    for (final link in [
      'https://evil.test/trips/trp_1',
      'movera-rider://support/trp_1',
      'movera-rider://trips',
      'movera-rider://trips/trp_1/receipt',
    ]) {
      expect(notificationRideTarget(deepLink: link), isNull, reason: link);
    }
  });

  testWidgets('a booked ride the app has not loaded yet: it is read, its '
      'page opens with the "Confirm card" button', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var lists = 0;
    final reservations = ReservationController(
      store: ApiReservationRepository(
        api: ApiClient(
          env: _env,
          client: MockClient((request) async {
            final path = request.url.path;
            if (path == '/api/v1/rider/trips') lists++;
            final body = path == '/api/v1/rider/trips'
                ? {
                    'items': [_trip()],
                    'nextCursor': null,
                  }
                : _trip();
            return http.Response(
              jsonEncode(body),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
        cardName: (_) => 'Visa •••• 4242',
      ),
    );
    debugNotificationReservations = reservations;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: const Text('HOME'),
        ),
      ),
    );
    final opened = await tester.runAsync(
      () => openRideFromNotification(
        'trp_1',
      ).timeout(const Duration(seconds: 10), onTimeout: () => false),
    );
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(lists, greaterThan(0));
    expect(find.byType(UpcomingReservationPage), findsOneWidget);
    expect(find.text('Confirm card'), findsOneWidget);
  });
}
