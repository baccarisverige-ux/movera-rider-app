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

  // Exact-v2 mockup (owner after TestFlight 92): fully up, the sheet's top
  // is 4 pt above the safe area's top: H - top + 4, capped at the screen
  // (was 704 and 460, H - top - 108).
  for (final (name, size, top, bottom, full) in const [
    ('402x874', Size(402, 874), 62.0, 34.0, 816.0),
    ('320x568', Size(320, 568), 0.0, 0.0, 568.0),
  ]) {
    testWidgets('stops @ $name: LOW card bottom = pay row top, FULL $full', (
      tester,
    ) async {
      await pumpV38(tester, size: size, top: top, bottom: bottom);
      expect(v38Sheet(tester).maxChildSize * size.height, closeTo(full, 0.5));
      expect(
        full,
        math.min(size.height, size.height - top - selectRideFullTopGap),
      );
      await v38JumpTo(tester, 'low');
      final fit = v38LowFit(tester);
      // Owner: the LOW card fully shown, 15 pt above the footer line.
      // Exact-v2 mockup (owner after TestFlight 92): was 12.
      // Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line):
      // the frame sits on the pay row, 8 under the footer's (now clear) top
      // (was 15 above it).
      final payTop = tester
          .getRect(find.byKey(const ValueKey('select-ride-payment')))
          .top;
      expect(fit.cardBottom, closeTo(payTop, 0.5));
      expect(fit.cardBottom, closeTo(fit.footerTop + 8, 0.5));
      await v38Close(tester);
    });
  }

  // CHOOSE-RIDE-REDESIGN fix 5 (deliberate): rows x 1.12 (78 -> 87, the LOW
  // card 95 -> 104) move MIDDLE 448 -> 475 (+9 LOW card, +2 x 9 rows).
  // Exact-v2 mockup (owner after TestFlight 92): MIDDLE = LOW + two rows
  // with their descriptions (+205); LOW = the 61 pt fixed header (22 handle
  // row + 39 title block), the list's 18, the LOW card, 15 and the footer
  // (142 + the safe area). Was 475.
  // Owner after TestFlight 92: the LOW card sits on the pay row (- 8, was
  // + 15) and carries Movera's RECOMMENDED line (86 + 26 = 112, was 86).
  testWidgets('MIDDLE is LOW + 205 at 402x874 (61 pt fixed header; 112 pt '
      'LOW card with its badge line)', (tester) async {
    await pumpV38(tester);
    await v38JumpTo(tester, 'low');
    final low = v38Sheet(tester).minChildSize * 874;
    final lowCard = tester
        .getRect(find.byKey(const ValueKey('select-ride-low-row-drag')))
        .height;
    expect(
      lowCard,
      closeTo(86 + 26, 0.5),
      reason: 'LOW card, no description, the badge line',
    );
    expect(low, closeTo(22 + 39 + 18 + lowCard - 8 + 142 + 34, 0.5));
    expect(v38Sheet(tester).snapSizes!.first * 874, closeTo(low + 205, 0.5));
    // Exact-v2: 561 (was 475). Owner after TestFlight 92: 564 (was 561).
    expect(v38Sheet(tester).snapSizes!.first * 874, closeTo(564, 0.5));
    await v38Close(tester);
  });

  // CHOOSE-RIDE-REDESIGN 4b + 2 (deliberate): the frame is black 3 pt (was
  // 2 px #3b8f5f) and the seats moved from the meta line to line 1.
  // Exact-v2 mockup (owner after TestFlight 92): inset 17 (was 16), radius
  // 13 (was 12), frame 2.6 pt (was 3).
  testWidgets('chosen card: inset 17, radius 13, 2.6 pt black, no shadow; '
      'texts and seats on line 1', (tester) async {
    await pumpV38(tester);
    final card = find.byKey(const ValueKey('select-ride-card-economy')).first;
    final rect = tester.getRect(card);
    expect(rect.left, 17);
    expect(rect.right, 402 - 17);
    final box =
        tester.widget<AnimatedContainer>(card).decoration! as BoxDecoration;
    expect(box.borderRadius, BorderRadius.circular(13));
    expect((box.border! as Border).top.color, const Color(0xFF000000));
    expect((box.border! as Border).top.width, 2.6);
    expect(box.boxShadow, isNull);
    final title = tester.widget<Text>(
      find.byKey(const ValueKey('select-ride-title-economy')).first,
    );
    // Owner 2026-12-09 (deliberate): 21 pt Bold (was 18 SemiBold).
    // Exact-v2 mockup (owner after TestFlight 92): 18 pt Medium (was 21
    // Bold).
    expect(title.style!.fontSize, 18);
    expect(title.style!.fontWeight, FontWeight.w500);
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
    // Exact-v2 mockup (owner after TestFlight 92): was 15.
    expect(person.size, 13);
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

  // Exact-v2 mockup (owner after TestFlight 92): no lines between the rows
  // (a divider used to start at the text column); the text column starts
  // at x 104 (inset 17 + 10 + the 65 pt picture + 12).
  testWidgets('no dividers between rows; the text column starts at 104', (
    tester,
  ) async {
    await pumpV38(tester);
    await v38JumpTo(tester, 'full');
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key! as ValueKey).value}'.startsWith('select-ride-divider-'),
      ),
      findsNothing,
    );
    final title = find.byKey(const ValueKey('select-ride-title-xl'));
    expect(tester.getRect(title).left, closeTo(104, 0.5));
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
    // NEW-CATEGORIES (v36): Premium Electric's black lightning sign.
    expect(RidePicture.extraFor('premium_electric', null), RideExtra.bolt);
    // COMBINED-TEST (mockup v36): the Movera car for every new row.
    expect(
      RidePicture.v38AssetFor('women_for_women'),
      '$dir/car_women_movera.webp',
    );
    expect(RidePicture.v38AssetFor('wheelchair'), '$dir/car_economy.webp');
    expect(RidePicture.v38AssetFor('courier'), '$dir/car_economy.webp');
    expect(RidePicture.v38AssetFor('transport'), '$dir/car_economy.webp');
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
  // Exact-v2 mockup (owner after TestFlight 92): the LOW card shows the
  // edge badge (was hidden) and hides the chosen ride's description (was
  // shown); the description grows in towards FULL.
  // Owner after TestFlight 92: the badge is the frame's last line (was on
  // the frame's edge).
  testWidgets('LOW card: the badge line shows, the description is hidden', (
    tester,
  ) async {
    await pumpV38(tester);
    final low = find.byKey(const ValueKey('select-ride-low-row-drag'));
    await v38JumpTo(tester, 'full');
    // CHOOSE-RIDE-REDESIGN 4 (deliberate): the chosen ride's badge (was the
    // grey tag row).
    expect(
      find.byKey(const ValueKey('select-ride-badge-economy')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('select-ride-note-economy')).first)
          .height,
      greaterThan(0),
      reason: 'description at FULL',
    );
    await v38JumpTo(tester, 'low');
    final lowNote = find.descendant(
      of: low,
      matching: find.byKey(const ValueKey('select-ride-note-reveal-economy')),
    );
    expect(lowNote, findsOneWidget);
    expect(tester.getSize(lowNote).height, 0, reason: 'no description');
    final badge = find.descendant(
      of: low,
      matching: find.byKey(const ValueKey('select-ride-badge-economy')),
    );
    expect(badge, findsOneWidget);
    final card = tester.getRect(
      find.descendant(
        of: low,
        matching: find.byKey(const ValueKey('select-ride-card-economy')),
      ),
    );
    final b = tester.getRect(badge);
    final line2 = tester.getRect(
      find.descendant(
        of: low,
        matching: find.byKey(const ValueKey('select-ride-meta-economy')),
      ),
    );
    expect(b.top, greaterThanOrEqualTo(line2.bottom - 0.5));
    expect(b.bottom, lessThanOrEqualTo(card.bottom));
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
