// Owner 2026-12-27 (APPROVED-plan-your-ride, "Ok"): on Plan your ride the
// chips have the thin line icons (For me: a person, Home: the house of the
// tab bar, Work: a bag) and every Recent address has the thin clock of the
// Home sheet. Red before: coloured stickers (person, house, bag) and the
// clock with a blue quarter.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

List<String> _svgs(WidgetTester t, Finder of) => [
  for (final s in t.widgetList<SvgPicture>(
    find.descendant(of: of, matching: find.byType(SvgPicture)),
  ))
    if (s.bytesLoader is SvgAssetLoader)
      (s.bytesLoader as SvgAssetLoader).assetName,
];

int _stickers(WidgetTester t, Finder of) => t
    .widgetList(
      find.descendant(of: of, matching: find.byType(RiderStickerIcon)),
    )
    .length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    GuestRiderDraft.instance.clear();
  });

  testWidgets('chips: thin person, house and bag; recents: the thin clock', (
    t,
  ) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RoutePickerPage(
          pickupAddress: 'Klockarvägen 37, 151 62 Södertälje',
          destinationAddress: '',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.19, 17.62),
          homeAddress: 'Klockarvägen 37, 151 62 Södertälje',
          workAddress: 'Västgötagatan 10, 151 33 Södertälje',
          recent: const [
            'Jovisgatan 4, 151 72 Södertälje',
            'Klockarvägen 37, 151 62 Södertälje',
          ],
          guestBooking: Future.value(true),
          onSetFavourite: (_) async => null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await t.pumpAndSettle();

    final forMe = _key('guest-pill');
    expect(_svgs(t, forMe), ['assets/images/rider_look/line_user.svg']);
    expect(_stickers(t, forMe), 0);

    final home = _key('route-picker-chip-home');
    expect(_svgs(t, home), ['assets/images/rider_look/tab_home_outline.svg']);
    expect(_stickers(t, home), 0);

    final work = _key('route-picker-chip-work');
    expect(_svgs(t, work), ['assets/images/rider_look/line_help_bag.svg']);
    expect(_stickers(t, work), 0);

    for (final i in [0, 1]) {
      final row = _key('route-picker-recent-$i');
      expect(_svgs(t, row), ['assets/images/rider_look/clock_line.svg']);
      expect(_stickers(t, row), 0);
    }
    // The three line icons are one ink, the dark of the words.
    for (final chip in [forMe, home, work]) {
      final svg = t.widget<SvgPicture>(
        find.descendant(of: chip, matching: find.byType(SvgPicture)),
      );
      expect(
        svg.colorFilter,
        const ColorFilter.mode(Color(0xFF15161A), BlendMode.srcIn),
      );
    }
  });
}
