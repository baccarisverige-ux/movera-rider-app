// CHOOSE-RIDE-REDESIGN R-4 (Rules/plan/JOB1-STEPS-S1.md, R-4; plan
// CHOOSE-RIDE-REDESIGN-PLAN.md points 1-8): rows, cars, frame, top bar,
// pay row, buttons, title. Badge placement waits for R-3a (not here).
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_badge.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_price_roll.dart';
import 'package:movera_rider/features/ride_selection/presentation/top_bar_address.dart';
import 'package:movera_rider/features/ride_selection/presentation/top_bar_metro.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/shared/widgets/slot_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'real_fonts.dart';

/// Quotes with no pickup minutes (no time on the row), or busy.
class _NoTimeQuotes implements QuoteRepository {
  _NoTimeQuotes({this.busy = false});

  final bool busy;
  final CatalogQuoteRepository _inner = CatalogQuoteRepository();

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
  }) async {
    final q = await _inner.quote(
      rideType: rideType,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      pickupPoint: pickupPoint,
      destinationPoint: destinationPoint,
    );
    return RideQuote(
      id: q.id,
      rideType: q.rideType,
      totalMinor: q.totalMinor,
      currency: q.currency,
      expiresAt: q.expiresAt,
      baseMinor: q.baseMinor,
      signedPayload: q.signedPayload,
      tripSeconds: q.tripSeconds,
      availability: busy ? QuoteAvailability.busy : null,
    );
  }
}

String _text(WidgetTester tester, Finder finder) {
  final widget = tester.widget(finder);
  if (widget is Text) return widget.data ?? widget.textSpan!.toPlainText();
  if (widget is RichText) return widget.text.toPlainText();
  throw StateError('not a text: $widget');
}

String _rich(WidgetTester tester, String key) => tester
    .widget<RichText>(
      find
          .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(RichText),
          )
          .first,
    )
    .text
    .toPlainText();

/// The ride ids in list order, from their tile keys.
List<String> _tiles(WidgetTester tester) {
  final list = find.byKey(const ValueKey('select-ride-list'));
  final out = <String>[];
  for (final w in tester.widgetList(
    find.descendant(
      of: list,
      matching: find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('select-ride-tile-'),
      ),
    ),
  )) {
    out.add(
      (w.key! as ValueKey<String>).value.substring('select-ride-tile-'.length),
    );
  }
  return out;
}

