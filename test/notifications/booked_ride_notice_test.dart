// A notice opens the booked ride it names, also while the page of another
// booked ride is open: that page is replaced, Back goes where it went.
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
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

Map<String, Object?> _trip(int n, String to) {
  final pickup = DateTime.now().toUtc().add(Duration(days: n));
  return {
    'tripId': 'trp_$n',
    'kind': 'scheduled',
    'status': 'searching',
    'version': 4,
    'categoryId': 'economy',
    'scheduledAt': pickup.toIso8601String(),
    'createdAt': '2026-12-20T05:00:00Z',
    'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': to, 'lat': 59.3143, 'lng': 18.0735},
    'stops': <Object>[],
    'fare': {'amountMinor': 24200, 'currency': 'SEK'},
    'paymentMethod': n == 2 ? 'card' : 'cash',
    if (n == 2) 'paymentMethodId': 'pm_visa',
    if (n == 2)
      'cardRenewal': {
        'state': 'confirm_needed',
        'payInCarAt': pickup
            .subtract(const Duration(hours: 2))
            .toIso8601String(),
      },
  };
}

/// Phone notices, tapped by the test.
class _Push implements PushService {
  _Push({this.launch});

  /// The notice that started the closed app.
  final PushPayload? launch;
  final opened = StreamController<PushPayload>.broadcast();

  @override
  Stream<PushPayload> get foregroundMessages => const Stream.empty();
  @override
  Stream<PushPayload> get openedMessages => opened.stream;
  @override
  Future<PushPayload?> takeInitialMessage() async => launch;
  @override
  Future<void> register() async {}
  @override
  Future<void> unregister() async {}
}

PushPayload _cardNotice(int n) => PushPayload.fromMap({
  'notificationId': 'ntf_$n',
  'kind': 'card_confirm_needed',
  'deepLink': 'movera-rider://trips/trp_$n',
}, title: 'Confirm your card');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late ReservationController reservations;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideRestoreCoordinator.instance.authRootShowing = false;
    L10n.use('en');
  });
  tearDown(() => debugNotificationReservations = null);

  Future<void> home(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final trips = [_trip(1, 'Medborgarplatsen'), _trip(2, 'Arlanda')];
    debugNotificationReservations = reservations = ReservationController(
      store: ApiReservationRepository(
        api: ApiClient(
          env: _env,
          client: MockClient((request) async {
            final path = request.url.path;
            final named = trips.where((t) => path.contains('${t['tripId']}'));
            if (path != '/api/v1/rider/trips' && named.isEmpty) {
              return http.Response('{"code":"not_found"}', 404);
            }
            return http.Response(
              jsonEncode(
                named.firstOrNull ?? {'items': trips, 'nextCursor': null},
              ),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
        cardName: (_) => 'Visa •••• 4242',
      ),
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: const Scaffold(body: Text('HOME')),
        ),
      ),
    );
  }

  Future<void> run(WidgetTester tester, Future<void> Function() step) async {
    await tester.runAsync(step);
    await tester.pumpAndSettle();
    // The step ran on real time, so its page change ends there too.
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String id) =>
      run(tester, () => openRideFromNotification(id));

  Finder pages() => find.byType(UpcomingReservationPage, skipOffstage: false);
  String shown(WidgetTester tester) =>
      tester.widget<UpcomingReservationPage>(pages()).reservationId;
  Future<void> back(WidgetTester tester) async {
    moveraNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
  }

  testWidgets('R3 the notice of ride 2 opens ride 2 while the page of ride 1 '
      'is open; Back goes to Home', (tester) async {
    await home(tester);
    await tap(tester, 'trp_1');
    expect(shown(tester), 'trp_1');
    await tap(tester, 'trp_2');
    expect(shown(tester), 'trp_2');
    await back(tester);
    expect(find.text('HOME'), findsOneWidget);
    expect(pages(), findsNothing);
  });

  testWidgets('the same ride tapped twice: its page stays as it '
      'is', (tester) async {
    await home(tester);
    await tap(tester, 'trp_1');
    final page = tester.state(pages());
    await tap(tester, 'trp_1');
    expect(tester.state(pages()), same(page));
  });

  testWidgets('the page was opened from a list: the same ride stays, the '
      'other one opens', (tester) async {
    await home(tester);
    await run(tester, () => reservations.refresh(now: true));
    unawaited(
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.reservationUpcoming),
          builder: (_) => UpcomingReservationPage(
            reservationId: 'trp_1',
            controller: reservations,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final page = tester.state(pages());
    await tap(tester, 'trp_1');
    expect(tester.state(pages()), same(page));
    await tap(tester, 'trp_2');
    expect(shown(tester), 'trp_2');
  });

  testWidgets('a row of the Notifications list: ride 1, back, ride 2; Back '
      'goes to the list', (tester) async {
    await home(tester);
    unawaited(
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.notifications),
          builder: (_) => const Scaffold(body: Text('LIST')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.text('LIST'));
    for (final id in ['trp_1', 'trp_2']) {
      await run(tester, () => openNotificationRide(context, id));
      expect(shown(tester), id);
      await back(tester);
      expect(find.text('LIST'), findsOneWidget);
    }
  });

  for (final (name, closed) in [
    ('in the background with ride 1 open', false),
    ('closed', true),
  ]) {
    testWidgets('"Confirm your card" of ride 2 tapped on the phone, the app '
        '$name: ride 2 with its button', (tester) async {
      await home(tester);
      final push = _Push(launch: closed ? _cardNotice(2) : null);
      if (!closed) await tap(tester, 'trp_1');
      final done = Completer<void>.sync();
      final coordinator = PushCoordinator(
        push: push,
        openRide: (id) async {
          final opened = await openRideFromPush(id);
          done.complete();
          return opened;
        },
        openNotifications: () => fail('the list opened'),
        notifications: NotificationsController(
          store: NotificationsRepository(),
        ),
      );
      addTearDown(coordinator.stop);
      await run(tester, () async {
        await coordinator.start();
        if (!closed) push.opened.add(_cardNotice(2));
        await done.future.timeout(const Duration(seconds: 20));
      });
      expect(shown(tester), 'trp_2');
      expect(find.text('Confirm card'), findsOneWidget);
      await back(tester);
      expect(find.text('HOME'), findsOneWidget);
    });
  }

  testWidgets('ride 3 does not exist any more: the existing note, ride 1 '
      'stays', (tester) async {
    await home(tester);
    await tap(tester, 'trp_1');
    final page = tester.state(pages());
    final context = tester.element(pages());
    await run(tester, () => openNotificationRide(context, 'trp_3'));
    expect(tester.state(pages()), same(page));
    expect(find.text(L10n.current.notificationRideEnded), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('pages without an item stay as they are: one, whatever asks '
      'twice', (tester) async {
    await home(tester);
    for (var time = 0; time < 2; time++) {
      expect(
        pushPageOnce(
          () => const Scaffold(body: Text('LIST')),
          AppRoutes.notifications,
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
    }
    expect(find.text('LIST', skipOffstage: false), findsOneWidget);
  });
}
