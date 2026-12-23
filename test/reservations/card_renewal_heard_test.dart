// L-REHOLD-SILENT (owner decision 122; L: "no proof the rider HEARS the
// switch to pay in the car"). Contract 0.18.252 cardPayments.renewalRefused:
// ONE push + bell notice each, kind card_renewal_refused (data { tripId,
// payInCarAt }) and kind card_renewal_pay_in_car (data { tripId }), both
// opening movera-rider://trips/{tripId}. The rider hears it: the push opens
// this ride (tapped from the tray, app closed or in the background), the
// push with the app open is an unread row in the Notifications list whose
// tap opens this ride, and the booked ride's page says it.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _pickup = DateTime.now().toUtc().add(const Duration(days: 2));
final _payInCarAt = _pickup.subtract(const Duration(hours: 2));

/// The two pushes as the server sends them.
final _pushes = <String, Map<String, String>>{
  'card_renewal_refused': {
    'notificationId': 'ntf_r',
    'kind': 'card_renewal_refused',
    'tripId': 'trp_1',
    'payInCarAt': _payInCarAt.toIso8601String(),
    'deepLink': 'movera-rider://trips/trp_1',
  },
  'card_renewal_pay_in_car': {
    'notificationId': 'ntf_p',
    'kind': 'card_renewal_pay_in_car',
    'tripId': 'trp_1',
    'deepLink': 'movera-rider://trips/trp_1',
  },
};

class _Push implements PushService {
  final open = StreamController<PushPayload>.broadcast();
  final tapped = StreamController<PushPayload>.broadcast();
  @override
  Stream<PushPayload> get foregroundMessages => open.stream;
  @override
  Stream<PushPayload> get openedMessages => tapped.stream;
  @override
  Future<PushPayload?> takeInitialMessage() async => null;
  @override
  Future<void> register() async {}
  @override
  Future<void> unregister() async {}
}

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

Map<String, Object?> _trip(String state, String method) => {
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
  'paymentMethod': method,
  if (method == 'card') 'paymentMethodId': 'pm_visa',
  'cardRenewal': {'state': state, 'payInCarAt': _payInCarAt.toIso8601String()},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    L10n.use('en');
  });

  for (final MapEntry(key: kind, value: data) in _pushes.entries) {
    PushPayload push() => PushPayload.fromMap(
      data,
      title: 'Movera',
      body: 'The card hold of your booked ride.',
    );

    test('$kind: read as a push for ride trp_1', () {
      expect(push().destination, PushDestination.ride);
      expect(push().routedRideId, 'trp_1');
    });

    test('$kind, tapped in the tray: ride trp_1 opens, not the list', () async {
      final pushes = _Push();
      final rides = <String>[];
      var lists = 0;
      final coordinator = PushCoordinator(
        push: pushes,
        notifications: NotificationsController(
          store: NotificationsRepository(),
        ),
        openRide: (id) async {
          rides.add(id);
          return true;
        },
        openNotifications: () => lists++,
      );
      addTearDown(coordinator.stop);
      await coordinator.start();
      pushes.tapped.add(push());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(rides, ['trp_1']);
      expect(lists, 0);
    });

    test('$kind with the app open: an unread row, whose tap opens ride '
        'trp_1', () async {
      final pushes = _Push();
      final store = NotificationsRepository();
      final coordinator = PushCoordinator(
        push: pushes,
        notifications: NotificationsController(store: store),
        openRide: (_) async => true,
        openNotifications: () {},
      );
      addTearDown(coordinator.stop);
      await coordinator.start();
      pushes.open.add(push());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final row = store.all().single;
      expect(row.read, isFalse);
      expect(
        notificationRideTarget(rideId: row.rideId, deepLink: row.deepLink),
        'trp_1',
      );
    });
  }

  for (final (state, method, title) in [
    ('refused', 'card', 'cardRenewalRefusedTitle'),
    ('moved_to_pay_in_car', 'cash', 'cardRenewalPayInCarTitle'),
  ]) {
    testWidgets('the booked ride\'s page says it: $state', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final reservations = ReservationController(
        store: ApiReservationRepository(
          api: ApiClient(
            env: _env,
            client: MockClient((request) async {
              final list = request.url.path == '/api/v1/rider/trips';
              return http.Response(
                jsonEncode(
                  list
                      ? {
                          'items': [_trip(state, method)],
                          'nextCursor': null,
                        }
                      : _trip(state, method),
                ),
                200,
                headers: {'content-type': 'application/json'},
              );
            }),
          ),
          cardName: (_) => 'Visa •••• 4242',
        ),
      );
      await tester.runAsync(reservations.hydrate);
      await tester.pumpWidget(
        MaterialApp(
          home: UpcomingReservationPage(
            reservationId: 'trp_1',
            controller: reservations,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final words = title == 'cardRenewalRefusedTitle'
          ? L10n.current.cardRenewalRefusedTitle
          : L10n.current.cardRenewalPayInCarTitle;
      expect(find.byKey(const ValueKey('card-renewal-note')), findsOneWidget);
      expect(find.text(words), findsOneWidget);
    });
  }
}
