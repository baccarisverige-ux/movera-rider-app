import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/long_ride_sheet.dart';
import 'package:movera_rider/features/driver_profile/application/driver_profile_data.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_profile_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';
import 'package:movera_rider/features/profile/presentation/contact_change.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/reservations/presentation/same_ride_booked_dialog.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:movera_rider/features/saved_places/application/quick_save.dart';
import 'package:movera_rider/features/saved_places/presentation/place_save_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../active_ride/long_ride_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'look_page.dart';

/// The approved look of the seven sheets (driver profile, cancelled, longer
/// ride, price, share trip, save address, change e-mail / phone).
Widget _low(Widget child) => Scaffold(
  backgroundColor: const Color(0xFF8A8A8A),
  body: Align(
    alignment: Alignment.bottomCenter,
    child: Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  ),
);

final _profile = DriverPublicProfile.fromJson(const {
  'driverId': 'drv_1',
  'firstName': 'Anders',
  'verified': true,
  'photoUrl': null,
  'languages': ['sv', 'en'],
  'city': 'Stockholm',
  'sinceMonth': '2026-11',
  'years': 2,
  'tripCount': 1200,
  'rating': 4.9,
  'compliments': [
    {'code': 'good_music', 'count': 3},
    {'code': 'clean_car', 'count': 2},
    {'code': 'friendly', 'count': 1},
  ],
  'milestones': [
    {'code': 'trips_1000'},
    {'code': 'top_rating'},
  ],
  'review': {'text': 'Calm and kind.', 'name': 'Eva', 'month': '2026-11'},
});

final _booked = Reservation(
  reservationId: 'trp_1',
  createdAt: DateTime.utc(2026, 11, 1),
  scheduledPickupAt: DateTime.utc(2026, 11, 5, 8),
  pickup: const ReservationPlace(label: 'Storgatan 1'),
  destination: const ReservationPlace(label: 'Centralstationen'),
  categoryId: 'economy',
  categoryName: 'Movera',
  categoryImage: '',
  price: 129,
  paymentMethod: 'cash',
  status: ReservationStatus.scheduled,
);

LongRideController _longRide() =>
    LongRideController(
      api: ApiClient(client: TripServer(), env: liveEnv),
      tripId: tripId,
    )..take(
      TripLongRide.fromWire(
        longRide(reasons: ['minutes', 'km'], agreed: 12300, max: 18500),
      ),
    );

final _pages =
    <
      String,
      ({Type sheet, Future<void> Function(WidgetTester, LookCase) open})
    >{
      'driver_profile': (
        sheet: DriverProfileSheet,
        open: (tester, c) =>
            pumpLook(tester, c, _low(DriverProfileSheet(profile: _profile))),
      ),
      'ride_cancelled': (
        sheet: RideCancelledSheet,
        open: (tester, c) => pumpLook(
          tester,
          c,
          _low(
            const RideCancelledSheet(
              route: 'Storgatan 1 → Centralstationen',
              fee: 'No fee',
            ),
          ),
        ),
      ),
      'long_ride': (
        sheet: LongRideSheet,
        open: (tester, c) => pumpLook(
          tester,
          c,
          _low(LongRideSheet(controller: _longRide(), onChoice: (_) {})),
        ),
      ),
      'long_ride_end': (
        sheet: LongRideSheet,
        open: (tester, c) async {
          await pumpLook(
            tester,
            c,
            _low(LongRideSheet(controller: _longRide(), onChoice: (_) {})),
          );
          final end = find.byKey(const ValueKey('long-ride-end'));
          await tester.ensureVisible(end);
          await tester.tap(end);
          await tester.pumpAndSettle();
        },
      ),
      'price': (
        sheet: PriceUpdatedDialog,
        open: (tester, c) => pumpLook(
          tester,
          c,
          const Scaffold(
            backgroundColor: Color(0xFF8A8A8A),
            body: PriceUpdatedDialog(
              categoryName: 'Movera',
              price: '129,00 kr',
              keyPrefix: 'x',
            ),
          ),
        ),
      ),
      'same_ride': (
        sheet: SameRideBookedDialog,
        open: (tester, c) => pumpLook(
          tester,
          c,
          Scaffold(
            backgroundColor: const Color(0xFF8A8A8A),
            body: SameRideBookedDialog(same: SameRideBookedException(_booked)),
          ),
        ),
      ),
      'share_trip': (
        sheet: ShareTripSheet,
        open: (tester, c) => pumpLook(
          tester,
          c,
          _low(
            ShareTripSheet(
              rideId: 't1',
              controller: SafetyController(
                session: SafetyStore(
                  local: PreferencesSafetyLocalDataSource(memoryOnly: true),
                ),
              ),
            ),
          ),
        ),
      ),
      'save_address': (sheet: PlaceSaveSheet, open: _place),
      'save_address_saved': (
        sheet: PlaceSaveSheet,
        open: (tester, c) async {
          await _place(tester, c);
          await tester.tap(find.byKey(const ValueKey('place-save-type-home')));
          await tester.pumpAndSettle();
        },
      ),
      'change_email': (
        sheet: ContactChangePage,
        open: (tester, c) => pumpLook(
          tester,
          c,
          ContactChangePage(kind: ContactKind.email, post: (_, _) async => {}),
        ),
      ),
      'change_phone_code': (
        sheet: ContactChangePage,
        open: (tester, c) async {
          await pumpLook(
            tester,
            c,
            ContactChangePage(
              kind: ContactKind.phone,
              post: (_, _) async => {'sessionId': 's1'},
            ),
          );
          await tester.enterText(
            find.byKey(const ValueKey('contact-value')),
            '+46 70 000 00 00',
          );
          await tester.tap(find.byKey(const ValueKey('contact-submit')));
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
        },
      ),
    };

