// Owner 2026-12-27 (APPROVED-home-sheet-up and -down): Home / Work / Add on
// one box without gaps, the clocks without blue, and the clean white ground
// behind Apple's bar. Red before: three boxes, blue clocks, no ground.
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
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
    expect(look.color, RiderLook.clearCard);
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

  testWidgets('the ground of Apple\'s bar stands exactly behind the glass, '
      'and nowhere before it is measured', (t) async {
    addTearDown(() => NativeGlassTabBar.glassRect.value = null);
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
    expect(t.getRect(ground), glass);
    final look = t.widget<DecoratedBox>(ground).decoration as BoxDecoration;
    expect(look.color, Colors.white);
    expect(look.boxShadow, RiderLook.clearEdge);
  });
}
