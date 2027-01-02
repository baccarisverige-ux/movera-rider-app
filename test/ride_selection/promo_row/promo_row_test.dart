// Plan job 10 (owner 2026-12-22, job-10-approved-one-sheet.png): one white
// sheet with one round top, the promotion row on top of it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import '../choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;
import '../real_fonts.dart';

/// Quotes as the server sends them: the full total and `appliedDiscount`.
class _Quotes implements QuoteRepository {
  _Quotes({this.percent = 10, this.source = DiscountSource.promotion});
  final int? percent;
  final DiscountSource source;
  final _inner = CatalogQuoteRepository();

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
      pickup: pickup,
      destination: destination,
      pickupPoint: pickupPoint,
      destinationPoint: destinationPoint,
      stops: stops,
    );
    return RideQuote(
      id: q.id,
      rideType: q.rideType,
      totalMinor: q.totalMinor,
      currency: q.currency,
      expiresAt: ServerClock.now().add(const Duration(minutes: 30)),
      signedPayload: q.signedPayload,
      tripSeconds: 1200,
      pickupEtaSeconds: 360,
      appliedDiscount: AppliedDiscount(
        source: source,
        id: 'p-10',
        amount: Money(q.totalMinor ~/ 10, q.currency),
        percentOff: percent,
      ),
    );
  }
}

const _line = ValueKey('select-ride-promotion-line');
const _row = ValueKey('select-ride-promo-row');
const _text = ValueKey('select-ride-promo-row-text');
const _handle = ValueKey('select-ride-sheet-handle');

