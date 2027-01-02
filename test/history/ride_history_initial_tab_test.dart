import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ACTIVITY-TAB (owner 2026-12-08): the Rides page opens on Completed and
/// without a back arrow only when Home's Activity tab asks; from the menu
/// (the defaults) it stays exactly as today.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ReservationController controller() => ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(),
      nextId: () => 'rsv_x',
    ),
  );

  Future<void> pump(WidgetTester t, Widget page) async {
    await t.pumpWidget(MaterialApp(home: page));
    await t.pumpAndSettle();
  }

  testWidgets('defaults = today: back arrow, Upcoming first', (t) async {
    await pump(
      t,
      RideHistory(reservations: controller(), onDemandReader: () async => []),
    );
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('No completed rides yet'), findsNothing);
  });

  testWidgets('initialTab 1 opens Completed; Upcoming and Cancelled still '
      'there', (t) async {
    await pump(
      t,
      RideHistory(
        reservations: controller(),
        onDemandReader: () async => [],
        initialTab: 1,
      ),
    );
    expect(find.text('No completed rides yet'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets('showBackButton false: the calm top with its arrow and X, info '
      'button stays', (t) async {
    await pump(
      t,
      RideHistory(
        reservations: controller(),
        onDemandReader: () async => [],
        showBackButton: false,
      ),
    );
    // NEW-RIDER-DESIGN section 2 (owner 2027-01-02): both go Home
    // (rides_design_test).
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.byKey(const ValueKey('rides-info-badge')), findsOneWidget);
  });

  testWidgets('onStartBooking: Book a ride calls it and pops nothing', (
    t,
  ) async {
    var calls = 0;
    var popped = false;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              await Navigator.of(context).push<Object?>(
                MaterialPageRoute(
                  builder: (_) => RideHistory(
                    reservations: controller(),
                    onDemandReader: () async => [],
                    initialTab: 1,
                    onStartBooking: () => calls++,
                  ),
                ),
              );
              popped = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Book a ride'));
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(popped, isFalse);
    expect(find.byType(RideHistory), findsOneWidget);
  });
}