BoxDecoration _cardDecoration(WidgetTester tester, String id) =>
    tester
            .widget<AnimatedContainer>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('select-ride-list')),
                    matching: find.byKey(ValueKey('select-ride-card-$id')),
                  )
                  .first,
            )
            .decoration!
        as BoxDecoration;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // TestFlight 92: the real fonts, so a name's width is the phone's.
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => SlotMotion.enabled = false);

  group('top bar (point 1)', () {
    testWidgets('top_bar_no_icon_grey_test', (tester) async {
      await pumpV38(tester);
      final bar = find.byKey(const ValueKey('select-ride-top-bar'));
      expect(
        find.descendant(of: bar, matching: find.byIcon(Icons.search_rounded)),
        findsNothing,
      );
      final field = tester.widget<Container>(
        find.byKey(const ValueKey('select-ride-top-bar-field')),
      );
      final colour = (field.decoration! as BoxDecoration).color!;
      // Light grey, not white, not a colour.
      expect(colour.r, closeTo(colour.g, 0.02));
      expect(colour.g, closeTo(colour.b, 0.03));
      expect(colour.r, inInclusiveRange(0.9, 0.97));
      // The "+" and the back arrow stay (fix 6).
      expect(
        find.descendant(
          of: bar,
          matching: find.byKey(const ValueKey('select-ride-add-stop')),
        ),
        findsNothing, // no onAddStop in the harness: hidden as today
      );
      expect(
        find.descendant(
          of: bar,
          matching: find.byIcon(Icons.arrow_back_rounded),
        ),
        findsOneWidget,
      );
      await v38Close(tester);
    });

    test('top_bar_address_no_postcode_test', () {
      expect(
        formatTopBarAddress('Södra Förstadsgatan 12, 211 34 Malmö, Sverige'),
        'Södra Förstadsgatan 12, Malmö, Sverige',
      );
      expect(
        formatTopBarAddress('Södra Förstadsgatan 12, 21134 Malmö'),
        'Södra Förstadsgatan 12, Malmö',
      );
      expect(
        formatTopBarAddress('12 Rue de Rivoli, 75001 Paris, France'),
        '12 Rue de Rivoli, Paris, France',
      );
      expect(
        formatTopBarAddress('Avenue Habib Bourguiba 5, Tunis 1000, Tunisie'),
        'Avenue Habib Bourguiba 5, Tunis, Tunisie',
      );
      expect(
        formatTopBarAddress('Genetaleden 9, 211 34, Malmö'),
        'Genetaleden 9, Malmö',
      );
      // The street number is never taken for a postcode.
      expect(formatTopBarAddress('Genetaleden 9'), 'Genetaleden 9');
      expect(formatTopBarAddress('  '), '');
    });

    testWidgets('top_bar_metro_slide_test', (tester) async {
      SlotMotion.enabled = true;
      Future<void> pumpMetro({bool reduce = false}) => tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: const Center(
              child: TopBarMetro(faces: [Text('Pickup A'), Text('Drop-off B')]),
            ),
          ),
        ),
      );
      // Owner (bffc319, "slow and soft"): the faces move by pixels
      // (Transform.translate, 8 pt), no longer by a FractionalTranslation.
      double dy(int face) => tester
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byKey(ValueKey('top-bar-metro-face-$face')),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .getTranslation()
          .y;
      double opacity(int face) => tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.byKey(ValueKey('top-bar-metro-face-$face')),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      // Owner (after TestFlight 92, "calm and nice"): hold 4.5 s (was 1.6),
      // slide 600 ms ease-in-out with a fade (was 350 ms, no fade), half
      // cycle 5.1 s (was 1.95).
      // Owner (bffc319, "slow and soft"): 6 s per side (was 4.5), a 900 ms
      // change (was 600) on easeInOutCubic over 8 pt (was the whole line),
      // the fades overlapping (out over 0..0.6, in over 0.4..1); half cycle
      // 6.9 s (was 5.1).
      const travel = 8.0;
      await pumpMetro();
      expect(dy(0), 0);
      expect(opacity(0), 1);
      expect(dy(1), travel);
      expect(opacity(1), 0);
      // Still after 5.9 s.
      await tester.pump(const Duration(milliseconds: 5900));
      expect(dy(0), 0);
      expect(opacity(0), 1);
      // Half way through the change at 6.45 s (450 of 900 ms).
      await tester.pump(const Duration(milliseconds: 550));
      final e = Curves.easeInOutCubic.transform(0.5);
      expect(dy(0), closeTo(-travel * e, 0.001));
      expect(dy(1), closeTo(travel * (1 - e), 0.001));
      expect(opacity(0), closeTo(1 - 0.5 / 0.6, 0.001));
      expect(opacity(1), closeTo((0.5 - 0.4) / 0.6, 0.001));
      // The drop-off at 6.9 s.
      await tester.pump(const Duration(milliseconds: 450));
      expect(dy(1), closeTo(0, 0.001));
      expect(opacity(1), closeTo(1, 0.001));
      expect(opacity(0), closeTo(0, 0.001));
      // Back to the pickup after the full cycle.
      await tester.pump(const Duration(milliseconds: 6900));
      expect(dy(0), closeTo(0, 0.001));
      expect(opacity(0), closeTo(1, 0.001));
      expect(TopBarMetro.hold, const Duration(milliseconds: 6000));
      expect(TopBarMetro.slide, const Duration(milliseconds: 900));
      expect(TopBarMetro.cycleHalf, const Duration(milliseconds: 6900));
      expect(TopBarMetro.travel, travel);
      // Reduce motion: no slide, a linear 300 ms cross-fade.
      await pumpMetro(reduce: true);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpMetro(reduce: true);
      await tester.pump(const Duration(milliseconds: 6150));
      final metro = find.byType(TopBarMetro);
      expect(
        find.descendant(
          of: metro,
          matching: find.byType(FractionalTranslation),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: metro, matching: find.byType(Opacity)),
        findsNWidgets(2),
      );
      expect(dy(0), 0);
      expect(dy(1), 0);
      expect(opacity(0), closeTo(0.5, 0.001));
      expect(opacity(1), closeTo(0.5, 0.001));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('top_bar_time_equals_selected_row_time_test', (tester) async {
      final selection = await pumpV38(tester);
      for (final id in _tiles(tester).take(3)) {
        await tester.tap(
          find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(ValueKey('select-ride-tile-$id')),
              )
              .first,
        );
        await v38Frames(tester, 6);
        expect(selection.selectedRideId, id);
        final row = _text(
          tester,
          find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(ValueKey('select-ride-minutes-$id')),
              )
              .first,
        );
        final minutes = RegExp(r'(\d+) min$').firstMatch(row)!.group(1);
        final bar = _rich(tester, 'select-ride-top-bar-pickup-line');
        expect(bar, 'Pickup · in $minutes min');
        expect(
          _rich(tester, 'select-ride-top-bar-dropoff-line'),
          startsWith('Drop-off · arrive in '),
        );
      }
      await v38Close(tester);
    });

    testWidgets('top_bar_no_time_shows_label_only_test', (tester) async {
      // Owner 2026-12-09: no time inside the row = no time in the top bar.
      await pumpV38(tester, quotes: _NoTimeQuotes());
      expect(_rich(tester, 'select-ride-top-bar-pickup-line'), 'Pickup');
      expect(_rich(tester, 'select-ride-top-bar-dropoff-line'), 'Drop-off');
      await v38Close(tester);
    });

    testWidgets('top_bar_measured_height_feeds_camera_test', (tester) async {
      SlotMotion.enabled = true;
      await pumpV38(tester, settle: false);
      await v38Frames(tester, 20);
      final bar = find.byKey(const ValueKey('select-ride-top-bar'));
      // The bar sits in the height probe the camera fit reads (fix 6).
      expect(
        find.ancestor(
          of: bar,
          matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_BarHeightProbe',
          ),
        ),
        findsOneWidget,
      );
      // The metro slide never changes the measured height.
      final heights = <double>{};
      for (var i = 0; i < 40; i++) {
        heights.add(tester.getSize(bar).height);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(heights, hasLength(1));
      SlotMotion.enabled = false;
      await v38Close(tester);
    });
  });

  group('rows (points 2, 3, 4b, 8)', () {
    testWidgets('row_height_112_percent_test', (tester) async {
      await pumpV38(tester);
      await v38JumpTo(tester, 'full');
      final ids = _tiles(tester);
      // A plain (not selected) row: was 12 + 63 + 12 = 87 high with the
      // 2 pt border inside; x 1.12 (78 -> 87.4, rounded 87) adds 9 pt to
      // its paddings, 4.5 each.
      // Exact-v2 mockup (owner after TestFlight 92): 15 above and 17 under
      // the texts, the 2.6 pt (transparent) frame inside (was 16.5 each,
      // 3 pt frame); rows with a description about 101 apart.
      final plain = ids[1];
      final card = find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(ValueKey('select-ride-card-$plain')),
          )
          .first;
      final padding =
          tester.widget<AnimatedContainer>(card).padding! as EdgeInsets;
      expect(padding.top + 2.6, closeTo(15, 0.01));
      expect(padding.bottom + 2.6, closeTo(17, 0.01));
      // Two plain rows in the same group, top to top.
      final next = find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(ValueKey('select-ride-card-${ids[2]}')),
          )
          .first;
      expect(
        tester.getRect(next).top - tester.getRect(card).top,
        closeTo(101, 2),
      );
      await v38Close(tester);
    });

    testWidgets('row_line2_clock_and_minutes_test', (tester) async {
      await pumpV38(tester);
      final id = _tiles(tester).first;
      final list = find.byKey(const ValueKey('select-ride-list'));
      String line(String key) => _text(
        tester,
        find.descendant(of: list, matching: find.byKey(ValueKey(key))).first,
      );
      final clock = line('select-ride-arrival-$id');
      final minutes = line('select-ride-minutes-$id');
      expect('$clock$minutes', matches(RegExp(r'^\d{2}:\d{2} · 8 min$')));
      // Both on one line, the clock first.
      final a = tester.getRect(
        find
            .descendant(
              of: list,
              matching: find.byKey(ValueKey('select-ride-arrival-$id')),
            )
            .first,
      );
      final m = tester.getRect(
        find
            .descendant(
              of: list,
              matching: find.byKey(ValueKey('select-ride-minutes-$id')),
            )
            .first,
      );
      expect(a.center.dy, closeTo(m.center.dy, 0.5));
      expect(a.right, lessThanOrEqualTo(m.left + 0.5));
      await v38Close(tester);
    });

    testWidgets('row_no_time_circle_only_test', (tester) async {
      await pumpV38(tester, quotes: _NoTimeQuotes());
      final id = _tiles(tester).first;
      expect(find.byKey(ValueKey('select-ride-no-time-$id')), findsWidgets);
      expect(find.byKey(ValueKey('select-ride-minutes-$id')), findsNothing);
      await v38Close(tester);
    });

    testWidgets('seat_number_black_test', (tester) async {
      await pumpV38(tester);
      final id = _tiles(tester).first;
      final seats = find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(ValueKey('select-ride-meta-seats-$id')),
          )
          .first;
      expect(tester.widget<Text>(seats).style!.color, const Color(0xFF000000));
      final icon = tester.widget<Icon>(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-meta-person-$id')),
            )
            .first,
      );
      expect(icon.color, const Color(0xFF1A4FD6));
      // Line 1: the seats sit beside the name, not on the time line.
      final title = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-title-$id')),
            )
            .first,
      );
      final seat = tester.getRect(seats);
      expect(seat.center.dy, closeTo(title.center.dy, 4));
      expect(seat.left, greaterThan(title.right));
      expect(seat.left - title.right, lessThan(24));
      await v38Close(tester);
    });

    testWidgets('name_price_21_bold_black_test', (tester) async {
      await pumpV38(tester);
      for (final id in _tiles(tester)) {
        final roll = tester.widget<RidePriceRoll>(
          find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(ValueKey('select-ride-price-$id')),
              )
              .first,
        );
        // Exact-v2 mockup (owner after TestFlight 92): the price 18 Regular
        // (was 21 Bold), the name 18 Medium (was 21 Bold), both black, on
        // a 26 pt line box (was 23).
        // Owner 2026-12-10: name and price Inter 18.3 Medium (cap height
        // 13.3); was 18 (price Regular, name Medium).
        // Owner final-set-v2.png: Inter 19 Medium (was 18.3).
        // Owner 2026-12-10 (size options): 16 pt (was 19).
        expect(roll.style.fontWeight, FontWeight.w600);
        expect(roll.style.color, const Color(0xFF000000));
        expect(roll.style.fontSize, 16);
        // The tile height is fixed: the line box stays 26 pt.
        expect(roll.style.fontSize! * roll.style.height!, closeTo(26, 0.01));
        final name = tester.widget<Text>(
          find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(ValueKey('select-ride-title-$id')),
              )
              .first,
        );
        expect(name.style!.fontSize, 16);
        expect(name.style!.fontWeight, FontWeight.w600);
        expect(name.style!.color, const Color(0xFF000000));
        expect(name.style!.fontSize! * name.style!.height!, closeTo(26, 0.01));
        // Owner 2026-12-10 (font options): Roboto, bundled (was Inter).
        expect(roll.style.fontFamily, contains('Roboto'));
      }
      await v38Close(tester);
    });

    testWidgets('old_price_16_medium_struck_test', (tester) async {
      await pumpV38(tester, quotes: V38DemoQuotes(discountMinor: 2900));
      final id = _tiles(tester).first;
      final old = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-old-price-$id')),
            )
            .first,
      );
      expect(old.style!.fontSize, 16);
      expect(old.style!.fontWeight, FontWeight.w500);
      expect(old.style!.decoration, TextDecoration.lineThrough);
      expect(old.style!.fontSize! * old.style!.height!, closeTo(20, 0.01));
      await v38Close(tester);
    });

    testWidgets('selected_frame_black_3pt_test', (tester) async {
      final selection = await pumpV38(tester);
      final ids = _tiles(tester);
      final chosen = selection.selectedRideId;
      final border = _cardDecoration(tester, chosen).border! as Border;
      expect(border.top.color, const Color(0xFF000000));
      // Exact-v2 mockup (owner after TestFlight 92): 2.6 pt (was 3), radius
      // 13 (was 12).
      expect(border.top.width, 2.6);
      expect(
        _cardDecoration(tester, chosen).borderRadius,
        BorderRadius.circular(13),
      );
      final other = ids.firstWhere((id) => id != chosen);
      expect(
        (_cardDecoration(tester, other).border! as Border).top.color,
        Colors.transparent,
      );
      await v38Close(tester);
    });

    testWidgets('no_divider_touching_selected_test', (tester) async {
      final selection = await pumpV38(tester);
      await v38JumpTo(tester, 'full');
      final ids = _tiles(tester);
      // Choose a middle row: no line above it, none above the next row.
      final middle = ids[1];
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-tile-$middle')),
            )
            .first,
      );
      await v38Frames(tester, 6);
      expect(selection.selectedRideId, middle);
      expect(find.byKey(ValueKey('select-ride-divider-$middle')), findsNothing);
      if (ids.length > 2) {
        expect(
          find.byKey(ValueKey('select-ride-divider-${ids[2]}')),
          findsNothing,
        );
      }
      // Exact-v2 mockup (owner after TestFlight 92): no lines between the
      // rows at all (row 4 used to carry one).
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'select-ride-divider-',
              ),
        ),
        findsNothing,
      );
      await v38Close(tester);
    });

    testWidgets('car_12pt_left_and_comfort_picture_test', (tester) async {
      await pumpV38(tester);
      final id = _tiles(tester).first;
      final shift = tester.widget<Transform>(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-car-$id')),
            )
            .first,
      );
      // Exact-v2 mockup (owner after TestFlight 92): no shift (was -12); the
      // 65 pt picture box (was 90) places the car itself and the text
      // column starts at x 104 (17 inset + 10 + 65 + 12).
      expect(shift.transform.getTranslation().x, 0);
      final car = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-car-$id')),
            )
            .first,
      );
      expect(car.width, 65);
      expect(car.left, closeTo(17 + 10, 0.5));
      final title = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-title-$id')),
            )
            .first,
      );
      expect(title.left, closeTo(104, 0.5));
      await v38Close(tester);
    });

    testWidgets('category_switch_340ms_easeout_test', (tester) async {
      await pumpV38(tester);
      final id = _tiles(tester).first;
      final card = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-card-$id')),
            )
            .first,
      );
      expect(card.duration, const Duration(milliseconds: 340));
      expect(card.curve, Curves.easeOut);
      await v38Close(tester);
    });
  });

  group('pay row, buttons, title (points 5, 6, 7)', () {
    // Owner 2026-12-10 approved the switch (was
    // pay_row_shows_only_personal_and_pay_in_car_test).
    testWidgets('pay_row_personal_business_switch_and_pay_in_car_test', (
      tester,
    ) async {
      await pumpV38(tester);
      final row = find.byKey(const ValueKey('select-ride-payment'));
      expect(
        find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('ride-profile-personal')),
        ),
        findsOneWidget,
      );
      // Rule D: the Business slot is not drawn at launch.
      // Owner 2026-12-10 approved the switch: Personal | Business both shown
      // (was: Business hidden), one value shared with Wallet & Payments.
      final business = find.descendant(
        of: row,
        matching: find.byKey(const ValueKey('ride-profile-business')),
      );
      expect(business, findsOneWidget);
      AnimatedContainer card() => tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('select-ride-pay-card')),
      );
      Color tint() => (card().decoration! as BoxDecoration).color!;
      // Owner (pay-row-options.png, option A): Personal is the row on white
      // with a thin line over its top (no layout; was a #F6F6F7 card);
      // Business keeps the light blue card, radius 13, no line.
      void personal() {
        expect(tint(), Colors.white);
        final line = card().foregroundDecoration! as BoxDecoration;
        expect((line.border! as Border).top.width, 1);
        expect(
          tester
              .getSize(find.byKey(const ValueKey('select-ride-pay-card')))
              .height,
          63,
          reason: 'the line takes no room',
        );
      }

      personal();
      expect(
        _text(tester, find.byKey(const ValueKey('select-ride-pay-profile'))),
        'Personal',
      );
      // Business: the light blue card and the word Business.
      await tester.tap(business);
      await v38Frames(tester, 5);
      expect(tint(), const Color(0xFFEEF2FC));
      expect(
        (card().decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(13),
      );
      expect(card().foregroundDecoration, isNull);
      expect(
        _text(tester, find.byKey(const ValueKey('select-ride-pay-profile'))),
        'Business',
      );
      expect(await RideProfileChoice.load(), isTrue, reason: 'shared value');
      await tester.tap(
        find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('ride-profile-personal')),
        ),
      );
      await v38Frames(tester, 5);
      personal();
      expect(
        _text(tester, find.byKey(const ValueKey('select-ride-pay-profile'))),
        'Personal',
      );
      expect(
        _text(tester, find.byKey(const ValueKey('select-ride-pay-name'))),
        'Pay in car',
      );
      expect(
        _text(tester, find.byKey(const ValueKey('select-ride-pay-subline'))),
        'With cash, card or digital wallet',
      );
      final profile = tester.widget<Text>(
        find.byKey(const ValueKey('select-ride-pay-profile')),
      );
      expect(profile.style!.color, const Color(0xFF1A4FD6));
      await v38Close(tester);
    });

    testWidgets('select_button_names_selected_ride_test', (tester) async {
      final selection = await pumpV38(tester);
      final ids = _tiles(tester);
      for (final id in ids.take(2).toList().reversed) {
        await tester.tap(
          find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(ValueKey('select-ride-tile-$id')),
              )
              .first,
        );
        await v38Frames(tester, 5);
        expect(selection.selectedRideId, id);
        final title = _text(
          tester,
          find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(ValueKey('select-ride-title-$id')),
              )
              .first,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('select-ride-book')),
            matching: find.text('Select $title'),
          ),
          findsOneWidget,
        );
      }
      final book = tester.widget<Material>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('select-ride-book')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(book.color, const Color(0xFF000000));
      await v38Close(tester);
    });

    testWidgets('schedule_button_grey_square_solar_calendar_test', (
      tester,
    ) async {
      await pumpV38(tester);
      final square = tester.widget<Material>(
        find.byKey(const ValueKey('select-ride-book-later-square')),
      );
      // Exact-v2 mockup (owner after TestFlight 92): #F2F2F2 (was #F1F2F4),
      // radius 7 (was 18), 55 x 55 (was 54), icon 22 (was 29).
      expect(square.color, const Color(0xFFF2F2F2));
      expect(square.borderRadius, BorderRadius.circular(7));
      expect(square.shape, isNull);
      expect(
        tester.getSize(find.byKey(const ValueKey('select-ride-book-later'))),
        const Size(55, 55),
      );
      final icon = tester.widget<SvgPicture>(
        find.byKey(const ValueKey('select-ride-book-later-icon')),
      );
      expect(icon.width, 22);
      expect(icon.height, 22);
      expect(find.byIcon(Icons.calendar_month_rounded), findsNothing);
      await v38Close(tester);
    });

    testWidgets('title_small_centred_test', (tester) async {
      await pumpV38(tester);
      await v38JumpTo(tester, 'middle');
      // Exact-v2 mockup (owner after TestFlight 92): the title lives in the
      // sheet's fixed header and shows at every stop, also while Movera
      // (first) wears RECOMMENDED (it used to give way to the edge badge);
      // the badge sits under the title's line.
      final shown = find.byKey(const ValueKey('select-ride-small-title'));
      expect(shown, findsOneWidget);
      final badge = find.descendant(
        of: find.byKey(const ValueKey('select-ride-list')),
        matching: find.byKey(const ValueKey('select-ride-badge-economy')),
      );
      expect(badge, findsOneWidget);
      expect(
        tester.getRect(badge).top,
        greaterThanOrEqualTo(tester.getRect(shown).bottom - 0.5),
      );
      for (final stop in ['low', 'full', 'middle']) {
        await v38JumpTo(tester, stop);
        final r = tester.getRect(shown);
        // On screen, its 26 pt block whole, right under the 16 pt handle
        // row (the sheet's top). Owner 2026-12-10 (sheet top D): was 39
        // under 22.
        expect(r.height, closeTo(26, 0.5), reason: stop);
        expect(r.top, greaterThanOrEqualTo(0), reason: stop);
        expect(r.bottom, lessThanOrEqualTo(874), reason: stop);
        expect(
          r.top,
          closeTo(874 - v38SheetPixels(tester) + 16, 0.5),
          reason: stop,
        );
      }
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(const ValueKey('select-ride-tile-comfort')),
            )
            .first,
      );
      await v38Frames(tester, 3);
      final title = find.byKey(const ValueKey('select-ride-small-title'));
      expect(title, findsOneWidget);
      final text = tester.widget<Text>(
        find.descendant(of: title, matching: find.byType(Text)),
      );
      expect(text.data, 'Choose a ride');
      // Exact-v2 mockup (owner after TestFlight 92): 19 pt (was 15).
      // Owner 2026-12-10 (sheet top D, Uber-like): 16 pt (was 19).
      expect(text.style!.fontSize, 16);
      expect(text.style!.fontWeight, FontWeight.w600);
      final rect = tester.getRect(
        find.descendant(of: title, matching: find.byType(Text)),
      );
      expect(rect.center.dx, closeTo(402 / 2, 1));
      // It sits above the first row, never over it.
      final first = _tiles(tester).first;
      final row = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-card-$first')),
            )
            .first,
      );
      expect(tester.getRect(title).bottom, lessThanOrEqualTo(row.top + 0.5));
      await v38Close(tester);
    });
  });

  group('badge placement (point 4, after R-3a)', () {
    final list = find.byKey(const ValueKey('select-ride-list'));
    Finder inList(String key) =>
        find.descendant(of: list, matching: find.byKey(ValueKey(key)));
    Future<void> choose(WidgetTester tester, String id) async {
      await tester.tap(inList('select-ride-tile-$id').first);
      await v38Frames(tester, 3);
    }

    testWidgets('badge_only_on_selected_ride_test', (tester) async {
      final selection = await pumpV38(tester);
      await v38JumpTo(tester, 'full');
      expect(selection.selectedRideId, 'economy');
      expect(inList('select-ride-badge-economy'), findsOneWidget);
      // Priority has FASTER but is not selected: nothing on its row.
      expect(inList('select-ride-badge-priority'), findsNothing);
      await choose(tester, 'priority');
      expect(inList('select-ride-badge-priority'), findsOneWidget);
      expect(inList('select-ride-badge-economy'), findsNothing);
      // The old grey tag row is gone.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('select-ride-tag-'),
        ),
        findsNothing,
      );
      await v38Close(tester);
    });

    // Owner after TestFlight 92 ("like the others",
    // choose-ride-badge-inside-frame.png): the chosen ride's badge is a small
    // pill on the frame's LAST line, inside the frame, at the text column
    // (was badge_always_on_frame_edge_permanent_test: centred on the frame's
    // top line, 11 pt in).
    // Owner 2026-12-10: the badge line shows only at FULL (it grows in with
    // the sheet; none at MIDDLE or LOW), light grey #E8E8EA with dark text
    // and no outline (was black #111 at every stop).
    testWidgets('badge_always_line_inside_frame_permanent_test', (
      tester,
    ) async {
      await pumpV38(tester);
      final reveal = inList('select-ride-badge-reveal-economy');
      expect(tester.getSize(reveal).height, 0, reason: 'none at MIDDLE');
      await v38JumpTo(tester, 'full');
      expect(tester.getSize(reveal).height, closeTo(26, 0.5));
      final badge = inList('select-ride-badge-economy');
      final widget = tester.widget<RideBadge>(
        find.descendant(of: badge, matching: find.byType(RideBadge)),
      );
      expect(widget.variant, RideBadgeVariant.line);
      expect(widget.always, isTrue);
      expect(widget.word, 'RECOMMENDED');
      final body =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: badge,
                      matching: find.byKey(const ValueKey('ride-badge-body')),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(body.color, const Color(0xFFE8E8EA));
      expect(body.border, isNull, reason: 'no outline');
      expect(body.borderRadius, BorderRadius.circular(4));
      final card = tester.getRect(inList('select-ride-card-economy').first);
      final rect = tester.getRect(badge);
      expect(rect.height, RideBadge.height);
      final title = tester.getRect(inList('select-ride-title-economy').first);
      expect(rect.left, closeTo(title.left, 0.5), reason: 'text column');
      // FULL: the badge line comes 6 pt under the description, the frame's
      // last line.
      final note = tester.getRect(inList('select-ride-note-economy').first);
      expect(rect.top, closeTo(note.bottom + 6, 0.5));
      expect(rect.top, greaterThan(card.top));
      expect(rect.bottom, lessThan(card.bottom), reason: 'inside the frame');
      // Still there long after the close time.
      await v38Frames(tester, 40);
      expect(tester.getSize(badge).width, greaterThan(40));
      await v38Close(tester);
    });

    // Owner after TestFlight 92: FASTER is a badge line too, the frame's last
    // line, under the description at FULL; it never closes (was
    // badge_not_always_before_description_closes_left_test: a pill before
    // the description that closed to the left after 1.6 s).
    testWidgets('badge_line_last_under_description_never_closes_test', (
      tester,
    ) async {
      await pumpV38(tester);
      await v38JumpTo(tester, 'full');
      await tester.tap(inList('select-ride-tile-priority').first);
      await tester.pump();
      final badge = inList('select-ride-badge-priority');
      final widget = tester.widget<RideBadge>(
        find.descendant(of: badge, matching: find.byType(RideBadge)),
      );
      expect(widget.variant, RideBadgeVariant.line);
      expect(widget.always, isTrue);
      await v38Frames(tester, 3);
      final line2 = tester.getRect(inList('select-ride-meta-priority').first);
      final n = tester.getRect(inList('select-ride-note-priority'));
      final b = tester.getRect(badge);
      final card = tester.getRect(inList('select-ride-card-priority').first);
      // Line 2, then the description, then the badge line (6 pt above it).
      expect(n.top, greaterThanOrEqualTo(line2.bottom - 0.5));
      expect(b.top, greaterThanOrEqualTo(n.bottom - 0.5));
      expect(b.bottom, lessThan(card.bottom), reason: 'inside the frame');
      final title = tester.getRect(inList('select-ride-title-priority').first);
      expect(b.left, closeTo(title.left, 0.5));
      expect(n.left, closeTo(title.left, 0.5));
      // Never closes: still whole long after the old 1.6 s + 0.45 s.
      await tester.pump(const Duration(milliseconds: 2500));
      expect(tester.getSize(badge).width, greaterThan(40));
      expect(tester.getRect(badge), b);
      await v38Close(tester);
    });

    testWidgets('badge_never_under_price_test', (tester) async {
      await pumpV38(tester);
      // Owner 2026-12-10: the badge shows at FULL only.
      await v38JumpTo(tester, 'full');
      final price = tester.getRect(inList('select-ride-price-economy').first);
      final line = tester.getRect(inList('select-ride-badge-economy'));
      // Owner after TestFlight 92: on its own line under the texts, at the
      // text column: never in the price column (was on the frame line,
      // above the price).
      expect(line.top, greaterThanOrEqualTo(price.bottom));
      expect(line.right, lessThan(price.left));
      await tester.tap(inList('select-ride-tile-priority').first);
      await tester.pump();
      final p = tester.getRect(inList('select-ride-price-priority').first);
      final pill = tester.getRect(inList('select-ride-badge-priority'));
      // Never in the price column, below the price.
      expect(pill.right, lessThan(p.left));
      await v38Close(tester);
    });

    testWidgets('badge_hidden_when_busy_test', (tester) async {
      // R5: Busy > price > ETA > badge: the badge is dropped first.
      await pumpV38(tester, quotes: _NoTimeQuotes(busy: true));
      expect(
        find.byKey(const ValueKey('select-ride-no-time-economy')),
        findsWidgets,
      );
      expect(inList('select-ride-badge-economy'), findsNothing);
      await v38Close(tester);
    });

    // Owner after TestFlight 92: the badge has a line of its own, so a
    // chosen row with a badge is exactly 26 pt (6 + the 20 pt pill) taller
    // than one without (was tile_height_same_with_and_without_badge_test:
    // the same height).
    testWidgets('tile_height_badge_adds_exactly_one_line_test', (tester) async {
      await pumpV38(tester);
      await v38JumpTo(tester, 'full');
      double chosenHeight(String id) =>
          tester.getSize(inList('select-ride-card-$id').first).height;
      await choose(tester, 'comfort');
      expect(inList('select-ride-badge-comfort'), findsNothing);
      final plain = chosenHeight('comfort');
      await choose(tester, 'priority');
      expect(inList('select-ride-badge-priority'), findsOneWidget);
      expect(chosenHeight('priority'), closeTo(plain + 26, 0.01));
      await choose(tester, 'economy');
      expect(inList('select-ride-badge-economy'), findsOneWidget);
      expect(chosenHeight('economy'), closeTo(plain + 26, 0.01));
      // The badge never changes the rows that are not chosen.
      expect(
        tester.getSize(inList('select-ride-card-comfort').first).height,
        closeTo(
          tester.getSize(inList('select-ride-card-priority').first).height,
          0.5,
        ),
      );
      await v38Close(tester);
    });
  });

  testWidgets('reduce_motion_no_animation_visual_test', (tester) async {
    SlotMotion.enabled = true;
    await pumpV38(tester, reduceMotion: true, settle: false);
    await v38Frames(tester, 30);
    final id = _tiles(tester).first;
    final card = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(ValueKey('select-ride-card-$id')),
          )
          .first,
    );
    expect(card.duration, Duration.zero);
    // The Select text: no fade on a ride change.
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(
              ValueKey('select-ride-tile-${_tiles(tester)[1]}'),
            ),
          )
          .first,
    );
    await tester.pump();
    final fade = tester.widget<FadeTransition>(
      find.byKey(const ValueKey('select-ride-book-fade')),
    );
    expect(fade.opacity.value, 1);
    // The top bar does not slide.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('select-ride-top-bar-metro')),
        matching: find.byType(FractionalTranslation),
      ),
      findsNothing,
    );
    SlotMotion.enabled = false;
    await v38Close(tester);
  });

  testWidgets('priority_busy_price_eta_badge_320pt_scale_1_3_test', (
    tester,
  ) async {
    // Fix 7: at 320 pt and text x1.3 the busy row keeps its circle, every
    // row its price and its time, nothing overflows (R5 order: Busy >
    // price > ETA > badge; the badge goes first).
    for (final busy in [false, true]) {
      await pumpV38(
        tester,
        size: const Size(320, 568),
        top: 0,
        bottom: 0,
        textScale: 1.3,
        quotes: busy ? _NoTimeQuotes(busy: true) : null,
      );
      await v38JumpTo(tester, 'full');
      expect(tester.takeException(), isNull);
      for (final id in _tiles(tester)) {
        final list = find.byKey(const ValueKey('select-ride-list'));
        final price = find
            .descendant(
              of: list,
              matching: find.byKey(ValueKey('select-ride-price-$id')),
            )
            .first;
        expect(tester.getRect(price).right, lessThanOrEqualTo(320));
        final time = busy
            ? find.byKey(ValueKey('select-ride-no-time-$id'))
            : find.byKey(ValueKey('select-ride-minutes-$id'));
        expect(find.descendant(of: list, matching: time), findsWidgets);
      }
      await v38Close(tester);
    }
  });
}
