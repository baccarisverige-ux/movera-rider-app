import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/confirm_change_button.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';

/// PROOF ONLY, not for merge. The push "Confirm your card" (movera-server
/// b2b9b248 src/payments/rideCard.ts:624): the bank wants the rider for a
/// hold that was renewed. FAULT tests are red on purpose; TODAY tests say
/// what the app does now.
///
/// The push as the server sends it (src/push/dispatcher.ts, a bell notice:
/// its own data, `tripId`, is not in the push, only in the bell row).
const _data = {
  'notificationId': 'ntf_1',
  'kind': 'card_confirm_needed',
  'deepLink': 'movera-rider://trips/trp_1',
};
const _title = 'Confirm your card';
const _body =
    'Your bank wants you to confirm the card hold for your booked ride. '
    'Open Movera to confirm.';

PushPayload _pushed() => PushPayload.fromMap(_data, title: _title, body: _body);

/// The words the app already has for a bank check (paymentSwitchBankCheck).
const _bankWords = 'Your bank asks you to confirm this payment.';

/// Anything on screen that tells the rider about the bank.
int _asks() =>
    find.textContaining(_title).evaluate().length +
    find.textContaining(_bankWords).evaluate().length;

class _Push implements PushService {
  _Push({this.initial});
  final PushPayload? initial;
  final open = StreamController<PushPayload>.broadcast();
  final tapped = StreamController<PushPayload>.broadcast();
  @override
  Stream<PushPayload> get foregroundMessages => open.stream;
  @override
  Stream<PushPayload> get openedMessages => tapped.stream;
  @override
  Future<PushPayload?> takeInitialMessage() async => initial;
  @override
  Future<void> register() async {}
  @override
  Future<void> unregister() async {}
}

class _Confirmer implements CardActionConfirmer {
  final asked = <String>[];
  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    asked.add(paymentIntentId);
    return const CardActionSucceeded();
  }
}

class _Geo implements GeocodingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _bankCheck() => _json({
  'code': 'conflict',
  'reason': 'payment_action_required',
  'message': 'Your bank asks you to confirm this payment.',
  'details': ['paymentIntentId:pi_9'],
}, 402);