/// Saves a picture of the screen for the owner when PROMO_SHOTS is set.
Future<void> _shot(WidgetTester t, String name) async {
  final dir = Platform.environment['PROMO_SHOTS'];
  if (dir == null) return;
  await precacheShownImages(t);
  await t.runAsync(() async {
    final image =
        await (v38Shot.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
  });
  tearDown(v38UnpinClock);

  testWidgets('one sheet: 40 pt row, one round top of 21, a thin line, no '
      'grab line, at every stop; just under the top box at FULL', (t) async {
    debugDisableShadows = false;
    await pumpV38(t, promotion: true, quotes: _Quotes());
    for (final stop in ['low', 'middle', 'full']) {
      await v38JumpTo(t, stop);
      final sheetTop = 874 - v38SheetPixels(t);
      final row = t.getRect(find.byKey(_row));
      expect(sheetTop - row.top, closeTo(40, 0.5), reason: stop);
      expect(row.bottom, greaterThan(sheetTop), reason: 'no seam');
      final material = t.widget<Material>(find.byKey(_row));
      expect(material.color, Colors.white);
      expect(
        material.borderRadius,
        const BorderRadius.vertical(
          top: Radius.circular(RiderLook.sheetRadius),
        ),
      );
      final sheet = t.widget<Material>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.borderRadius, BorderRadius.zero);
      expect(sheet.elevation, 0);
      final line = find.byKey(const ValueKey('select-ride-promo-line'));
      expect(t.getSize(line), const Size(402, 1), reason: '1 px at 1x');
      expect(find.byKey(const ValueKey('select-ride-grabber')), findsNothing);
      if (stop == 'full') {
        // New rider design (owner 2027-01-02): under the top box.
        expect(row.top, closeTo(124, 0.5));
        expect(find.text('Recommended').hitTestable(), findsOneWidget);
      }
      expect(t.getSize(find.byKey(_line)).height, greaterThanOrEqualTo(44));
      final text = t.widget<Text>(find.byKey(_text));
      expect(text.data, '10 % promotion applied');
      expect(text.style!.color, const Color(0xFF2F7A4F));
      expect(text.style!.fontSize, 15.5);
      expect(text.style!.fontWeight, FontWeight.w500);
      await _shot(t, 'promotion-$stop');
    }
    debugDisableShadows = true;
    await v38Close(t);
  });

  testWidgets('the line under the row is one physical pixel at 3x', (t) async {
    await pumpV38(t, promotion: true, quotes: _Quotes());
    t.view
      ..devicePixelRatio = 3
      ..physicalSize = const Size(1206, 2622)
      ..padding = const FakeViewPadding(top: 186, bottom: 102)
      ..viewPadding = const FakeViewPadding(top: 186, bottom: 102);
    await v38Frames(t, 5);
    await v38JumpTo(t, 'middle');
    expect(
      t.getSize(find.byKey(const ValueKey('select-ride-promo-line'))).height,
      closeTo(1 / 3, 0.001),
    );
    await v38Close(t);
  });

  testWidgets('a tap opens the details; a drag on the row and the screen '
      'reader\'s sheet action move the sheet', (t) async {
    final semantics = t.ensureSemantics();
    await pumpV38(t, promotion: true, quotes: _Quotes());
    await v38JumpTo(t, 'middle');
    final middle = v38SheetPixels(t);
    await t.fling(find.byKey(_line), const Offset(0, -300), 1500);
    await v38Frames(t, 10);
    final full = v38SheetPixels(t);
    expect(full, greaterThan(middle + 100));
    await t.fling(find.byKey(_line), const Offset(0, 200), 1500);
    await v38Frames(t, 10);
    expect(v38SheetPixels(t), closeTo(middle, 0.5));
    final action = t.getSemantics(find.byKey(_handle));
    expect(action.label, 'Show all rides');
    t.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        nodeId: action.id,
        viewId: t.view.viewId,
      ),
    );
    await v38Frames(t, 10);
    expect(v38SheetPixels(t), closeTo(full, 0.5));
    await t.tap(find.byKey(_line));
    await v38Frames(t, 10);
    expect(find.byType(PromotionDetailsSheet), findsOneWidget);
    semantics.dispose();
    await v38Close(t);
  });

  testWidgets('the percent is the server\'s own, also before the app knows '
      'the promotion; a voucher shows no row', (t) async {
    await pumpV38(t, quotes: _Quotes(percent: 15));
    expect(find.text('15 % promotion applied'), findsOneWidget);
    await v38Close(t);
    await pumpV38(t, quotes: _Quotes(percent: null));
    expect(find.byKey(_row), findsNothing, reason: 'no percent known');
    await v38Close(t);
    await pumpV38(
      t,
      promotion: true,
      quotes: _Quotes(source: DiscountSource.voucher),
    );
    expect(find.byKey(_row), findsNothing);
    await v38Close(t);
  });

  for (final (language, label) in const [
    ('en', '10 % promotion applied'),
    ('sv', '10 % kampanj tillämpad'),
    ('fr', 'Promotion de 10 % appliquée'),
  ]) {
    testWidgets('320x568, text x2, $language: the row is whole and on the '
        'screen at every stop', (t) async {
      await pumpV38(
        t,
        size: const Size(320, 568),
        top: 20,
        bottom: 0,
        textScale: 2,
        language: language,
        promotion: true,
        quotes: _Quotes(),
      );
      final heights = <double>[];
      for (final stop in ['low', 'middle', 'full']) {
        await v38JumpTo(t, stop);
        heights.add(v38SheetPixels(t));
        final row = t.getRect(find.byKey(_row));
        final text = t.getRect(find.text(label));
        expect(row.top, greaterThanOrEqualTo(0), reason: stop);
        expect(text.left, greaterThanOrEqualTo(24));
        expect(text.right, lessThanOrEqualTo(296));
        expect(text.top, greaterThanOrEqualTo(row.top));
        expect(text.bottom, lessThanOrEqualTo(row.top + 40));
        expect(find.byKey(_line).hitTestable(), findsOneWidget);
        await _shot(t, 'promotion-320x568-text2-$language-$stop');
      }
      expect(heights[0], lessThan(heights[1]));
      expect(heights[1], lessThan(heights[2]));
      expect(t.takeException(), isNull);
      await v38Close(t);
    });
  }

  testWidgets('reduce motion: the row is at its stop with the sheet at once', (
    t,
  ) async {
    await pumpV38(t, promotion: true, reduceMotion: true, quotes: _Quotes());
    await t.tap(find.byKey(_handle));
    await t.pump();
    await t.pump();
    final sheetTop = 874 - v38SheetPixels(t);
    expect(sheetTop, closeTo(164, 0.5));
    expect(t.getRect(find.byKey(_row)).top, closeTo(124, 0.5));
    await v38Close(t);
  });

  testWidgets('the last ride chosen: at LOW it is the one row seen', (t) async {
    final selection = await pumpV38(
      t,
      ids: const ['a', 'b', 'c', 'd', 'e'],
      promotion: true,
      quotes: _Quotes(),
    );
    await v38JumpTo(t, 'full');
    await t.tap(find.byKey(const ValueKey('select-ride-tile-c')));
    await v38Frames(t, 10);
    expect(selection.selectedRideId, 'c');
    await v38JumpTo(t, 'low');
    final pay = t.getRect(find.byKey(kPay)).top;
    final listTop = t
        .getRect(find.byKey(const ValueKey('select-ride-list-stack')))
        .top;
    // On the payment line (owner 2026-12-23, decision 197).
    expect(v38ListTileRect(t, 'c').bottom, closeTo(v38FrameLine(t), 0.5));
    // Under it only the next row's empty top edge, none of its content.
    for (final id in ['a', 'b']) {
      final name = find.byKey(
        ValueKey('select-ride-title-$id'),
        skipOffstage: false,
      );
      for (final e in name.evaluate()) {
        final r = t.getRect(find.byElementPredicate((x) => x == e));
        // Under the pay row, or (the push) over the list's top edge.
        expect(
          r.top > pay || r.bottom <= listTop,
          isTrue,
          reason: '$id is not seen',
        );
      }
    }
    await v38Close(t);
  });

  testWidgets('without a promotion: the picture for the owner', (t) async {
    debugDisableShadows = false;
    await pumpV38(t);
    expect(find.byKey(_row), findsNothing);
    expect(AppScope.instance.promotion.active, isNull);
    for (final stop in ['low', 'middle', 'full']) {
      await v38JumpTo(t, stop);
      await _shot(t, 'no-promotion-$stop');
    }
    debugDisableShadows = true;
    await v38Close(t);
  });

  for (final (name, size, top, bottom, scale, language) in const [
    ('402x874-en', Size(402, 874), 62.0, 34.0, 1.0, 'en'),
    ('402x874-sv', Size(402, 874), 62.0, 34.0, 1.0, 'sv'),
    ('402x874-fr', Size(402, 874), 62.0, 34.0, 1.0, 'fr'),
    ('320x568-text2-fr', Size(320, 568), 20.0, 0.0, 2.0, 'fr'),
  ]) {
    testWidgets('the info page, $name: opens from the row, scrolls to Got it, '
        'closes', (t) async {
      debugDisableShadows = false;
      await pumpV38(
        t,
        size: size,
        top: top,
        bottom: bottom,
        textScale: scale,
        language: language,
        ids: const ['economy', 'comfort', 'xl', 'premium'],
        names: const {
          'economy': 'Movera',
          'comfort': 'Comfort',
          'xl': 'Movera XL',
          'premium': 'Premium',
        },
        quotes: _Quotes(),
      );
      AppScope.instance.promotion.value = RiderPromotion.fromJson({
        'id': 'p-10',
        'title': switch (language) {
          'sv' => '10 % rabatt på dina resor',
          'fr' => '10 % de réduction sur vos courses',
          _ => '10 % off your rides',
        },
        'percentOff': 10,
        'ridesLeft': 3,
        'ridesTotal': 5,
        'endsAt': '2099-12-31T22:00:00Z',
        'maxDiscountMinor': 5000,
        'currency': 'SEK',
        'rideTypes': <String>[],
        'rules': <String>[],
      });
      await v38Frames(t, 5);
      await t.tap(find.byKey(_line));
      await v38Frames(t, 10);
      expect(find.byType(PromotionDetailsSheet), findsOneWidget);
      expect(t.takeException(), isNull);
      await _shot(t, 'info-page-$name');
      final close = find.byKey(const ValueKey('promotion-details-close'));
      await t.ensureVisible(close);
      await v38Frames(t, 5);
      expect(t.getRect(close).bottom, lessThanOrEqualTo(size.height));
      expect(t.takeException(), isNull);
      if (scale > 1) await _shot(t, 'info-page-$name-scrolled');
      await t.tap(close);
      await v38Frames(t, 10);
      expect(find.byType(PromotionDetailsSheet), findsNothing);
      debugDisableShadows = true;
      await v38Close(t);
    });
  }
}
