// Was account_clean_27_dec_test.dart. The pages inside Account and Help keep
// the fixed top of 2026-12-24. Account itself has the calm top and the white
// cards since 2027-01-02: its sizes are in
// test/rider_look/new_design/konto_design_test.dart; what the owner's Account
// of 2026-12-27 asked for and is still true is checked here.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

BoxDecoration _top(WidgetTester t, String title) =>
    t
            .widget<Container>(
              find
                  .ancestor(
                    of: find.text(title),
                    matching: find.byType(Container),
                  )
                  .last,
            )
            .decoration!
        as BoxDecoration;

Rect _line(WidgetTester t, Finder row, Color color) => t.getRect(
  find.descendant(
    of: row,
    matching: find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == color,
    ),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Account: white top without a line, a light box without a '
      'drawing, no small text, fine lines; the page goes under the top', (
    t,
  ) async {
    final profile = ProfileController(
      store: ProfileRepository(storageKey: 'clean'),
    );
    await profile.update(
      RiderProfileData.defaults().copyWith(name: 'Ada Berg'),
    );
    await pumpMoveraScreen(
      t,
      AccountHomePage(controller: profile),
      // Low, so that the page can slide under its top.
      viewport: const Size(402, 500),
    );
    await t.pump(const Duration(milliseconds: 300));
    final top = find.ancestor(
      of: find.text('Account'),
      matching: find.byType(ColoredBox),
    );
    expect(t.widget<ColoredBox>(top.first).color, Colors.white);
    final edge = find.byKey(RiderCalmTopPage.lineKey);
    expect(t.widget<Opacity>(edge).opacity, 0);

    expect(find.byType(RiderStickerIcon, skipOffstage: false), findsNothing);
    expect(
      find.text('Your Movera profile and account settings.'),
      findsNothing,
    );
    final card = find.ancestor(
      of: find.text('Ada Berg'),
      matching: find.byType(RiderSilverCard),
    );
    expect(card, findsOneWidget);
    // The words start inside the box, all on one edge.
    final name = t.getRect(find.text('Ada Berg')).left;
    expect(name, greaterThan(RiderSilverCard.side + 10));

    final row = find.ancestor(
      of: find.text('Privacy'),
      matching: find.byType(RiderLineRow),
    );
    final line = _line(t, row, RiderLineRow.fineLine);
    expect(line.left, closeTo(t.getRect(find.text('Privacy')).left, .1));
    expect(line.height, lessThanOrEqualTo(1));

    // The page slides under the white top: the title stays alone there.
    await t.drag(find.byType(ListView), const Offset(0, -120));
    await t.pump();
    expect(find.text('Ada Berg').hitTestable(), findsNothing);
    expect(find.text('Account').hitTestable(), findsOneWidget);
  });

  testWidgets('every other fixed top and line row keep their look', (t) async {
    await pumpMoveraScreen(
      t,
      RiderFixedTopPage(
        title: 'Other',
        backLabel: 'Back',
        onBack: () {},
        child: const Padding(
          padding: EdgeInsets.only(top: 200),
          child: Column(children: [RiderLineRow(title: 'Row')]),
        ),
      ),
      viewport: const Size(402, 874),
    );
    await t.pump(const Duration(milliseconds: 300));
    final top = _top(t, 'Other');
    expect((top.gradient! as RiderSky).isWhite, isFalse);
    expect(top.border, isNotNull);
    expect(top.boxShadow, isNotEmpty);
    final line = _line(t, find.byType(RiderLineRow), RiderLook.line);
    expect(line.left, 16);
    expect(line.height, 1);
  });
}
