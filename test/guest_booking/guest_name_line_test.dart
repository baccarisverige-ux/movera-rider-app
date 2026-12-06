// Guest booking R6 (owner 2026-12-06 "Like default design, only add name of
// guest"): the ride screens stay as they are; a ride for a guest shows
// "Ali Omar · Guest" (not editable); a normal ride shows nothing new.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/guest_booking/presentation/guest_name_line.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(GuestNames.instance.clearForTest);

  testWidgets('guest ride: name · Guest, plain text', (t) async {
    GuestNames.instance.remember('t1', 'Ali Omar');
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GuestNameLine(tripId: 't1')),
      ),
    );
    expect(find.text('Ali Omar · Guest'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('normal ride: nothing', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GuestNameLine(tripId: 't2')),
      ),
    );
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('appears when the trip read arrives later', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GuestNameLine(tripId: 't3')),
      ),
    );
    GuestNames.instance.readTrip({'tripId': 't3', 'guestName': 'Ali Omar'});
    await t.pump();
    expect(find.text('Ali Omar · Guest'), findsOneWidget);
  });

  for (final guest in [true, false]) {
    testWidgets('Ride details (searching, driver on the way, trip): '
        '${guest ? 'guest line' : 'unchanged'}', (t) async {
      if (guest) GuestNames.instance.remember('r1', 'Ali Omar');
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RideDetailsSheet(
              rideId: 'r1',
              pickupAddress: 'A',
              destinationAddress: 'B',
              rideType: 'Economy',
              price: 120,
              paymentMethod: 'Cash',
              notes: RideNotes.empty,
              onCancelTrip: () {},
            ),
          ),
        ),
      );
      expect(
        find.text('Ali Omar · Guest'),
        guest ? findsOneWidget : findsNothing,
      );
    });
  }
}
