import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_address_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_ticket.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

/// Home sheet v3e, step 2 (owner-approved 2026-12-04): the collapsed look;
/// the down stop's height from APPLEBAR 1.3 (owner 2026-12-08).
/// Measured for the new rider design (2027-01-02): the top row between the
/// sheet's edge and "Where to?", the grab line 11 pt under the edge, straight
/// corners, a soft shadow that eases away toward full, and the down stop at
/// its final height.
void main() {
  // HOME-RECENT: off by default here; the group below runs both.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    // The old promotion row on Home's sheet (off in the app since the
    // promotion tab, owner 2026-12-11; kept behind HomePromotionRow).
    HomePromotionRow.enabled = true;
    addTearDown(() => HomePromotionRow.enabled = false);
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() => AppScope.instance.promotion.value = null);

  final sheetFinder = find.byKey(const ValueKey('home-sheet-surface'));
  final cardFinder = find.byKey(const ValueKey('home-where-to'));
  final handle = find.byTooltip('Toggle home panel');
  final shot = GlobalKey();

  // The new rider design's shadow (HomeSheetEdge).
  const shadows = [
    BoxShadow(color: Color(0x0D1E2432), blurRadius: 18, offset: Offset(0, -6)),
  ];

  Future<void> frames(WidgetTester tester, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    double top = 62,
    double bottom = 34,
    bool promotion = false,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      ),
    );
    await frames(tester, 10);
    if (promotion) {
      AppScope.instance.promotion.value = RiderPromotion(
        id: 'promo-1',
        title: 'Welcome',
        percentOff: 20,
        ridesLeft: 3,
        ridesTotal: 3,
      );
      await frames(tester, 15);
    }
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  }

  Rect sheet(WidgetTester tester) => tester.getRect(sheetFinder);

  Future<void> up(WidgetTester tester) async {
    final r = sheet(tester);
    await tester.flingFrom(
      Offset(r.left + 30, r.top + 40),
      const Offset(0, -80),
      2000,
    );
    await frames(tester, 15);
  }

  BoxDecoration surface(WidgetTester tester) =>
      tester.widget<Container>(sheetFinder).decoration! as BoxDecoration;

  /// The first row: the promotion row when shown, else Where to?.
  double firstRowTop(WidgetTester tester, bool promotion) => promotion
      ? tester.getRect(find.byType(PromotionTicket).first).top
      : tester.getRect(find.byType(WhereToCard)).top;

  const phones = <(Size, double, double)>[
    (Size(402, 874), 62, 34),
    (Size(390, 844), 47, 34),
    (Size(375, 667), 20, 0),
  ];

  // HOME-RECENT: every test below runs with the Recent flag off (today's
  // Home) and on (no recent place: nothing below Plan ahead).
  for (final recentOn in [false, true]) {
    group(recentOn ? 'Recent on' : 'Recent off', () {
      setUp(() => HomeRecentPlaces.enabled = recentOn);
      for (final (size, top, bottom) in phones) {
        for (final promotion in [false, true]) {
          final name = '$size${promotion ? ' with a promotion' : ''}';

          testWidgets('$name: room for the top row, grab line centred, '
              'the down stop', (tester) async {
            await pumpHome(
              tester,
              size: size,
              top: top,
              bottom: bottom,
              promotion: promotion,
            );
            final s = sheet(tester);
            final first = firstRowTop(tester, promotion);
            // The new design: 78 of 874 from the sheet's edge, the top row
            // in between.
            final pt = size.width / 402;
            expect(first - s.top, closeTo(78 * pt, 1), reason: 'gap');
            final line = tester.getRect(
              find
                  .descendant(of: handle, matching: find.byType(Container))
                  .last,
            );
            expect(line.center.dx, closeTo(s.center.dx, 0.5), reason: 'x');
            expect(
              line.center.dy,
              closeTo(s.top + 11 * pt, 0.5),
              reason: 'y above the top row',
            );
            final target = tester.getSize(handle.first);
            expect(target.width, greaterThanOrEqualTo(44));
            expect(target.height, greaterThanOrEqualTo(44));
            // The down stop: Where to? and the address card stand whole
            // above the bar, never a half card.
            final bar = tester.getRect(
              find.byKey(const ValueKey('home-tab-bar-surface')),
            );
            final search = tester.getRect(cardFinder);
            final card = tester.getRect(find.byType(HomeAddressCard));
            expect(s.top, greaterThanOrEqualTo(size.height * 0.35 - 0.5));
            expect(card.top, greaterThan(search.bottom));
            expect(card.bottom, lessThan(bar.top), reason: 'whole card');
            if (size == const Size(402, 874) && !promotion) {
              expect(s.top, closeTo(516.7, 0.3));
            }
            await done(tester);
          });
        }
      }

      for (final dy in [-7.0, 1.0]) {
        testWidgets('a tap ${dy < 0 ? 'just above' : 'just below'} the line '
            'moves up one stop; on the top row and inside Where to? those '
            'win', (tester) async {
          await pumpHome(tester);
          final low = sheet(tester).top;
          final line = tester.getRect(
            find.descendant(of: handle, matching: find.byType(Container)).last,
          );
          await tester.tapAt(line.center + Offset(0, dy));
          await frames(tester, 15);
          // 2 stops (APPLEBAR 1.3): up one stop from down is full.
          expect(sheet(tester).top, closeTo(0, 1));
          expect(sheet(tester).top, lessThan(low));
          // Back down; inside the card, just under its top edge, within the
          // target's reach.
          await tester.binding.handlePopRoute();
          await frames(tester, 15);
          final row = tester.getRect(find.text('Home').first);
          expect(
            tester
                .hitTestOnBinding(row.center)
                .path
                .map((e) => e.target)
                .contains(tester.renderObject(handle.first)),
            isFalse,
            reason: 'the top row wins on its words',
          );
          final card = tester.getRect(cardFinder);
          final hits = tester
              .hitTestOnBinding(Offset(card.center.dx, card.top + 4))
              .path
              .map((e) => e.target)
              .toList();
          expect(hits, contains(tester.renderObject(cardFinder)));
          expect(
            hits,
            isNot(contains(tester.renderObject(handle.first))),
            reason: 'the card wins inside the card',
          );
          await done(tester);
        });
      }

      testWidgets('straight corners and the design\'s soft shadow at the down '
          'stop; plain at full; easing between down and full', (tester) async {
        await pumpHome(tester);
        for (var stop = 0; stop < 1; stop++) {
          if (stop > 0) await up(tester);
          final d = surface(tester);
          expect(d.borderRadius, isNull, reason: 'stop ${stop + 1}');
          expect(d.boxShadow, shadows, reason: 'stop ${stop + 1}');
          expect(d.color, Colors.white);
        }
        // On the way from down to full, held under the finger.
        final r = sheet(tester);
        final g = await tester.startGesture(Offset(r.left + 30, r.top + 40));
        for (var k = 0; k < 12; k++) {
          await g.moveBy(const Offset(0, -12));
          await tester.pump(const Duration(milliseconds: 16));
        }
        final mid = surface(tester);
        expect(mid.borderRadius, isNull);
        expect(mid.boxShadow!.first.color.a, lessThan(shadows.first.color.a));
        await tester.pump(const Duration(milliseconds: 300));
        for (var k = 0; k < 40; k++) {
          await g.moveBy(const Offset(0, -12));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        await frames(tester, 15);
        final full = surface(tester);
        expect(sheet(tester).top, closeTo(0, 1));
        expect(full.borderRadius, isNull);
        expect(full.boxShadow == null || full.boxShadow!.isEmpty, isTrue);
        await done(tester);
      });

      testWidgets('the sheet is white into its corners, the map begins right '
          'above it, and it adds no clip or layer', (tester) async {
        await pumpHome(tester);
        final r = sheet(tester);
        final c = tester.widget<Container>(sheetFinder);
        expect(c.clipBehavior, Clip.none);
        expect(c.decoration, isA<BoxDecoration>());
        for (final t in [ClipRRect, ClipPath, PhysicalModel, PhysicalShape]) {
          expect(
            find
                .ancestor(of: sheetFinder, matching: find.byType(t))
                .evaluate()
                .where((e) => tester.getRect(find.byWidget(e.widget)) == r),
            isEmpty,
            reason: '$t around the sheet',
          );
        }
        final boundary =
            shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage();
          return image.toByteData(format: ui.ImageByteFormat.rawRgba);
        });
        final width = tester.view.physicalSize.width.round();
        List<int> px(Offset o) {
          final i = (o.dy.round() * width + o.dx.round()) * 4;
          return [
            bytes!.getUint8(i),
            bytes.getUint8(i + 1),
            bytes.getUint8(i + 2),
          ];
        }

        // Straight corners: white at the very corner, the map above it.
        final edge = r.top.ceilToDouble();
        for (final x in [2.0, r.center.dx + 60, r.right - 3]) {
          expect(px(Offset(x, edge + 4)), [255, 255, 255], reason: 'at $x');
          expect(
            px(Offset(x, edge - 4)).every((v) => v >= 250),
            isFalse,
            reason: 'the map above $x',
          );
        }
        await done(tester);
      });
    });
  }
}
