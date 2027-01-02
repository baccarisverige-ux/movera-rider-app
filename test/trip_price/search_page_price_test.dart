// The searching page itself: the class and price on it follow the trip, and
// "Couldn't update offer" gives way to "Updated offer" once the
// trip says the raise was made.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'trip_price_world.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
  });
  tearDown(() => AppScope.instance.ride.reset());

  Future<(FindingDriverController, FeedRealtime)> open(
    WidgetTester tester,
    String id,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final feed = FeedRealtime();
    addTearDown(feed.dispose);
    AppScope.instance.ride
      ..reset()
      ..rideId = id
      ..status = RideStatus.findingDriver
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = 'cash';
    final c = FindingDriverController(
      realtime: feed,
      api: ApiClient(client: ScriptedServer((_) => null), env: staging),
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(
          home: FindingDrivers(
            pickupAddress: 'Sergels torg',
            destinationAddress: 'Medborgarplatsen',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3143, 18.0735),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Pay in car',
            realtime: feed,
            controller: c,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    return (c, feed);
  }

  Future<void> some(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  testWidgets('both answers of a raise lost, then the trip says 309: the '
      'page says the offer was updated', (tester) async {
    final (c, feed) = await open(tester, 'bar');
    final toggle = find.byKey(const ValueKey('raise-bid-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await some(tester);
    final step = find.byWidgetPredicate(
      (w) => w.key is ValueKey && '${w.key}'.contains('raise-bid-step-'),
    );
    await tester.tap(step.first);
    await some(tester);
    final confirm = find.byKey(const ValueKey('raise-bid-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await some(tester);
    final words = find.text(L10n.current.editOfferFailed);
    expect(words, findsOneWidget);
    feed.c.add(
      eventOf(
        serverTrip('bar', version: 3, fare: 30900, raised: 5000),
        RideStatus.findingDriver,
      ),
    );
    await some(tester);
    expect(c.currentPrice, 309);
    expect(words, findsNothing);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Updated offer: 309,00 kr'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the car class on the page follows the trip', (tester) async {
    final (_, feed) = await open(tester, 'cls');
    expect(find.textContaining('Priority'), findsNothing);
    feed.c.add(
      eventOf(
        serverTrip('cls', version: 3, fare: 33900, category: 'priority'),
        RideStatus.findingDriver,
      ),
    );
    await some(tester);
    expect(find.textContaining('Priority'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
