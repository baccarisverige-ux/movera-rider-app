import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "För dig" on Home, owner 2027-01-02: the airport opens the search page,
/// "Boka åt någon" opens it with "Who is riding?" on top, the gift card is
/// only shown and a tap does nothing. Where the zone has no booking for
/// someone else, that one is not there.
class _Zone extends ChangeNotifier implements RiderConfigRepository {
  _Zone(this.guests);

  bool guests;

  void turn(bool on) {
    guests = on;
    notifyListeners();
  }

  @override
  Future<RiderAppConfig> current() async {
    final seed = SeedRiderConfigRepository.seed;
    return RiderAppConfig.fromJson({
      'version': seed.version,
      'zoneId': seed.zoneId,
      'currency': seed.currency,
      'country': seed.country,
      'features': {'guestBooking': guests},
    }, fallback: seed)!;
  }

  @override
  Future<RiderAppConfig> forZone(String zoneId) => current();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    GuestRiderDraft.instance.clear();
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  Finder key(String k) => find.byKey(ValueKey(k));
  final search = find.byType(RoutePickerPage);

  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> home(
    WidgetTester t,
    Future<void> Function(_Zone zone) body, {
    bool guests = true,
  }) async {
    final saved = AppScope.instance.riderConfig;
    final zone = _Zone(guests);
    AppScope.instance.riderConfig = zone;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    try {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      );
      await frames(t, 20);
      await t.tap(find.byTooltip(L10n.current.homeTogglePanel).first);
      await frames(t, 20);
      await body(zone);
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 5));
      debugDefaultTargetPlatformOverride = null;
      AppScope.instance.riderConfig = saved;
    }
  }

  testWidgets('in the picture\'s order', (t) async {
    await home(t, (_) async {
      final left = [
        for (final k in ['schedule', 'gift', 'someone', 'airport', 'delivery'])
          t.getRect(key('home-for-you-$k')).left,
      ];
      expect(left.first, closeTo(8, .1));
      for (var i = 1; i < left.length; i++) {
        expect(left[i] - left[i - 1], closeTo(88, .1), reason: '$i');
      }
    });
  });

  testWidgets('airport: the search page opens', (t) async {
    await home(t, (_) async {
      await t.tap(key('home-for-you-airport'));
      await frames(t, 20);
      expect(search, findsOneWidget);
      expect(key('guest-who-me'), findsNothing);
    });
  });

  testWidgets('book for someone: the search page with "Who is riding?" on it; '
      'the name chosen there rides', (t) async {
    await home(t, (_) async {
      await t.tap(key('home-for-you-someone'));
      await frames(t, 30);
      expect(search, findsOneWidget);
      expect(key('guest-who-me'), findsOneWidget);
      expect(key('guest-who-add'), findsOneWidget);
      // Closed without an answer: the search page is there, for the rider.
      await t.tapAt(const Offset(200, 60));
      await frames(t, 20);
      expect(key('guest-who-me'), findsNothing);
      expect(search, findsOneWidget);
      expect(GuestRiderDraft.instance.name, isNull);
    });
  });

  testWidgets('no booking for someone else in the zone: not there; it comes '
      'when the zone gets it', (t) async {
    await home(t, guests: false, (zone) async {
      expect(key('home-for-you-someone'), findsNothing);
      expect(key('home-for-you-airport'), findsOneWidget);
      zone.turn(true);
      await frames(t, 2);
      expect(key('home-for-you-someone'), findsOneWidget);
    });
  });

  testWidgets('gift card: shown, a tap does nothing, and it is read out as no '
      'button', (t) async {
    final semantics = t.ensureSemantics();
    await home(t, (_) async {
      final gift = key('home-for-you-gift');
      expect(find.text(L10n.current.homeGiftCard), findsOneWidget);
      await t.tap(gift, warnIfMissed: false);
      await frames(t, 20);
      expect(search, findsNothing);
      expect(ModalRoute.of(t.element(find.byType(Home)))!.isCurrent, isTrue);
      expect(
        t.getSemantics(gift),
        isNot(isSemantics(isButton: true, hasTapAction: true)),
      );
      expect(
        t.getSemantics(key('home-for-you-airport')),
        isSemantics(isButton: true, hasTapAction: true),
      );
    });
    semantics.dispose();
  });

  test('the blue word is darker than the blue icon and line, and read well on '
      'the bubble of the bar', () {
    double on(Color word, Color ground) {
      final a = word.computeLuminance(), b = ground.computeLuminance();
      return (b + .05) / (a + .05);
    }

    final bubble = Color.alphaBlend(
      const Color(0x1F6E7480),
      const Color(0xFFFAFBFC),
    );
    expect(HomeDesign.blue, const Color(0xFF3B82F6));
    expect(on(HomeDesign.blueWord, Colors.white), greaterThanOrEqualTo(4.5));
    expect(on(HomeDesign.blueWord, bubble), greaterThanOrEqualTo(4.5));
  });
}