Future<void> _place(WidgetTester tester, LookCase c) => pumpLook(
  tester,
  c,
  Scaffold(
    backgroundColor: const Color(0xFF8A8A8A),
    body: PlaceSaveSheet(
      address: 'Storgatan 1, Stockholm',
      idle: const Duration(minutes: 5),
      quickSave: PlaceQuickSave(supported: () => true),
      categories: () => const [
        (id: 'economy', name: 'Movera'),
        (id: 'comfort', name: 'Comfort'),
      ],
    ),
  ),
);

/// The visible sheet's own height.
double _height(WidgetTester tester, String page) {
  final finder = switch (page) {
    'save_address' || 'save_address_saved' => find.descendant(
      of: find.byKey(const ValueKey('place-save-sheet')),
      matching: find.byType(Material),
    ),
    'price' || 'same_ride' => find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Material),
    ),
    _ => find.byType(_pages[page]!.sheet),
  };
  return tester.getSize(finder.first).height;
}

/// The heights before the new look: they stay.
const _heights = <String, double>{
  'driver_profile en': 728,
  'driver_profile sv': 728,
  'driver_profile fr': 778,
  'driver_profile 320': 804.1,
  'ride_cancelled en': 291,
  'ride_cancelled sv': 291,
  'ride_cancelled fr': 291,
  'ride_cancelled 320': 291,
  'long_ride en': 415.3,
  'long_ride sv': 415.3,
  'long_ride fr': 433.3,
  'long_ride 320': 455.3,
  'long_ride_end en': 276,
  'long_ride_end sv': 276,
  'long_ride_end fr': 276,
  'long_ride_end 320': 276,
  'price en': 204,
  'price sv': 204,
  'price fr': 204,
  'price 320': 230,
  'same_ride en': 274,
  'same_ride sv': 256,
  'same_ride fr': 297,
  'same_ride 320': 297,
  'share_trip en': 318,
  'share_trip sv': 338,
  'share_trip fr': 338,
  'share_trip 320': 338,
  'save_address en': 208,
  'save_address sv': 208,
  'save_address fr': 208,
  'save_address 320': 208,
  'save_address_saved en': 191,
  'save_address_saved sv': 191,
  'save_address_saved fr': 191,
  'save_address_saved 320': 191,
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: page, value: (sheet: _, :open)) in _pages.entries) {
    for (final c in lookCases) {
      testWidgets('picture: $page, ${c.name}', (tester) async {
        await open(tester, c);
        expect(tester.takeException(), isNull);
        final height = _heights['$page ${c.name}'];
        if (height != null) {
          expect(
            _height(tester, page),
            moreOrLessEquals(height, epsilon: .6),
            reason: 'the sheet keeps its size',
          );
        }
        await expectLater(
          find.byKey(lookShot),
          matchesGoldenFile('goldens/sheet_${page}_${c.name}.png'),
        );
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('no blue at the iPhone top over a map', (tester) async {
    for (final page in ['driver_profile', 'ride_cancelled', 'share_trip']) {
      await _pages[page]!.open(tester, lookCases.first);
      expect((await topColors(tester)).toSet(), {const Color(0xFF8A8A8A)});
    }
  });

  testWidgets('Change e-mail: the blue goes up to the iPhone edge', (
    tester,
  ) async {
    await _pages['change_email']!.open(tester, lookCases.first);
    final [edge, _, below] = await topColors(tester);
    expect(edge, RiderLook.sky);
    expect(below.b, greaterThan(below.r), reason: '$below');
  });
}
