import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import 'rides_expand_harness.dart';

/// RIDES-EXPAND (owner mockup 2026-12-10): Activity > Rides cards open in
/// place; the first of each list is open; an open card has the route with
/// its length and time, Rebook and Get help (no rating); Get help opens a
/// ticket on the trip with the ride's details already written.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previousPlatform;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previousPlatform = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    PastRideRouteMap.debugLive = true;
  });
  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previousPlatform;
    CustomGoogleMap.debugWaitForMaps = null;
    PastRideRouteMap.debugLive = null;
  });

  Finder map(String id) => find.byKey(ValueKey('ride-card-map-ondemand-$id'));
  Finder chevron(String id) =>
      find.byKey(ValueKey('ride-card-chevron-ondemand-$id'));

  testWidgets('Completed: the first card is open, the others closed', (
    t,
  ) async {
    await pumpExpandRides(t, tab: 1);
    expect(map('trip_arlanda'), findsOneWidget);
    expect(map('trip_solna'), findsNothing);
    expect(find.byKey(const ValueKey('history-route-map')), findsOneWidget);
    expect(find.text('36.8 km • 34 min'), findsOneWidget);
    expect(find.text('Rebook'), findsOneWidget);
    expect(find.text('Get help'), findsOneWidget);
    expect(find.textContaining('rating'), findsNothing);
    expect(chevron('trip_solna'), findsOneWidget);
    expect(find.text('Completed ride'), findsNothing, reason: 'no sheet');
  });

  testWidgets('the chevron opens a closed card and closes an open one', (
    t,
  ) async {
    await pumpExpandRides(t, tab: 1);
    await t.ensureVisible(chevron('trip_solna'));
    await t.pumpAndSettle();
    await t.tap(chevron('trip_solna'));
    await t.pumpAndSettle();
    expect(map('trip_solna'), findsOneWidget);
    expect(map('trip_arlanda'), findsOneWidget, reason: 'stays open');
    await t.ensureVisible(chevron('trip_arlanda'));
    await t.tap(chevron('trip_arlanda'));
    await t.pumpAndSettle();
    expect(map('trip_arlanda'), findsNothing);
  });

  testWidgets('Cancelled: its own first card is open', (t) async {
    await pumpExpandRides(t, tab: 2);
    expect(map('trip_gamla'), findsOneWidget);
    expect(map('trip_kth'), findsNothing);
  });

  testWidgets('Rebook hands back the ride (same pickup and drop-off)', (
    t,
  ) async {
    Reservation? rebooked;
    await pumpExpandRides(t, tab: 1, onRebook: (r) => rebooked = r);
    await t.tap(find.text('Rebook'));
    expect(rebooked?.pickup.label, 'Odenplan, 113 22 Stockholm');
    expect(
      rebooked?.destination.label,
      'Stockholm Arlanda Airport, Terminal 5',
    );
  });

  testWidgets('Get help opens the ride help screen with the ride', (t) async {
    await pumpExpandRides(t, tab: 1);
    await t.tap(find.text('Get help'));
    await t.pumpAndSettle();
    expect(find.byType(RideHelpScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('ride-help-ride')), findsOneWidget);
  });

  test('the pill: length and time, either alone, or nothing', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
      const RideRouteSummary(meters: 36800, seconds: 2040).label(en),
      '36.8 km • 34 min',
    );
    expect(const RideRouteSummary(meters: 36800).label(en), '36.8 km');
    expect(const RideRouteSummary(seconds: 4500).label(en), '1 h 15 min');
    expect(const RideRouteSummary().label(en), isNull);
  });

  group('Get help', () {
    Future<List<Map<String, String?>>> pumpHelp(
      WidgetTester t, {
      List<String> topics = const ['ride_dispute', 'payment', 'other'],
    }) async {
      t.view.physicalSize = const Size(402, 874);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final sent = <Map<String, String?>>[];
      await t.pumpWidget(
        MaterialApp(
          home: RideHelpScreen(
            ride: completedRides.first,
            topics: () async => topics,
            send:
                ({
                  String? tripId,
                  required String category,
                  required String subject,
                  required String text,
                }) async => sent.add({
                  'tripId': tripId,
                  'category': category,
                  'subject': subject,
                  'text': text,
                }),
          ),
        ),
      );
      await t.pumpAndSettle();
      return sent;
    }

    // Owner 2026-12-25 (get-help-ride-1.png): the ride stands in its card,
    // no longer as text in the rider's box; support still gets the lines.
    testWidgets(
      'the ride card holds the ride and the topic, his box is empty',
      (t) async {
        await pumpHelp(t);
        await t.tap(find.text('Driver or car'));
        await t.pumpAndSettle();
        final box = t.widget<TextField>(
          find.byKey(const ValueKey('ride-help-message')),
        );
        expect(box.controller!.text, isEmpty);
        final card = find.byKey(const ValueKey('ride-help-ride'));
        for (final part in [
          // Owner 2026-12-25 23:42: all details stay on the ride card.
          'Comfort',
          'Odenplan, 113 22 Stockholm',
          'Stockholm Arlanda Airport, Terminal 5',
          'Apple Pay',
          'Driver or car',
        ]) {
          expect(
            find.descendant(of: card, matching: find.textContaining(part)),
            findsOneWidget,
            reason: part,
          );
        }
      },
    );

    testWidgets('only the server topics that are on, Something else always', (
      t,
    ) async {
      await pumpHelp(t, topics: const ['payment']);
      expect(
        find.byKey(const ValueKey('ride-help-choice-payment')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ride-help-choice-ride_dispute')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ride-help-choice-lost_item')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ride-help-choice-other')),
        findsOneWidget,
      );
    });

    testWidgets('send opens a ticket on the trip and the picked topic', (
      t,
    ) async {
      final sent = await pumpHelp(t);
      final send = find.byKey(const ValueKey('ride-help-send'));
      // A topic and own words are both needed.
      expect(send, findsNothing);
      await t.tap(find.text('Driver or car'));
      await t.pumpAndSettle();
      expect(t.widget<InkWell>(send).onTap, isNull);
      await t.enterText(
        find.byKey(const ValueKey('ride-help-message')),
        'The car was dirty',
      );
      await t.pump();
      await t.tap(send);
      await t.pumpAndSettle();
      expect(sent, hasLength(1));
      expect(sent.single['tripId'], 'trip_arlanda');
      expect(sent.single['category'], 'ride_dispute');
      final text = sent.single['text'];
      expect(text, contains('Ride type: Comfort'));
      expect(text, contains('Date and time: '));
      expect(text, contains('From: Odenplan, 113 22 Stockholm'));
      expect(text, contains('To: Stockholm Arlanda Airport, Terminal 5'));
      expect(text, contains('Price: '));
      expect(text, contains('Payment: Apple Pay'));
      expect(text, endsWith('The car was dirty'));
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('ride-help-sent')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('ride-help-sent')), findsOneWidget);
      expect(find.text('Open support messages'), findsOneWidget);
    });
  });
}
