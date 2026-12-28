// Owner 2026-12-23 (decisions 295, 296 and 298, picture
// search-top/font-two.png): the words of the search screen.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/place_format.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  });
  tearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);

  test('the address without its postcode, and nothing else cut', () {
    for (final (whole, shown) in const [
      ('Klockarvägen 37, 151 62 Södertälje', 'Klockarvägen 37, Södertälje'),
      ('Klockarvägen 37, 15162 Södertälje', 'Klockarvägen 37, Södertälje'),
      (
        'Klockarvägen 37, 151\u00a062 Södertälje, Sweden',
        'Klockarvägen 37, Södertälje',
      ),
      ('Klockarvägen 37, SE-151 62 Södertälje', 'Klockarvägen 37, Södertälje'),
      ('Klockarvägen 37, 151 62, Södertälje', 'Klockarvägen 37, Södertälje'),
      ('12 Rue X, 69002 Lyon', '12 Rue X, Lyon'),
      ('12 Rue X, 69002 Lyon, France', '12 Rue X, Lyon'),
      ('8 Rue Y, 75015 Paris 15e', '8 Rue Y, Paris 15e'),
      ('Storgatan 5, 972 32 Luleå', 'Storgatan 5, Luleå'),
      (
        'Klockarvägen 37 – Main entrance, 151 62 Södertälje',
        'Klockarvägen 37 – Main entrance, Södertälje',
      ),
      // Not a postcode before the town: stays.
      ('Klockarvägen 37, Södertälje', 'Klockarvägen 37, Södertälje'),
      ('12345 Storgatan, Södertälje', '12345 Storgatan, Södertälje'),
      ('Hotel Nova, 12345 Grand Rue, Lyon', 'Hotel Nova, 12345 Grand Rue'),
      ('Väg 225, Nynäshamn', 'Väg 225, Nynäshamn'),
      ('Café 151 62, Södertälje', 'Café 151 62, Södertälje'),
      ('Gate 3, 151 Kvarteret', 'Gate 3, 151 Kvarteret'),
      (
        'Arlanda Terminal 5, 190 45 Stockholm-Arlanda',
        'Arlanda Terminal 5, Stockholm-Arlanda',
      ),
      ('Kajplats 101, 111 30 5th Dock', 'Kajplats 101, 111 30 5th Dock'),
      ('Centralstationen', 'Centralstationen'),
      ('151 62 Södertälje', '151 62 Södertälje'),
      ('', ''),
    ]) {
      expect(placeWithoutPostcode(whole), shown, reason: whole);
    }
  });

  Future<void> frames(WidgetTester t, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<FindingDriverController> open(
    WidgetTester t, {
    String method = 'Pay in car',
    String id = 'cash',
    Size size = const Size(402, 874),
    double text = 1,
    double price = 3,
  }) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final server = InProcessMockClient();
    server.rides['words'] = {'id': 'words', 'status': 'findingDriver'};
    AppScope.instance.ride
      ..rideId = 'words'
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..bookedPaymentMethodId = id;
    final api = ApiClient(client: server);
    final live = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(live.dispose);
    final match = FindingDriverController(realtime: live, api: api);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          theme: moveraTheme(),
          locale: Locale(L10n.current.localeName),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FindingDrivers(
            pickupAddress: 'Klockarvägen 37, 151 62 Södertälje, Sweden',
            destinationAddress: 'Arlanda Airport',
            pickupPosition: const LatLng(59.33, 18.059),
            destinationPosition: const LatLng(59.6519, 17.9186),
            rideType: 'Movera',
            price: price,
            paymentMethod: method,
            paymentMethodId: id,
            realtime: live,
            controller: match,
          ),
        ),
      ),
    );
    await frames(t);
    return match;
  }

  Future<void> leave(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 9));
  }

  final card = find.byKey(const ValueKey('search-address-card'));

  for (final (lang, id, method, meet, pay) in const [
    (
      'en',
      'cash',
      'Pay in car',
      'Meet at Klockarvägen 37, Södertälje',
      'Payment: Pay in the car',
    ),
    (
      'sv',
      'cash',
      'Pay in car',
      'Mötesplats: Klockarvägen 37, Södertälje',
      'Betalning: Betala i bilen',
    ),
    (
      'fr',
      'cash',
      'Pay in car',
      'Rendez-vous\u00a0: Klockarvägen 37, Södertälje',
      'Paiement\u00a0: Payer à bord',
    ),
    (
      'en',
      'apple',
      'Apple Pay',
      'Meet at Klockarvägen 37, Södertälje',
      'Payment: Apple Pay',
    ),
    (
      'en',
      'card:pm_1',
      'Visa •••• 4242',
      'Meet at Klockarvägen 37, Södertälje',
      'Payment: Visa •••• 4242',
    ),
  ]) {
    testWidgets('$lang $id: no postcode, no price in the card; the price in '
        'Ride details', (t) async {
      L10n.use(lang);
      await open(t, method: method, id: id);
      Finder word(String text) =>
          find.descendant(of: card, matching: find.text(text));
      expect(word(meet), findsOneWidget);
      expect(word(pay), findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.textContaining('kr')),
        findsNothing,
      );
      await t.tap(find.byKey(const ValueKey('search-more-menu')));
      await frames(t);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('ride-details-price')),
          matching: find.textContaining('kr'),
        ),
        findsOneWidget,
      );
      await leave(t);
    });
  }

  /// Every text now on the screen: words, size, weight, spacing.
  Map<String, TextStyle> texts(WidgetTester t) => {
    for (final e in find.byType(RichText).evaluate())
      if (e.renderObject case final RenderParagraph p
          when p.text.toPlainText().trim().length > 1 &&
              p.text.style?.fontFamily != 'MaterialIcons')
        p.text.toPlainText(): p.text.style!,
  };

  void tight(WidgetTester t, String when) {
    final wide = {
      for (final MapEntry(:key, :value) in texts(t).entries)
        if ((value.letterSpacing ?? 0) > 0) key: value.letterSpacing,
    };
    expect(wide, isEmpty, reason: when);
  }

  testWidgets('the sizes and spacing of the picture; no word is wide, in '
      'every state', (t) async {
    final match = await open(t, price: 259);
    tight(t, 'at rest');
    final now = texts(t);
    void is_(String words, double size, FontWeight weight, double spacing) {
      final s = now[words];
      expect(s, isNotNull, reason: '$words in ${now.keys}');
      expect(
        (s!.fontSize, s.fontWeight ?? FontWeight.w400, s.letterSpacing),
        (size, weight, spacing),
        reason: words,
      );
    }

    is_('Movera', 13, FontWeight.w500, -.1);
    is_('Stop', 12.8, FontWeight.w600, -.1);
    is_('Meet at Klockarvägen 37, Södertälje', 16, FontWeight.w700, -.45);
    is_('Payment: Pay in the car', 13, FontWeight.w500, -.1);
    is_('Safety Kit', 13.8, FontWeight.w600, -.15);
    match.debugAdvance(70);
    await frames(t);
    tight(t, 'the add money row');
    await t.ensureVisible(find.byKey(const ValueKey('raise-bid-toggle')));
    await t.tap(find.byKey(const ValueKey('raise-bid-toggle')));
    await frames(t);
    tight(t, 'the add money row, open');
    match.debugAdvance(600);
    await frames(t);
    tight(t, 'late');
    now
      ..clear()
      ..addAll(texts(t));
    is_('Still looking', 21.5, FontWeight.w700, -.65);
    is_('Cancel', 15, FontWeight.w600, -.25);
    is_('Keep searching', 15, FontWeight.w600, -.25);
    is_('No driver has accepted yet.', 14, FontWeight.w400, -.12);
    await leave(t);
  });

  testWidgets('Safety Kit: the owner\'s shield 24 high, sign and words in the '
      'middle of 119', (t) async {
    await open(t);
    final button = t.getRect(find.byKey(const ValueKey('trip-safety-button')));
    final sign = t.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('trip-safety-button')),
        matching: find.byType(Image),
      ),
    );
    final words = t.getRect(find.text('Safety Kit'));
    expect(button.size.width, closeTo(119, .6));
    expect(button.height, 48);
    expect(sign.size, const Size(20, 24));
    expect(sign.center.dy, closeTo(button.center.dy, .1));
    expect((sign.left + words.right) / 2, closeTo(button.center.dx, .1));
    await leave(t);
  });
}
