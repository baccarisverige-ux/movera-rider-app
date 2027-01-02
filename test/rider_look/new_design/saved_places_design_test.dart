// Owner 2027-01-02, "New rider design" section 11 (15-sparade-platser.png):
// Saved Places from the red pin. With PAIR_OUT=<folder> its picture is
// written there, to lie beside the design picture. Addresses are examples.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';

import '../../ride_selection/real_fonts.dart';
import '../look_harness.dart';
import '../pages/page_look.dart' show LookPage;
import 'design_phone.dart';

const _recent = [
  'Exempelgatan 1, 111 20 Stockholm, Sverige',
  'Centralplan 15, 111 20 Stockholm, Sverige',
  'Parkvägen 7, 111 22 Stockholm, Sverige',
  'Skolgatan 12, 111 25 Stockholm, Sverige',
  'Ringvägen 3, 111 28 Stockholm, Sverige',
  'Hamngatan 2, 111 47 Stockholm, Sverige',
];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => debugDisableShadows = false);

  testWidgets('as the picture', (t) async {
    try {
      await pumpDesign(t, LookPage('places', () => const Scaffold()));
      PlacesPopup.open(
        t.element(find.byType(Scaffold)),
        places: const [],
        recent: _recent,
      ).ignore();
      await t.pumpAndSettle();
      await precacheDrawings(t);
      await t.pump();
      await designPicture(t, 'places');
      Rect at(String key) => t.getRect(find.byKey(ValueKey(key)));
      expect(at('places-popup').bottom, closeTo(629, .5));
      final pill = at('home-top-capsule');
      expect(pill.top, closeTo(75.7, .5));
      expect(pill.right, closeTo(385.7, .5));
      expect(pill.height, 46);
      expect(
        t.widget<PremiumTopActions>(find.byType(PremiumTopActions)).placesOpen,
        isTrue,
      );
      final add = at('places-popup-add');
      expect(add.topLeft, offsetMoreOrLessEquals(const Offset(20, 138)));
      expect(add.width, closeTo(150, 1.5));
      // Rows 60 apart, the words from 68 on.
      final first = at('places-popup-recent-0');
      expect(first.top, closeTo(212, .6));
      expect(first.height, 60);
      expect(t.getRect(find.text('Exempelgatan 1')).left, 68);
      final clock = t.getRect(
        find.byKey(const ValueKey('places-popup-clock')).first,
      );
      expect(clock.left, 20);
      expect(clock.size, const Size.square(19));
      final box = t.getRect(find.byType(WhereToCard));
      expect(box.left, 20);
      expect(box.right, 382);
      expect(box.top, closeTo(538.3, .6));
      expect(find.byType(HomeCalendar), findsOneWidget);
    } finally {
      debugDisableShadows = true;
    }
  });
}
