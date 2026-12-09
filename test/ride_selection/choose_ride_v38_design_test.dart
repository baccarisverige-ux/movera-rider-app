// RIDER-CHOOSE-RIDE-V38: v38 sizes and design (Rules/plan/
// RIDER-CHOOSE-RIDE-V38-PLAN.md section 1), with today's sheet logic.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'real_fonts.dart';

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // TestFlight 92: the real fonts, so a name's width is the phone's.
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  v38OwnerLowAndSpinner();

  // CHOOSE-RIDE-REDESIGN R-5 (deliberate): 420 ms (was 300), an ease-out
  // cubic with no overshoot (was cubic-bezier(.22,.61,.36,1)).
  test('snap: 420 ms, ease-out cubic, never past 1', () {
    expect(selectRideSnapDuration, const Duration(milliseconds: 420));
    expect(selectRideSnapCurve, Curves.easeOutCubic);
    for (var t = 0.0; t <= 1.0; t += 0.01) {
      expect(selectRideSnapCurve.transform(t), lessThanOrEqualTo(1.0));
    }
  });

  for (final (name, size, top, bottom, full) in const [
    ('402x874', Size(402, 874), 62.0, 34.0, 704.0),
    ('320x568', Size(320, 568), 0.0, 0.0, 460.0),
  ]) {
    testWidgets('stops @ $name: LOW card bottom = footer top, FULL $full', (
      tester,
    ) async {
      await pumpV38(tester, size: size, top: top, bottom: bottom);
      expect(v38Sheet(tester).maxChildSize * size.height, closeTo(full, 0.5));
      await v38JumpTo(tester, 'low');
      final fit = v38LowFit(tester);
      // Owner: the LOW card fully shown, 12 pt above the footer line.
      expect(fit.cardBottom + 12, closeTo(fit.footerTop, 0.5));
      await v38Close(tester);
    });
  }

  // CHOOSE-RIDE-REDESIGN fix 5 (deliberate): rows x 1.12 (78 -> 87, the LOW
  // card 95 -> 104) move MIDDLE 448 -> 475 (+9 LOW card, +2 x 9 rows).
  testWidgets('MIDDLE is 475 at 402x874 (rows x 1.12; 22 pt handle row)', (
    tester,
  ) async {
    await pumpV38(tester);
    expect(v38Sheet(tester).snapSizes!.first * 874, closeTo(475, 0.5));
    await v38Close(tester);
  });

  // CHOOSE-RIDE-REDESIGN 4b + 2 (deliberate): the frame is black 3 pt (was
  // 2 px #3b8f5f) and the seats moved from the meta line to line 1.
  testWidgets('chosen card: inset 16, radius 12, 3 pt black, no shadow; '
      'texts and seats on line 1', (tester) async {
    await pumpV38(tester);
    final card = find.byKey(const ValueKey('select-ride-card-economy')).first;
    final rect = tester.getRect(card);
    expect(rect.left, 16);
    expect(rect.right, 402 - 16);
    final box =
        tester.widget<AnimatedContainer>(card).decoration! as BoxDecoration;
    expect(box.borderRadius, BorderRadius.circular(12));
    expect((box.border! as Border).top.color, const Color(0xFF000000));
    expect((box.border! as Border).top.width, 3);
    expect(box.boxShadow, isNull);
    final title = tester.widget<Text>(
      find.byKey(const ValueKey('select-ride-title-economy')).first,
    );
    // Owner 2026-12-09 (deliberate): 21 pt Bold (was 18 SemiBold).
    expect(title.style!.fontSize, 21);
    expect(title.style!.fontWeight, FontWeight.w700);
    final note = tester.widget<Text>(
      find.byKey(const ValueKey('select-ride-note-economy')).first,
    );
    expect(note.style!.fontSize, 14);
    expect(note.style!.color, const Color(0xFF6C6C70));
    // Line 1: name, blue person, seats, in this order.
    final meta = find.byKey(const ValueKey('select-ride-tile-comfort')).first;
    double x(String k) => tester
        .getRect(find.descendant(of: meta, matching: find.byKey(ValueKey(k))))
        .left;
    expect(
      x('select-ride-meta-person-comfort'),
      lessThan(x('select-ride-meta-seats-comfort')),
    );
    final person = tester.widget<Icon>(
      find.byKey(const ValueKey('select-ride-meta-person-comfort')),
    );
    expect(person.color, const Color(0xFF1A4FD6));
    expect(person.size, 15);
    // Tap target and the chosen card's semantics.
    expect(tester.getSize(card).height, greaterThanOrEqualTo(44));
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('select-ride-tile-economy')).first,
          )
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull(),
      isTrue,
    );
    await v38Close(tester);
  });

  testWidgets('a divider starts at the text column', (tester) async {
    await pumpV38(tester);
    await v38JumpTo(tester, 'full');
    final line = find.byKey(const ValueKey('select-ride-divider-xl'));
    expect(line, findsOneWidget);
    final title = find.byKey(const ValueKey('select-ride-title-xl'));
    expect(tester.getRect(line).left, tester.getRect(title).left);
    await v38Close(tester);
  });

  test('grey #6c6c70 on white is >= 4.5:1', () {
    final ratio = (1.05) / (_lum(const Color(0xFF6C6C70)) + 0.05);
    expect(ratio, greaterThanOrEqualTo(4.5));
  });

  test('pictures: by id, then image key, else the neutral car', () {
    const dir = 'assets/images/rides/v38';
    expect(RidePicture.v38AssetFor('comfort'), '$dir/car_comfort.webp');
    expect(
      RidePicture.v38AssetFor('premium_electric'),
      '$dir/car_premium.webp',
    );
    expect(RidePicture.extraFor('premium_electric', null), RideExtra.priority);
    expect(RidePicture.v38AssetFor('women_for_women'), '$dir/car_women.webp');
    expect(RidePicture.v38AssetFor('wheelchair'), '$dir/car_wheelchair.webp');
    expect(RidePicture.v38AssetFor('courier'), '$dir/car_courier.webp');
    expect(RidePicture.v38AssetFor('transport'), '$dir/car_transport.webp');
    expect(RidePicture.v38AssetFor('new_kind', 'xl'), '$dir/car_xl.webp');
    expect(
      RidePicture.v38AssetFor('new_kind', 'nope'),
      '$dir/car_economy.webp',
    );
  });
}

