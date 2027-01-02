import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/history/presentation/ride_card_look.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ACTIVITY-TAB (Fable PLAN OK 1): on Home's tab layer the Rides page ends
/// above the bar like Payment and Account; pushed from the menu it keeps
/// today's full height.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ReservationController controller() => ReservationController(
    store: LocalReservationRepository(storage: MemoryReservationStorage()),
  );

  Reservation ride(int n) {
    final ended = DateTime(2026, 11, 1).subtract(Duration(hours: n));
    return Reservation(
      reservationId: 'ondemand-trip_$n',
      createdAt: ended.subtract(const Duration(minutes: 20)),
      scheduledPickupAt: ended,
      pickup: const ReservationPlace(label: 'Pickup'),
      destination: ReservationPlace(label: 'Stop $n'),
      categoryId: 'economy',
      categoryName: 'Movera',
      categoryImage: 'assets/images/rides/movera.webp',
      price: 259,
      paymentMethod: 'Apple Pay',
      status: ReservationStatus.completed,
    );
  }

  final contentEnd = find.byKey(const ValueKey('rider-tab-page-content-end'));

  Future<void> pumpTab(
    WidgetTester t,
    Size size,
    double text,
    List<Reservation> rides, {
    VoidCallback? onStartBooking,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tab = ValueNotifier<int>(HomeTabs.home);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: Stack(
            children: [
              HomeTabLayer(
                tab: tab,
                onSelect: (_) {},
                pageFor: (_) => RideHistory(
                  reservations: controller(),
                  onDemandReader: () async => rides,
                  initialTab: 1,
                  showBackButton: false,
                  onStartBooking: onStartBooking,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    tab.value = HomeTabs.activity;
    await t.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(320, 568)]) {
    for (final text in const [1.0, 1.3]) {
      testWidgets('$size text $text: the last completed ride scrolls fully '
          'above the bar', (t) async {
        await pumpTab(t, size, text, [for (var i = 0; i < 30; i++) ride(i)]);
        final end = t.getRect(contentEnd).bottom;
        expect(end, lessThan(size.height - 40));
        final list = find.byType(Scrollable).last;
        var pos = t.state<ScrollableState>(list).position;
        for (var i = 0; i < 20 && pos.pixels < pos.maxScrollExtent; i++) {
          await t.drag(list, const Offset(0, -3000));
          await t.pumpAndSettle();
          pos = t.state<ScrollableState>(list).position;
        }
        expect(pos.pixels, pos.maxScrollExtent, reason: 'at the end');
        // The list goes on behind the bar (owner 2027-01-02, picture 14), and
        // its last row at the end stands above the bar.
        expect(find.text('Stop 29'), findsOneWidget);
        final last = t.getRect(find.byType(RideSilverCard).last);
        expect(last.bottom, lessThanOrEqualTo(end), reason: '$last vs $end');
      });

      testWidgets('$size text $text: empty Completed, "Book a ride" fully '
          'above the bar and tappable', (t) async {
        var taps = 0;
        await pumpTab(t, size, text, const [], onStartBooking: () => taps++);
        final end = t.getRect(contentEnd).bottom;
        final button = find.text('Book a ride');
        // Small phone, big text: the empty state scrolls in the tab.
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        expect(t.getRect(button).bottom, lessThanOrEqualTo(end));
        expect(button.hitTestable(), findsOneWidget);
        await t.tap(button);
        expect(taps, 1);
      });
    }
  }

  testWidgets('pushed from the menu: full height as today (no tab room)', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: RideHistory(
          reservations: controller(),
          onDemandReader: () async => [for (var i = 0; i < 30; i++) ride(i)],
          initialTab: 1,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(Scrollable).last).bottom, 844);
    expect(find.byTooltip('Back'), findsOneWidget);
  });
}
