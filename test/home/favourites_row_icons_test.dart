import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart';

/// Owner 2026-12-26 ("Yes", drawing rider-tabbar-src/fav2.cjs): in the
/// favourites row of Home, Home is the thin black house of the tab bar, Work
/// the black Business bag, Add the white plus. Only this row.
const _look = 'assets/images/rider_look';

/// The drawings shown inside [place], in order.
List<(String, double?)> _drawings(WidgetTester tester, Finder place) => tester
    .widgetList<SvgPicture>(
      find.descendant(of: place, matching: find.byType(SvgPicture)),
    )
    .where((p) => p.bytesLoader is SvgAssetLoader)
    .map((p) => ((p.bytesLoader as SvgAssetLoader).assetName, p.width))
    .toList();

Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the row: thin black house and bag, white plus; a custom place '
      'keeps its pin', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: SavedPlacesRow(
          homeAddress: 'Street 1, Town',
          workAddress: null,
          savedPlaces: const [
            SavedPlaceData(title: 'gym', type: 'gym', address: 'Street 2'),
          ],
          onUseSavedPlace: (_, {required target, customType}) {},
          onAddPlace: () {},
        ),
      ),
    );
    final row = find.byType(SavedPlacesRow);
    expect(_drawings(tester, row), const [
      ('$_look/tab_home_outline.svg', 19.2),
      ('$_look/work_line.svg', 18.4),
      ('$_look/plus_white.svg', 24.0),
      ('$_look/pin.svg', 24.0),
    ]);
    final house = tester.widget<SvgPicture>(
      find.descendant(of: row, matching: find.byType(SvgPicture)).first,
    );
    expect(
      house.colorFilter,
      const ColorFilter.mode(Color(0xFF15161A), BlendMode.srcIn),
    );
  });

  // T15 (APPROVED-saved-places): its "Add location" has a plain black plus
  // now, no drawing.
  testWidgets("Home's places pop-up keeps its own Home and Work", (
    tester,
  ) async {
    await _pump(tester, const Scaffold());
    PlacesPopup.open(
      tester.element(find.byType(Scaffold)),
      places: popupPlaces(
        home: 'Street 1, Town',
        work: 'Street 2, Town',
        others: const [],
      ),
      recent: const [],
    ).ignore();
    await tester.pumpAndSettle();
    final shown = _drawings(
      tester,
      find.byType(PlacesPopup),
    ).map((d) => d.$1).toList();
    expect(shown, containsAllInOrder(['$_look/homei.svg', '$_look/work.svg']));
    expect(shown, isNot(contains('$_look/plus_white.svg')));
    expect(shown, isNot(contains('$_look/plus.svg')));
  });
}
