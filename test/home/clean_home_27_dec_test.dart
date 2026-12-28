// Owner 2026-12-27 (APPROVED-home-2-sheet-up and -down): Home / Work / Add on
// one box without gaps, the clocks without blue, and the clean white ground
// behind Apple's bar. Red before: three boxes, blue clocks, no ground.
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

import '../responsive/responsive_harness.dart';

void main() {
  testWidgets('Home, Work and Add stand on one box over the full width; more '
      'places scroll inside it', (t) async {
    await pumpMoveraScreen(
      t,
      Scaffold(
        body: SavedPlacesRow(
          homeAddress: null,
          workAddress: null,
          savedPlaces: const [
            SavedPlaceData(title: 'gym', type: 'gym', address: 'Street 2'),
          ],
          onUseSavedPlace: (_, {required target, customType}) {},
          onAddPlace: () {},
        ),
      ),
      viewport: const Size(402, 874),
    );
    await t.pumpAndSettle();
    final box = find.byKey(const ValueKey('home-places-box'));
    final look = t.widget<Container>(box).decoration! as BoxDecoration;
    expect(look.color, const Color(0xFFF8F8FB));
    _expectLine(t.widget<Container>(box).foregroundDecoration);
    expect(t.getSize(box).width, 402);
    // No card has a ground of its own any more.
    final own = t
        .widgetList<DecoratedBox>(
          find.descendant(of: box, matching: find.byType(DecoratedBox)),
        )
        .where((d) => (d.decoration as BoxDecoration).color != null);
    expect(own.length, lessThanOrEqualTo(1));
    // Still a finger's height.
    expect(t.getSize(box).height, greaterThanOrEqualTo(ResSize.h * 44));
    final gym = find.text(L10n.current.placeGym);
    final before = t.getRect(gym).left;
    await t.drag(box, const Offset(-120, 0));
    await t.pump();
    expect(t.getRect(gym).left, lessThan(before - 60));
    expect(t.getRect(box).left, 0);
  });

  testWidgets('Recent: the clock is a black line, no blue', (t) async {
    await pumpMoveraScreen(
      t,
      Scaffold(
        body: HomeRecentPlaces(
          addresses: const ['Street 1, Town'],
          onTap: (_) {},
        ),
      ),
      viewport: const Size(402, 874),
    );
    await t.pumpAndSettle();
    final clock = t.widget<SvgPicture>(find.byType(SvgPicture).first);
    expect(
      (clock.bytesLoader as SvgAssetLoader).assetName,
      AppAssets.clockLine,
    );
  });

  testWidgets(
    'Recent and the Plan ahead card: #F8F8FB (T12) with the thin line; '
    '"Schedule a ride" is the dark blue of the car',
    (t) async {
      await pumpMoveraScreen(
        t,
        Scaffold(
          body: Column(
            children: [
              HomeRecentPlaces(addresses: const ['Street 1'], onTap: (_) {}),
              AdvanceBookingCard(onOpenSchedule: () {}),
            ],
          ),
        ),
        viewport: const Size(402, 874),
      );
      await t.pumpAndSettle();
      for (final type in [HomeRecentPlaces, AdvanceBookingCard]) {
        final box = t
            .widgetList<Container>(
              find.descendant(
                of: find.byType(type),
                matching: find.byType(Container),
              ),
            )
            .firstWhere((c) => c.foregroundDecoration != null);
        expect(
          (box.decoration! as BoxDecoration).color,
          const Color(0xFFF8F8FB),
          reason: '$type',
        );
        _expectLine(box.foregroundDecoration);
      }
      // The white ground of the picture is the grey of the card.
      final car = t.widget<Image>(find.byType(Image));
      expect(car.color, const Color(0xFFF8F8FB));
      expect(car.colorBlendMode, BlendMode.multiply);
      final button = t.widget<Container>(
        find
            .ancestor(
              of: find.text(L10n.current.scheduleARide),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (button.decoration! as BoxDecoration).color,
        const Color(0xFF324758),
      );
      expect(
        t.widget<Text>(find.text(L10n.current.scheduleARide)).style!.color,
        Colors.white,
      );
    },
  );

  testWidgets('the ground of Apple\'s bar stands exactly behind the glass, '
      'and nowhere before it is measured', (t) async {
    addTearDown(() {
      NativeGlassTabBar.glassRect.value = null;
      NativeGlassTabBar.glassShown.value = false;
    });
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Positioned(
              left: 30,
              top: 400,
              width: 340,
              height: 83,
              child: GlassBarGround(
                origin: Offset(30, 400),
                child: SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
    final ground = find.byKey(const ValueKey('glass-bar-ground'));
    expect(ground, findsNothing);
    const glass = Rect.fromLTWH(53, 410, 296, 62);
    NativeGlassTabBar.glassRect.value = glass;
    await t.pump();
    // Measured, but today's bar covers the slot.
    expect(ground, findsNothing);
    NativeGlassTabBar.glassShown.value = true;
    await t.pump();
    expect(t.getRect(ground), glass);
    final look = t.widget<DecoratedBox>(ground).decoration as BoxDecoration;
    expect(look.color, Colors.white);
    expect(look.boxShadow, RiderLook.barShadow);
    expect(look.border!.top.color, const Color(0xFFDEE0E6));
    expect(look.border!.top.width, .7);
  });
}

/// The boxes' line: #E8E9EC, .7 pt, all round.
void _expectLine(Decoration? d) {
  final border = (d! as BoxDecoration).border!;
  expect(border.isUniform, isTrue);
  expect(border.top.color, const Color(0xFFE8E9EC));
  expect(border.top.width, .7);
}
