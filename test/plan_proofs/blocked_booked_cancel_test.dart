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
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contract 0.18.246 riderModeration.limitedSession.bookedRide (leading
/// session 2026-12-23 01:14, with server #475): a blocked rider may read and
/// CANCEL an own booked ride that has not started; nothing else of it is open
/// (no change, no new ride). Before, the app hid Cancel and showed the reason
/// with the way to support (Fable 3, 2026-12-22), while the server refused.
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

  testWidgets('blocked: Cancel stays, no change of the ride', (tester) async {
    final c = await booked();
    await show(
      tester,
      UpcomingReservationPage(reservationId: 'rsv_1', controller: c),
    );
    expect(cancel, findsOneWidget);
    expect(find.byType(ReservationEditButton), findsOneWidget);

    await level(tester, paused);
    expect(cancel, findsOneWidget);
    expect(find.text(words), findsNothing);
    expect(find.byType(ReservationEditButton), findsNothing);

    await level(tester, RiderModeration.none);
    expect(cancel, findsOneWidget);
    expect(find.byType(ReservationEditButton), findsOneWidget);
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

  testWidgets('blocked, no driver found: Cancel, but no new ride', (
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
    expect(
      find.byKey(const Key('reservation-no-driver-cancel')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reservation-no-driver-rebook')), findsNothing);
    expect(find.text(words), findsNothing);
  });

  test('the reason system_rider_blocked reads as cancelled by Movera', () {
    expect(
      ReservationFormat.reasonLabel('system_rider_blocked'),
      'Cancelled by Movera',
    );
  });
}
