import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Row L-BOOKED-BLOCKED-RESTART (Fable 3, fable3-answers-1000.md point 3;
/// contract 0.18.246 limitedSession.bookedRide): after a restart a blocked
/// rider's own booked rides that have not started are read again (GET
/// /rider/trips?kind=scheduled is open to him), and the blocked screen
/// shows one line per ride with "View booked ride", which opens the ride.
final _pickup = DateTime.now().add(const Duration(days: 3));

Reservation _ride(ReservationStatus status, {String id = 'trp_booked'}) =>
    Reservation(
      reservationId: id,
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      scheduledPickupAt: _pickup,
      pickup: const ReservationPlace(label: 'Sergels torg'),
      destination: const ReservationPlace(label: 'Medborgarplatsen'),
      categoryId: 'economy',
      categoryName: 'Movera',
      categoryImage: 'assets/images/rides/movera.webp',
      price: 244,
      paymentMethod: 'Cash',
      status: status,
    );

Widget _app() => MoveraScreenUtilInit(
  builder: (_, _) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (_, child) => ModerationGate(child: child!),
    home: const Scaffold(body: Text('Home')),
  ),
);

Future<void> _stored(WidgetTester tester, List<Reservation> rides) async {
  SharedPreferences.setMockInitialValues({
    PrefsReservationStorage.key: jsonEncode([
      for (final ride in rides) ride.toJson(),
    ]),
  });
  await tester.runAsync(() => AppScope.instance.reservations.hydrate());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    addTearDown(() => RiderModeration.current.value = RiderModeration.none);
  });

  // First in this file: nothing is stored yet (one store per test run).
  testWidgets('control: no booked ride, the blocked screen is as before', (
    tester,
  ) async {
    RiderModeration.current.value = RiderModeration.fromJson({
      'level': 'banned',
      'reason': 'Unpaid fees',
    });
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('View booked ride'), findsNothing);
    expect(find.text('Contact support'), findsOneWidget);
  });

  for (final level in ['banned', 'paused']) {
    testWidgets('a $level rider sees the own booked ride and opens it', (
      tester,
    ) async {
      await _stored(tester, [
        _ride(ReservationStatus.scheduled),
        // A ride that ended is not a booked ride.
        _ride(ReservationStatus.completed, id: 'trp_done'),
        // Nor one whose driver is on the way or there: the server counts
        // it as going (limitedSession.ts RIDE_GOING), not "not started".
        _ride(ReservationStatus.driverEnRoute, id: 'trp_on_way'),
        _ride(ReservationStatus.driverArrived, id: 'trp_there'),
      ]);
      expect(AppScope.instance.reservations.upcoming(), hasLength(3));
      RiderModeration.current.value = RiderModeration.fromJson({
        'level': level,
        'reason': 'Unpaid fees',
        if (level == 'paused') 'until': '2027-12-30T10:00:00Z',
      });
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(find.textContaining('You have a booked ride on '), findsOneWidget);
      expect(find.text('View booked ride'), findsOneWidget);
      await tester.ensureVisible(find.text('View booked ride'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View booked ride'));
      await tester.pumpAndSettle();
      final page = tester.widget<UpcomingReservationPage>(
        find.byType(UpcomingReservationPage),
      );
      expect(page.reservationId, 'trp_booked');
      expect(tester.takeException(), isNull);
    });
  }

  // The new look: three booked rides (the server's most) on the smallest
  // phone with the largest text push nothing out of reach.
  testWidgets('small phone, large text, three booked rides: every button can '
      'be reached and is named', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AccountStatusScreen(
            moderation: RiderModeration.fromJson({
              'level': 'banned',
              'reason': 'Unpaid fees',
            }),
            bookedRides: [
              for (final id in ['a', 'b', 'c'])
                _ride(ReservationStatus.driverAssigned, id: id),
            ],
            onViewBooked: (_) {},
            onContactSupport: () {},
            onSignOut: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('View booked ride'), findsNWidgets(3));
    for (final key in ['view-a', 'view-b', 'view-c', 'support', 'sign-out']) {
      final button = find.byKey(ValueKey('account-status-$key'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(button.hitTestable(), findsOneWidget, reason: key);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    }
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