class _NoEtaQuotes implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async => RideQuote(
    id: 'q-$rideType',
    rideType: rideType,
    totalMinor: 25900,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    signedPayload: 'sig',
  );
}

void v38OwnerLowAndSpinner() {
  testWidgets('LOW card: the description shows, the badge row only at LOW '
      'is hidden', (tester) async {
    await pumpV38(tester);
    final low = find.byKey(const ValueKey('select-ride-low-row-drag'));
    await v38JumpTo(tester, 'full');
    // CHOOSE-RIDE-REDESIGN 4 (deliberate): the chosen ride's badge (was the
    // grey tag row).
    expect(
      find.byKey(const ValueKey('select-ride-badge-economy')),
      findsOneWidget,
    );
    await v38JumpTo(tester, 'low');
    expect(
      find.descendant(
        of: low,
        matching: find.byKey(const ValueKey('select-ride-note-economy')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: low,
        matching: find.byKey(const ValueKey('select-ride-badge-economy')),
      ),
      findsNothing,
    );
    await v38Close(tester);
  });

  // TestFlight 92 (owner): no time = the label only, never a lone "min"
  // or a circle with no number (deliberate update of the v38 rule).
  testWidgets('no ETA: the label "Finding time", never a lone "min"', (
    tester,
  ) async {
    await pumpV38(tester, quotes: _NoEtaQuotes());
    final label = find.byKey(const ValueKey('select-ride-no-time-comfort'));
    expect(label, findsOneWidget);
    expect(tester.widget<Text>(label).data, 'Finding time');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('select-ride-tile-comfort')),
        matching: find.text('min'),
      ),
      findsNothing,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await v38Close(tester);
  });
}