RideSnapshot _ride() => RideSnapshot(
  status: RideStatus.driverArriving,
  savedAt: DateTime.now(),
  pickupAddress: 'Pickup',
  destinationAddress: 'Destination',
  pickupLat: 59.33,
  pickupLng: 18.06,
  destinationLat: 59.34,
  destinationLng: 18.08,
  rideType: 'Movera',
  price: 180,
  paymentMethod: 'card:pm_visa',
  rideId: 'trp_1',
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// The ride's own screen under the Notifications list, then the real opener
/// of a tapped push.
Future<bool?> _tapOverLiveRide(WidgetTester tester) async {
  _phone(tester);
  await RideSnapshotStore.save(_ride());
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        navigatorKey: moveraNavigatorKey,
        home: const Text('HOME'),
      ),
    ),
  );
  for (final (name, text) in [
    (AppRoutes.waitingForDriver, 'RIDE'),
    (AppRoutes.notifications, 'LIST'),
  ]) {
    unawaited(
      moveraNavigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: name),
          builder: (_) => Text(text),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
  final opened = await tester.runAsync(
    () => openRideFromNotification(
      'trp_1',
    ).timeout(const Duration(seconds: 10), onTimeout: () => false),
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('TODAY: the push is read as "open ride trp_1", nothing more', () {
    final push = _pushed();
    expect(push.destination, PushDestination.ride);
    expect(push.routedRideId, 'trp_1');
  });

  for (final closed in [true, false]) {
    test(
      'TODAY: tapped with the app ${closed ? 'closed' : 'in the '
                'background'}: the ride is asked for, once',
      () async {
        final push = _Push(initial: closed ? _pushed() : null);
        final rides = <String>[];
        var lists = 0;
        final coordinator = PushCoordinator(
          push: push,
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
        if (!closed) push.tapped.add(_pushed());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(rides, ['trp_1']);
        expect(lists, 0);
      },
    );
  }

  test('TODAY: arrives with the app open: only an unread row in the '
      'Notifications list', () async {
    final push = _Push();
    final store = NotificationsRepository();
    final rides = <String>[];
    var lists = 0;
    final coordinator = PushCoordinator(
      push: push,
      notifications: NotificationsController(store: store),
      openRide: (id) async {
        rides.add(id);
        return true;
      },
      openNotifications: () => lists++,
    );
    addTearDown(coordinator.stop);
    await coordinator.start();
    push.open.add(_pushed());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rides, isEmpty);
    expect(lists, 0);
    expect(store.all().single.title, _title);
    expect(store.all().single.read, isFalse);
  });

  test('FAULT: a tap on that row opens the ride', () async {
    final store = NotificationsRepository()..ingest(_pushed(), read: false);
    final row = store.all().single;
    expect(
      notificationRideTarget(rideId: row.rideId, deepLink: row.deepLink),
      'trp_1',
    );
  });

  test('TODAY: a booked ride that is not in the loaded list (app was '
      'closed): nothing opens, the Notifications list comes', () async {
    expect(await openRideFromNotification('trp_1'), isFalse);
  });

  testWidgets('TODAY: a tap during a ride shows the ride again', (
    tester,
  ) async {
    expect(await _tapOverLiveRide(tester), isTrue);
    expect(find.text('RIDE'), findsOneWidget);
    expect(find.text('LIST'), findsNothing);
  });

  testWidgets('FAULT: a tap during a ride tells the rider about the bank '
      'check', (tester) async {
    await _tapOverLiveRide(tester);
    expect(_asks(), greaterThan(0));
  });

  testWidgets('TODAY: the ride\'s payment screen cannot confirm the same card: '
      'the button is off', (tester) async {
    _phone(tester);
    final controller = PaymentScreenController(
      defaults: ProfilePaymentDefaultController(
        repository: FakeDefaults(),
        legacy: MemoryDefaultPaymentStore('cash'),
        offer: (m) async => MethodOffer.available,
        cards: () async => const [visa],
        platform: () => TargetPlatform.iOS,
        clock: () => paymentNow,
      ),
      cards: SavedCardsController(store: MemorySavedCardsStore(const [visa])),
      offer: (m) async => MethodOffer.available,
      shownBalance: () async => null,
      loadBusiness: () async => false,
      saveBusiness: (_) async {},
      platform: () => TargetPlatform.iOS,
      clock: () => paymentNow,
      ride: () => RideMethods(
        selectable: const ['card:pm_visa', 'apple'],
        current: 'card:pm_visa',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => PaymentScreenPage.open(
              context,
              controller: controller,
              confirm: ridePaymentConfirm(
                current: 'card:pm_visa',
                cashLocked: true,
                onConfirm: (_) async {},
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    bool on() => tester
        .widget<ConfirmChangeButton>(
          find.byKey(const ValueKey('payment-switch-confirm')),
        )
        .enabled;
    await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
    await tester.pumpAndSettle();
    expect(on(), isFalse);
    await tester.tap(find.byKey(const ValueKey('payment-row-apple')));
    await tester.pumpAndSettle();
    // Another method is possible: a new hold on it, checked in the app.
    expect(on(), isTrue);
  });

  test('THE TOOLS ARE THERE: the existing switch controller sends the same '
      'card again, runs the bank check and the ride keeps the card', () async {
    final sent = <Map<String, dynamic>>[];
    final confirmer = _Confirmer();
    final answer =
        await PaymentSwitchController(
          api: ApiClient(
            env: _live,
            client: MockClient((request) async {
              sent.add(jsonDecode(request.body) as Map<String, dynamic>);
              return sent.length == 1
                  ? _bankCheck()
                  : _json({
                      'tripId': 'trp_1',
                      'version': 5,
                      'paymentMethod': 'card',
                    });
            }),
          ),
          session: RideSession()..observeProjectionVersion('trp_1', 4),
          confirmer: confirmer,
        ).switchMethod(
          tripId: 'trp_1',
          paymentMethod: 'card',
          paymentMethodId: 'pm_visa',
        );
    expect(confirmer.asked, ['pi_9']);
    expect(sent.map((b) => b['paymentMethodId']), ['pm_visa', 'pi_9']);
    expect(answer['paymentMethod'], 'card');
  });

  testWidgets('FAULT: the booked ride\'s own page (where the push leads) has '
      'a way to confirm the card', (tester) async {
    _phone(tester);
    final now = DateTime(2026, 10, 15, 9);
    final controller = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'trp_1',
      ),
      clock: () => now,
    );
    await controller.create(
      ReservationDraft(
        scheduledPickupAt: DateTime(2026, 10, 16, 8),
        pickup: const ReservationPlace(label: 'Stockholm Central'),
        destination: const ReservationPlace(label: 'Arlanda Airport'),
        categoryId: 'economy',
        categoryName: 'Movera',
        categoryImage: '',
        price: 459,
        paymentMethod: 'Visa •••• 4242',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: UpcomingReservationPage(
          reservationId: 'trp_1',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final payment = find.textContaining('4242');
    await tester.scrollUntilVisible(payment.last, 200);
    await tester.tap(payment.last, warnIfMissed: false);
    await tester.pumpAndSettle();
    final paymentScreen = find.byType(PaymentScreenPage).evaluate().length;
    expect(_asks() + paymentScreen, greaterThan(0));
  });

  test('FAULT: a raised hold (a stop is added, the app is open): the bank '
      'check runs and the change goes out again', () async {
    final sent = <Map<String, dynamic>>[];
    final confirmer = _Confirmer();
    final changes = RouteChangeController(
      api: ApiClient(
        env: _live,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/route-quote')) {
            return _json({
              'routeQuoteId': 'rq_1',
              'tripId': 'trp_1',
              'total': {'amountMinor': 25000, 'currency': 'SEK'},
              'difference': {'amountMinor': 7000, 'currency': 'SEK'},
              'expiresAt': '2099-01-01T00:00:00Z',
            }, 201);
          }
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
          return _bankCheck();
        }),
      ),
      geocoding: _Geo(),
      zoneAllows: true,
      maxStops: 3,
      // Q46 (leading 2026-12-23): the test confirmer, as in the switch
      // test above; without it the real Stripe confirmer runs.
      confirmer: confirmer,
    );
    final quote = await changes.preview(
      ride: _ride(),
      destinationAddress: 'Brommaplan',
      destinationPoint: const GeoPoint(59.3383, 17.9393),
      stops: const ['Fridhemsplan'],
      stopPoints: const [GeoPoint(59.3326, 18.0296)],
    );
    String? told;
    try {
      await changes.propose(ride: _ride(), quote: quote);
    } on RouteChangeException catch (error) {
      told = error.message;
    }
    expect(sent.map((b) => b['paymentIntentId']), [
      null,
      'pi_9',
    ], reason: 'told: $told');
    expect(confirmer.asked, ['pi_9']);
  });
}
