// Owner 2026-12-27 (APPROVED-account): Account is white to the top without a
// line, the name box is light and has no drawing, the small text is gone and
// the lines start under the words. Red before: all of it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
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

  testWidgets('Account: white top, light box without a drawing, fine lines', (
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
    final top = _top(t, 'Account');
    expect((top.gradient! as RiderSky).isWhite, isTrue);
    expect([top.border, top.boxShadow], [null, null]);

    expect(find.byType(RiderStickerIcon, skipOffstage: false), findsNothing);
    expect(
      find.text('Your Movera profile and account settings.'),
      findsNothing,
    );
    final card = find.byType(RiderGreyCard);
    final box = find.descendant(of: card, matching: find.byType(Material));
    expect(t.widget<Material>(box).color, RiderLook.clearCard);
    expect(t.getRect(box).left, 16);
    expect(t.getRect(box).right, 402 - 16);
    expect(
      t.getRect(box).top - RiderFixedTopPage.over(t.element(card)),
      closeTo(28 / 3, .1),
    );
    expect(t.getRect(find.text('Ada Berg')).left, closeTo(16 + 44 / 3, .1));

    final row = find.ancestor(
      of: find.text('Privacy'),
      matching: find.byType(RiderLineRow),
    );
    final line = _line(t, row, const Color(0xFFECEEF2));
    expect(line.left, t.getRect(find.text('Privacy')).left);
    expect(line.right, 402 - 16);
    expect(line.height, closeTo(.7, .01));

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
