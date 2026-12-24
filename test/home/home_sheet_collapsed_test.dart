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
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_ticket.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_edge.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rider_look/look_harness.dart' show isPaint, skyAt;
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

/// Home sheet v3e, step 2 (owner-approved 2026-12-04): the collapsed look;
/// the down stop's height from APPLEBAR 1.3 (owner 2026-12-08).
/// A 23 pt gap from the sheet's top edge to its first row with the grab
/// line centred in it, 22 pt top corners and a soft shadow that ease away
/// between the high stop and full, and the low stop at its final height.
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

  // The approved shadow (wip-home-sheet-v3e-a9c1f23.patch, HomeSheetEdge).
  const shadows = [
    BoxShadow(color: Color(0x26000000), blurRadius: 36, offset: Offset(0, -14)),
    BoxShadow(color: Color(0x12000000), blurRadius: 6, offset: Offset(0, -2)),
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

          testWidgets('$name: 23 pt gap, grab line centred, low stop height', (
            tester,
          ) async {
            await pumpHome(
              tester,
              size: size,
              top: top,
              bottom: bottom,
              promotion: promotion,
            );
            final s = sheet(tester);
            final first = firstRowTop(tester, promotion);
            expect(first - s.top, closeTo(23, 1), reason: 'gap');
            final line = tester.getRect(
              find
                  .descendant(of: handle, matching: find.byType(Container))
                  .last,
            );
            expect(line.center.dx, closeTo(s.center.dx, 0.5), reason: 'x');
            expect(
              line.center.dy,
              closeTo((s.top + first) / 2, 0.5),
              reason: 'y in the gap',
            );
            final target = tester.getSize(handle.first);
            expect(target.width, greaterThanOrEqualTo(44));
            expect(target.height, greaterThanOrEqualTo(44));
            // APPLEBAR 1.3 down stop: the Plan ahead card ends 12 pt above the
            // bar top, or the sheet stops at 65 % of the screen (the cap).
            final card = tester.getRect(find.byType(AdvanceBookingCard).first);
            final end =
                size.height - HomeSheetScroll.contentEndFromBottom(bottom);
            final capTop = size.height * 0.35;
            expect(s.top, greaterThanOrEqualTo(capTop - 0.5));
            if ((card.bottom - end).abs() <= 0.6) {
              // The whole card (its picture may be smaller, Fable fix 1).
            } else {
              // Owner "Hide card on small phones" (by fit): the short stop,
              // Home/Work/Add end 12 pt above the bar, never a half card.
              final chips = tester.getRect(
                find.byKey(const ValueKey('home-saved-places-row')),
              );
              expect(chips.bottom, closeTo(end, 0.6), reason: 'short stop');
              expect(
                card.top,
                greaterThanOrEqualTo(end - 0.6),
                reason: 'no card',
              );
            }
            if (size == const Size(402, 874) && !promotion) {
              // HOME-RECENT on: nothing below Plan ahead to make room for, so
              // its picture keeps full size and the stop sits 2.8 pt higher.
              expect(s.top, closeTo(recentOn ? 332.1 : 334.9, 0.2));
            }
            await done(tester);
          });
        }
      }

      for (final dy in [-7.0, 7.0]) {
        testWidgets('a tap ${dy < 0 ? 'just above' : 'just below'} the line '
            'moves up one stop; inside the card the card wins', (tester) async {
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

      testWidgets('22 pt top corners and the approved shadow at the down stop; '
          'plain at full; easing between down and full', (tester) async {
        await pumpHome(tester);
        for (var stop = 0; stop < 1; stop++) {
          if (stop > 0) await up(tester);
          final d = surface(tester);
          expect(
            d.borderRadius,
            const BorderRadius.vertical(top: Radius.circular(22)),
            reason: 'stop ${stop + 1}',
          );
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
        final radius = (mid.borderRadius! as BorderRadius).topLeft.x;
        expect(radius, inExclusiveRange(0, 22));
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
        expect(
          full.borderRadius == null ||
              (full.borderRadius! as BorderRadius).topLeft.x == 0,
          isTrue,
        );
        expect(full.boxShadow == null || full.boxShadow!.isEmpty, isTrue);
        await done(tester);
      });

      testWidgets('the map shows in the corner cut-outs; the rounded sheet '
          'adds no clip or layer', (tester) async {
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

        // Just inside the corner box but outside the 22 pt arc.
        final corner = px(r.topLeft + const Offset(2, 2));
        final y = (r.top + 4).roundToDouble();
        final inside = px(Offset(r.center.dx, y));
        expect(
          Color.fromARGB(255, inside[0], inside[1], inside[2]),
          isPaint(skyAt(y - r.top, HomeSheetEdge.sky.height), within: 2),
          reason: 'the sheet is blue at its top',
        );
        expect(
          corner.every((v) => v >= 250),
          isFalse,
          reason: 'corner $corner is not white',
        );
        await done(tester);
      });
    });
  }
}
