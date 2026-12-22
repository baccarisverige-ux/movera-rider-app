import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/home_reservation_chrono.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable 3, 2026-12-22: the server refuses the cancel of a booked ride for a
/// blocked rider until its driver is on the way. No Cancel button then, but
/// the reason and the way to support.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RiderModeration.current.value = RiderModeration.none;
  });
  tearDown(() => RiderModeration.current.value = RiderModeration.none);

  const words =
      'Your account is paused. To cancel this booked ride, write to support.';
  final pickup = DateTime(2026, 10, 16, 8);

  Future<ReservationController> booked() async {
    final c = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'rsv_1',
      ),
      clock: () => DateTime(2026, 10, 15, 9),
    );
    await c.create(
      ReservationDraft(
        scheduledPickupAt: pickup,
        pickup: const ReservationPlace(label: 'Stockholm Central'),
        destination: const ReservationPlace(label: 'Arlanda Airport'),
        categoryId: 'economy',
        categoryName: 'Movera',
        categoryImage: 'assets/images/rides/movera.webp',
        price: 459,
        paymentMethod: 'Cash',
      ),
    );
    return c;
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> level(WidgetTester tester, RiderModeration to) async {
    RiderModeration.current.value = to;
    await tester.pumpAndSettle();
  }

  const paused = RiderModeration(level: ModerationLevel.paused);
  final cancel = find.byKey(const ValueKey('reservation-cancel'));

  testWidgets('blocked: no Cancel, the reason and support; back after it', (
    tester,
  ) async {
    final c = await booked();
    await show(
      tester,
      UpcomingReservationPage(reservationId: 'rsv_1', controller: c),
    );
    expect(cancel, findsOneWidget);
    expect(find.text(words), findsNothing);

    await level(tester, paused);
    expect(cancel, findsNothing);
    expect(find.text(words), findsOneWidget);

    await level(tester, RiderModeration.none);
    expect(cancel, findsOneWidget);
    expect(find.text(words), findsNothing);

    await level(tester, paused);
    await tester.tap(find.text('Contact support'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(SupportMessages), findsOneWidget);
  });

  testWidgets('blocked, the driver is on the way: Cancel stays', (
    tester,
  ) async {
    final c = await booked();
    await c.update(
      'rsv_1',
      const ReservationPatch(status: ReservationStatus.driverEnRoute),
    );
    await show(
      tester,
      UpcomingReservationPage(reservationId: 'rsv_1', controller: c),
    );
    await level(tester, paused);
    expect(cancel, findsOneWidget);
    expect(find.text(words), findsNothing);
  });

  testWidgets('blocked, no driver found: no Cancel and no new ride', (
    tester,
  ) async {
    final c = await booked();
    RiderModeration.current.value = paused;
    await show(
      tester,
      Scaffold(
        body: HomeReservationChrono(
          controller: c,
          onRebook: () {},
          now: () => pickup.add(
            ReservationController.noDriverFoundAfter +
                const Duration(minutes: 1),
          ),
        ),
      ),
    );
    expect(find.text('No driver found'), findsOneWidget);
    expect(find.byKey(const Key('reservation-no-driver-cancel')), findsNothing);
    expect(find.byKey(const Key('reservation-no-driver-rebook')), findsNothing);
    expect(find.text(words), findsOneWidget);
    expect(find.text('Contact support'), findsOneWidget);
  });
}
