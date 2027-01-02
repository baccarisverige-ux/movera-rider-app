// The new rider design (owner 2027-01-02), sections 3 and 4: Search "Plan
// your ride" (05-search.png) and "Who is riding?" (06-vem-aker.png). Every
// place here is made up. With PAIR_OUT=<folder> the phone's own pictures are
// written there too.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_route_location_badge.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ride_selection/real_fonts.dart';
import '../look_harness.dart';

const _recents = [
  'Exempelgatan 1, 111 11 Stockholm',
  'Exempelplan 15, 111 11 Stockholm',
  'Exempelgatan 12, 111 11 Stockholm',
  'Exempelvägen 8, 111 11 Stockholm',
  'Exempelgatan 3, 111 11 Stockholm',
  'Exempelgatan 20, 111 11 Stockholm',
  'Exempelvägen 5, 111 11 Stockholm',
  'Exempelvägen 6, 111 11 Stockholm',
];

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _picture(WidgetTester tester, String name) async {
  final out = Platform.environment['PAIR_OUT'];
  if (out == null) return;
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _open(
  WidgetTester tester, {
  String lang = 'sv',
  Size size = const Size(402, 874),
  double text = 1,
}) async {
  L10n.use(lang);
  tester.view
    ..devicePixelRatio = 3
    ..physicalSize = size * 3
    ..padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3)
    ..viewPadding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(lang),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: RoutePickerPage(
        pickupAddress: _recents.first,
        destinationAddress: '',
        stops: const [],
        stopsSupported: true,
        initialField: 'destination',
        capture: EarlyInputCapture(),
        here: null,
        homeAddress: null,
        workAddress: null,
        savedPlaces: const [],
        recent: _recents,
        guestBooking: Future.value(true),
        onSetFavourite: (_) async => null,
        onPickOnMap: ({required pickup, required address}) async => null,
        onFinish: (_) async => null,
      ),
    ),
  );
  await tester.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await precacheDrawings(tester);
  await tester.pumpAndSettle();
}

Future<void> _openWho(WidgetTester tester) async {
  await tester.tap(_key('guest-pill'));
  await tester.pumpAndSettle();
  await precacheDrawings(tester);
  await tester.runAsync(
    () => precacheImage(
      tester.widget<Image>(_key('guest-who-face')).image,
      tester.element(_key('guest-who-face')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
    GuestRiderDraft.instance.clear();
    GuestNames.instance.clearForTest();
  });
  tearDown(() => L10n.use('en'));

  testWidgets('pictures beside 05 and 06', (tester) async {
    debugDisableShadows = false;
    await _open(tester);
    await _picture(tester, 'search');
    await _openWho(tester);
    await _picture(tester, 'vem-aker');
    debugDisableShadows = true;
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  final phones = TargetPlatformVariant.only(TargetPlatform.iOS);

  testWidgets('the box: flat dots and the blue pin on its map', (tester) async {
    await _open(tester);
    // Both dots one colour and 11 points, on one vertical line.
    for (final name in ['pickup', 'destination']) {
      final dot = find.descendant(
        of: _key('route-picker-dot-$name'),
        matching: find.byType(Container),
      );
      expect(dot, findsOneWidget, reason: name);
      expect(tester.getSize(dot), const Size.square(11), reason: name);
      expect(tester.getCenter(dot).dx, moreOrLessEquals(32.6, epsilon: .1));
    }
    final badge = find.byType(PremiumRouteLocationBadge);
    expect(tester.getSize(badge), const Size.square(38));
    expect(PremiumRouteLocationBadge.color, const Color(0xFF1769E8));
    // No red pin is left in the box.
    expect(
      find.descendant(of: badge, matching: find.byType(RiderStickerIcon)),
      findsNothing,
    );
  }, variant: phones);

  testWidgets('the blue pin is the pickup row\'s too', (tester) async {
    await _open(tester);
    await tester.tap(_key('route-picker-field-pickup'));
    await tester.pumpAndSettle();
    final badge = find.descendant(
      of: _key('route-picker-row-pickup'),
      matching: find.byType(PremiumRouteLocationBadge),
    );
    expect(badge, findsOneWidget);
  }, variant: phones);

  testWidgets('the clocks are 11 % smaller, on the same centre', (
    tester,
  ) async {
    await _open(tester);
    final room = _key('route-picker-recent-clock').first;
    final clock = find.descendant(of: room, matching: find.byType(SvgPicture));
    expect(tester.getSize(room), const Size.square(24));
    expect(
      tester.getSize(clock).width,
      moreOrLessEquals(92 / 3 * .89, epsilon: .01),
    );
    expect(
      (tester.getCenter(clock) - tester.getCenter(room)).distance,
      lessThan(.01),
    );
  }, variant: phones);

  testWidgets('Who is riding?: the face, the plus, and a guest\'s letter', (
    tester,
  ) async {
    GuestRiderDraft.instance.choose('Exempel Person');
    await _open(tester);
    await _openWho(tester);
    final face = tester.getRect(_key('guest-who-face'));
    final plus = tester.getRect(_key('guest-who-plus'));
    expect(face.width, moreOrLessEquals(21.6, epsilon: .01));
    expect(face.center.dx, moreOrLessEquals(38, epsilon: .01));
    expect(plus.width, moreOrLessEquals(41 / 3, epsilon: .01));
    expect(plus.center.dx, moreOrLessEquals(38, epsilon: .01));
    expect(
      find.descendant(of: _key('guest-who-me'), matching: find.byType(Text)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _key('guest-who-guest'), matching: find.text('E')),
      findsOneWidget,
    );
    await _picture(tester, 'vem-aker-guest');
  }, variant: phones);

  for (final (lang, size, text) in const [
    ('sv', Size(320, 568), 2.0),
    ('en', Size(320, 568), 2.0),
    ('fr', Size(320, 568), 2.0),
    ('fr', Size(402, 874), 1.0),
  ]) {
    testWidgets('$lang, ${size.width.round()} wide, text $text: no break', (
      tester,
    ) async {
      await _open(tester, lang: lang, size: size, text: text);
      expect(tester.takeException(), isNull);
      await _picture(tester, 'search-$lang-${size.width.round()}-x$text');
      await tester.ensureVisible(_key('guest-pill'));
      await _openWho(tester);
      expect(tester.takeException(), isNull);
      await _picture(tester, 'vem-aker-$lang-${size.width.round()}-x$text');
    }, variant: phones);
  }
}
