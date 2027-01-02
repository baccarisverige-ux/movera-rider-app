import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:movera_rider/app/deferred_screens.dart';

import '../ride_selection/real_fonts.dart';
import 'machine.dart';

const _steps = int.fromEnvironment('TAP_STEPS', defaultValue: 40);

/// The tapping machine on a booked ride (driver assigned, driver left, in
/// a random order) and on the "ride cancelled" page.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() {
    L10n.use('en');
    debugDefaultTargetPlatformOverride = null;
  });

  const driver = ReservationDriver(
    firstName: 'Sam',
    rating: 4.8,
    vehicle: 'Volvo EX40',
    plate: 'TAP 001',
  );

  Future<void> run(
    WidgetTester tester,
    int seed,
    String what,
    void Function() open,
    Machine m,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadRealFonts);
    // Wallet, Ride history and Chat load on open; loaded now, in real
    // time, so no test inherits a load begun in an earlier one.
    await tester.runAsync(loadDeferredScreens);
    // ignore: avoid_print
    print('tapping machine ($what) seed $seed');
    // In the app these pages sit above Home: a base page under them.
    await tester.pumpWidget(
      m.app(const Scaffold(body: Center(child: Text('home')))),
    );
    open();
    await m.settle(10);
    await m.check();
    for (var i = 0; i < _steps; i++) {
      // Left to the base page: open the page again (as from Home).
      if (m.pages.stack.length == 1) {
        open();
        await m.settle(10);
      }
      await m.step();
      await m.check();
    }
    // ignore: avoid_print
    print(
      'PAGES $what seed $seed :: ${m.pages.log.where((l) => l.startsWith('push')).map((l) => l.substring(5)).toSet().join(' ; ')}',
    );
    await tester.pumpWidget(const SizedBox());
    // Let the app's own time limits (up to 60 s) run out after the end.
    await tester.pump(const Duration(seconds: 70));
    // Errors from the last step and the end count too.
    await m.check();
    for (final f in m.faults.entries) {
      // ignore: avoid_print
      print('FAULT $what seed $seed :: ${f.key}\n${f.value}\n');
    }
    expect(newFaults(m), isEmpty, reason: '$what seed $seed');
  }

  // The app stands at one of these moments (UTC), the pickup is two days
  // later: the walk of a seed is the same whenever the tests run. The minute
  // decides the way: at :18 the seeds walk far, at :30 in the late evening
  // they turn the wheels of the Book later page instead.
  final moments = <String, DateTime>{
    'an ordinary noon': DateTime.utc(2027, 6, 15, 12, 18),
    'an ordinary late evening': DateTime.utc(2027, 6, 15, 22, 30),
    'the last evening of a month': DateTime.utc(2027, 1, 31, 22, 30),
    'the last evening of the year': DateTime.utc(2027, 12, 31, 22, 30),
    'a leap day': DateTime.utc(2028, 2, 29, 12, 18),
    // Half an hour before the clocks change in Sweden (01:00 UTC).
    'the night the clocks go forward': DateTime.utc(2027, 3, 28, 0, 30),
    'the night the clocks go back': DateTime.utc(2027, 10, 31, 0, 30),
  };

  for (final MapEntry(key: day, value: held) in moments.entries) {
    for (final seed in seeds(const [1, 2])) {
      testWidgets('tapping machine on a booked ride, $day, seed $seed', (
        tester,
      ) async {
        StockholmSchedule.clock = () => held;
        addTearDown(() => StockholmSchedule.clock = DateTime.now);
        final c = ReservationController(
          store: LocalReservationRepository(
            storage: MemoryReservationStorage(),
            nextId: () => 'rsv_tap',
            clock: () => held,
          ),
          clock: () => held,
        );
        await c.create(
          ReservationDraft(
            scheduledPickupAt: held.add(const Duration(days: 2)),
            pickup: const ReservationPlace(label: 'Sveavägen 1'),
            destination: const ReservationPlace(label: 'Arlanda Express'),
            categoryId: 'economy',
            categoryName: 'Movera',
            categoryImage: 'assets/images/rides/movera.webp',
            price: 522,
            paymentMethod: 'Cash',
          ),
        );
        final m = Machine(tester, seed)
          ..placeholderBase = true
          ..event = (rnd) async {
            // A driver takes the booking or leaves it, in any order; a
            // refusal (no driver to leave) is part of the game.
            final take = rnd.nextBool();
            try {
              if (take) {
                await c.applyDriverAssignment('rsv_tap', driver: driver);
              } else {
                await c.applyDriverCancellation('rsv_tap');
              }
            } catch (_) {}
            return take ? 'event driver assigned' : 'event driver left';
          };
        await run(
          tester,
          seed,
          'booked',
          () => moveraNavigatorKey.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => UpcomingReservationPage(
                reservationId: 'rsv_tap',
                controller: c,
              ),
            ),
          ),
          m,
        );
      });
    }
  }

  for (final seed in seeds(const [1, 2])) {
    testWidgets('tapping machine on a cancelled ride, seed $seed', (
      tester,
    ) async {
      await run(
        tester,
        seed,
        'cancelled',
        // As the app shows it: the shared sheet over the ride.
        () => showRideCancelledSheet(
          moveraNavigatorKey.currentContext!,
          route: 'Sveavägen 1 → Hornsgatan 2',
          fee: null,
        ),
        Machine(tester, seed)..placeholderBase = true,
      );
    });
  }
}
