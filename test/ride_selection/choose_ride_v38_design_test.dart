// RIDER-CHOOSE-RIDE-V38: v38 sizes and design (Rules/plan/
// RIDER-CHOOSE-RIDE-V38-PLAN.md section 1), with today's sheet logic.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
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
  // Plan job 11 (owner 2026-12-22): 340 ms, a spring from the finger's
  // speed (job11_sheet_spring_test.dart); the curve is the list's scroll.
  // New rider design (owner 2027-01-02): 560 ms, as in his film category.mp4.
  test('snap: 560 ms, ease-out cubic for the list, never past 1', () {
    expect(selectRideSnapDuration, const Duration(milliseconds: 560));
    expect(selectRideSnapCurve, Curves.easeOutCubic);
    for (var t = 0.0; t <= 1.0; t += 0.01) {
      expect(selectRideSnapCurve.transform(t), lessThanOrEqualTo(1.0));
    }
  });

  // Exact-v2 mockup (owner after TestFlight 92): fully up, the sheet's top
  // is 4 pt above the safe area's top: H - top + 4, capped at the screen
  // (was 704 and 460, H - top - 108).
  for (final (name, size, top, bottom, full) in const [
    // New rider design (owner 2027-01-02): under the top box, 62 under the safe
    // area's top.
    ('402x874', Size(402, 874), 62.0, 34.0, 750.0),
    ('320x568', Size(320, 568), 0.0, 0.0, 506.0),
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
      // Owner 2026-12-23 (decision 197): on the payment line, 8 lower.
      expect(fit.cardBottom, closeTo(v38FrameLine(tester), 0.5));
      // New rider design (owner 2027-01-02): that is the footer's top.
      expect(fit.cardBottom, closeTo(fit.footerTop, 0.5));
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
  // Owner 2026-12-10: the badge shows at FULL only, so the LOW card is 86
  // again (was 112).
  // Owner final-set-v2.png: the LOW card has 3.3 pt more at its foot (89.3,
  // was 86) and MIDDLE is LOW + 2 x 101 + 25 = LOW + 227 (was + 205).
  // Owner 2026-12-10 (sheet top D): the fixed header is 42 (16 handle row
  // + 26 title block, no line) and the list 10 under it (was 61 and 18).
  // Owner 2026-12-23 (decision 197): LOW is 8 lower, MIDDLE stays.
  // New rider design (owner 2027-01-02), 07-category.png and 08-category-middle.png:
  // LOW = 15 handle row + 9 + the whole card (124 with its badge) + the footer
  // (143 + the safe area); MIDDLE is 189 higher.
  testWidgets('MIDDLE is LOW + 189 at 402x874 (15 pt fixed header; 124 pt '
      'LOW card, all its lines)', (tester) async {
    await pumpV38(tester);
    await v38JumpTo(tester, 'low');
    final low = v38Sheet(tester).minChildSize * 874;
    // Owner (final): the chosen row in the list is the LOW card.
    final lowCard = tester.getRect(v38ListTile('economy')).height;
    expect(lowCard, closeTo(124, 0.5), reason: 'description and badge');
    // Owner 2026-12-10 (handle-only top): 13 pt handle row, no title
    // block, the list 10 under it.
    expect(low, closeTo(15 + 0 + 9 + lowCard + 143 + 34, 0.5));
    expect(v38Sheet(tester).snapSizes!.first * 874, closeTo(low + 189, 0.5));
    // Exact-v2: 561 (was 475). Owner after TestFlight 92: 564 (was 561).
    // Owner 2026-12-10 (no badge at LOW): 538 (was 564).
    // Owner final-set-v2.png: 336.3 + 227 = 563.3 (was 538).
    // Owner 2026-12-10 (sheet top D): 309.3 + 227 = 536.3 (was 563.3).
    // Owner 2026-12-10 (handle-only top): 280.3 + 227 = 507.3.
    expect(v38Sheet(tester).snapSizes!.first * 874, closeTo(514, 0.5));
    await v38Close(tester);
  });

  // CHOOSE-RIDE-REDESIGN 4b + 2 (deliberate): the frame is black 3 pt (was
  // 2 px #3b8f5f) and the seats moved from the meta line to line 1.
  // Exact-v2 mockup (owner after TestFlight 92): inset 17 (was 16), radius
  // 13 (was 12), frame 2.6 pt (was 3).
  // New rider design (owner 2027-01-02): inset 12, radius 16.5, 3 pt pure black.
  testWidgets('chosen card: inset 12, radius 16.5, 3 pt black, no shadow; '
      'texts and seats on line 1', (tester) async {
    await pumpV38(tester);
    final card = find.byKey(const ValueKey('select-ride-card-economy')).first;
    final rect = tester.getRect(card);
    expect(rect.left, 12);
    expect(rect.right, 402 - 12);
    final box =
        tester.widget<AnimatedContainer>(card).decoration! as BoxDecoration;
    expect(box.borderRadius, BorderRadius.circular(16.5));
    // Rider look, clean (owner 2026-12-24): black, 2 pt, no shadow.
    expect((box.border! as Border).top.color, Colors.black);
    expect((box.border! as Border).top.width, 3);
    expect(box.boxShadow, isNull);
    final title = tester.widget<Text>(
      find.byKey(const ValueKey('select-ride-title-economy')).first,
    );
    // Owner 2026-12-09 (deliberate): 21 pt Bold (was 18 SemiBold).
    // Exact-v2 mockup (owner after TestFlight 92): 18 pt Medium (was 21
    // Bold).
    // Owner 2026-12-10: 18.3 Medium, cap height 13.3 (was 18).
    // Owner final-set-v2.png: 19 Medium (was 18.3).
    // Owner 2026-12-10 (size options): 16 Medium (was 19).
    expect(title.style!.fontSize, 18);
    expect(title.style!.fontWeight, FontWeight.w600);
    final note = tester.widget<Text>(
      find.byKey(const ValueKey('select-ride-note-economy')).first,
    );
    expect(note.style!.fontSize, 14.3);
    expect(note.style!.color, const Color(0xFF5B6068));
    // Line 1: name, blue person, seats, in this order.
    final meta = find.byKey(const ValueKey('select-ride-tile-comfort')).first;
    double x(String k) => tester
        .getRect(find.descendant(of: meta, matching: find.byKey(ValueKey(k))))
        .left;
    expect(
      x('select-ride-meta-person-comfort'),
      lessThan(x('select-ride-meta-seats-comfort')),
    );
    final person = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('select-ride-meta-person-comfort')),
    );
    expect(person.painter, isNotNull);
    // Exact-v2 mockup (owner after TestFlight 92): was 15.
    // Owner 2026-12-10: the icon's ink as tall as the 16 pt name's
    // x-height (Roboto 1082/2048; the person's ink is 342/512 of the size).
    expect(person.size.width, closeTo(18 * (1082 / 2048) / (342 / 512), 0.01));
    final seatsText = tester.widget<Text>(
      find.descendant(
        of: meta,
        matching: find.byKey(const ValueKey('select-ride-meta-seats-comfort')),
      ),
    );
    // The number's digits 85% of the icon's ink (Roboto cap 1456/2048).
    expect(
      seatsText.style!.fontSize,
      closeTo(0.85 * 18 * (1082 / 2048) / (1456 / 2048), 0.01),
    );
    expect(seatsText.style!.fontFamily, contains('Inter'));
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
  // New rider design (owner 2027-01-02): a line at the foot of a car that another one
  // follows, none over or under the chosen one; the texts from x 112.
  testWidgets('lines between the rows; the text column starts at 112', (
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
      findsWidgets,
    );
    expect(
      find.byKey(const ValueKey('select-ride-divider-economy')),
      findsNothing,
      reason: 'the chosen one',
    );
    final title = find.byKey(const ValueKey('select-ride-title-xl'));
    expect(tester.getRect(title).left, closeTo(112, 0.5));
    await v38Close(tester);
  });

  test('the grey on white and on the grey card is >= 4.5:1', () {
    for (final ground in [Colors.white, RiderLook.card]) {
      final ratio = (_lum(ground) + 0.05) / (_lum(RiderLook.muted) + 0.05);
      expect(ratio, greaterThanOrEqualTo(4.5));
    }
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
  // Exact-v2 mockup (owner after TestFlight 92): the LOW card shows the
  // edge badge (was hidden) and hides the chosen ride's description (was
  // shown); the description grows in towards FULL.
  // Owner after TestFlight 92: the badge is the frame's last line (was on
  // the frame's edge). Owner 2026-12-10: it shows at FULL only, so the LOW
  // card has no badge line either (was shown at LOW).
  // New rider design (owner 2027-01-02), 07-category.png: the chosen ride shows both
  // at every stop.
  testWidgets('LOW card: the description and the badge line, as at FULL', (
    tester,
  ) async {
    await pumpV38(tester);
    // Owner (final): the chosen ride at LOW is its own row in the list (no
    // LOW card over it).
    final low = v38ListTile('economy');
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
    expect(tester.getSize(lowNote).height, 20, reason: 'description');
    final badgeReveal = find.descendant(
      of: low,
      matching: find.byKey(const ValueKey('select-ride-badge-reveal-economy')),
    );
    expect(badgeReveal, findsOneWidget);
    expect(tester.getSize(badgeReveal).height, 22, reason: 'badge at LOW');
    expect(
      tester
          .getSize(
            find.descendant(
              of: low,
              matching: find.byKey(const ValueKey('select-ride-card-economy')),
            ),
          )
          .height,
      closeTo(124, 0.5),
    );
    await v38Close(tester);
  });

  // TestFlight 92 (owner): no time = the label only, never a lone "min"
  // or a circle with no number (deliberate update of the v38 rule).
  // Owner 2026-12-10 (approved top-bar-grey-full-screen.png): no time =
  // the turning circle, then "min"; no "Finding time" / "Busy" word on the
  // row (screen readers still hear "Finding time"). Was the label only.
  testWidgets('no ETA: the turning circle and "min", no label word', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpV38(tester, quotes: _NoEtaQuotes());
    final row = find.byKey(const ValueKey('select-ride-no-time-comfort'));
    expect(row, findsOneWidget);
    final spinner = find.byKey(
      const ValueKey('select-ride-no-time-spinner-comfort'),
    );
    expect(find.descendant(of: row, matching: spinner), findsOneWidget);
    expect(tester.getSize(spinner), const Size(11, 11));
    final min = find.descendant(of: row, matching: find.text('min'));
    expect(min, findsOneWidget);
    expect(
      tester.getRect(spinner).right,
      lessThanOrEqualTo(tester.getRect(min).left),
      reason: 'the circle first',
    );
    final tile = find.byKey(const ValueKey('select-ride-tile-comfort'));
    for (final word in ['Finding time', 'Busy']) {
      expect(
        find.descendant(of: tile, matching: find.text(word)),
        findsNothing,
      );
    }
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('select-ride-no-time-label-comfort')),
          )
          .label,
      contains('Finding time'),
    );
    semantics.dispose();
    await v38Close(tester);
  });
}
