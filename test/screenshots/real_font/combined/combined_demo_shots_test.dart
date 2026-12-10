// COMBINED-TEST (branch claude/combined-test-20261210 only): real-font
// pictures of the COMBINED_DEMO build, made from the demo's own fixtures
// (CombinedDemo), so they show what the TestFlight shows.
//
//   flutter test --update-goldens test/screenshots/real_font/combined/
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/combined_demo.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_card_story.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_wide_card.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../ride_selection/choose_ride_v38_harness.dart';
import '../../../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../../../ride_selection/real_fonts.dart';

/// The demo's categories, as CombinedDemo adds them to a zone that serves
/// Movera and Comfort.
final _served = [
  const RiderConfigCategory(id: 'economy', label: 'Movera', seats: 4, sort: 0),
  const RiderConfigCategory(
    id: 'comfort',
    label: 'Comfort',
    seats: 4,
    sort: 10,
  ),
];
final _demo = CombinedDemo.categories(_served)
  ..sort((a, b) => a.sort.compareTo(b.sort));
final _ids = [for (final c in _demo) c.id];
final _names = {for (final c in _demo) c.id: c.label};

/// The server's two quotes run through CombinedDemo.quotes and the app's
/// own contract parser: -20 % on each, a quote for every new category.
class _DemoWireQuotes implements QuoteRepository {
  final _inner = CatalogQuoteRepository();
  Map<String, RideQuote>? _all;

  Future<Map<String, RideQuote>> _load() async {
    final served = <Map<String, dynamic>>[];
    for (final id in const ['economy', 'comfort']) {
      final q = await _inner.quote(rideType: id, distanceMeters: 6200);
      served.add({
        'quoteId': 'q-$id',
        'categoryId': id,
        'total': {'amountMinor': q.totalMinor, 'currency': q.currency},
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 30))
            .toIso8601String(),
        'fareLines': [
          {
            'code': 'base',
            'amount': {'amountMinor': q.totalMinor, 'currency': q.currency},
          },
        ],
        'pickupEtaSeconds': 360,
        'tripSeconds': 1200,
      });
    }
    return {
      for (final raw in CombinedDemo.quotes(served))
        if (ApiQuoteRepository.contractQuoteOf(raw! as Map<String, dynamic>)
            case final q?)
          q.rideType: q,
    };
  }

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async {
    final all = _all ??= await _load();
    final q = all[rideType];
    if (q == null) throw QuoteCategoryNotOffered(rideType);
    return q;
  }
}

/// 12:33:10 local, so the rows' arrival clocks hold on every run.
void _pinClock() {
  final now = DateTime.now();
  var target = DateTime(now.year, now.month, now.day, 12, 33, 10);
  if (target.isAfter(now)) target = target.subtract(const Duration(days: 1));
  ServerClock.observeDateHeader(
    HttpDate.format(target.toUtc()),
    receivedAt: now,
  );
  addTearDown(ServerClock.reset);
}

void main() {
  const payInCar = FeatureFlags(enableWalletPayInCarOnly: true);

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
    // Home runs as iOS: its system text families drawn in Inter, never Ahem.
    for (final family in const [
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.SF Pro Text',
      '.SF Pro Display',
      '.SF UI Text',
      '.SF UI Display',
    ]) {
      final loader = FontLoader(family);
      for (final w in const [400, 500, 600, 700]) {
        final bytes = File('test/fonts/inter_$w.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }
    WidgetsApp.debugAllowBannerOverride = false;
  });
  tearDownAll(() => WidgetsApp.debugAllowBannerOverride = true);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_wallet_balance': CombinedDemo.walletStartKr,
    });
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    debugDisableShadows = true;
    HomeCardsSettings.debugReset();
  });

  test('the demo quotes: -20 % and every new category priced', () async {
    final quotes = _DemoWireQuotes();
    for (final id in _ids) {
      final q = await quotes.quote(rideType: id, distanceMeters: 6200);
      expect(q.discountMinor, greaterThan(0), reason: id);
      expect(q.appliedDiscount?.amount.amountMinor, q.discountMinor);
    }
    expect(
      _ids,
      containsAll(const [
        'wheelchair',
        'child_seat',
        'pet',
        'premium_electric',
        'women_for_women',
        'courier',
        'transport',
        'priority',
      ]),
    );
  });

  testWidgets('choose ride, middle stop', (tester) async {
    debugDisableShadows = false;
    _pinClock();
    await pumpV38(
      tester,
      ids: _ids,
      names: _names,
      quotes: _DemoWireQuotes(),
      flags: payInCar,
    );
    await v38JumpTo(tester, 'middle');
    await precacheShownImages(tester);
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('select-ride-badge-economy')),
      findsWidgets,
    );
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('choose_ride_discount.png'),
    );
    await v38Close(tester);
    debugDisableShadows = true;
  });

  testWidgets('choose ride, full stop, the new categories', (tester) async {
    debugDisableShadows = false;
    _pinClock();
    await pumpV38(
      tester,
      ids: _ids,
      names: _names,
      quotes: _DemoWireQuotes(),
      flags: payInCar,
    );
    await v38JumpTo(tester, 'full');
    final list = find.byKey(const ValueKey('select-ride-tile-wheelchair'));
    await tester.ensureVisible(list);
    await v38Frames(tester, 10);
    // Owner: the chosen ride always has its black frame: choose a shown one.
    await tester.tap(list);
    await v38Frames(tester, 12);
    expect(
      find.byKey(const ValueKey('select-ride-book-text-wheelchair')),
      findsOneWidget,
    );
    await precacheShownImages(tester);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('choose_ride_new_categories.png'),
    );
    await v38Close(tester);
    debugDisableShadows = true;
  });

  testWidgets('wallet half sheet from the pay row', (tester) async {
    debugDisableShadows = false;
    _pinClock();
    await pumpV38(
      tester,
      ids: _ids,
      names: _names,
      quotes: _DemoWireQuotes(),
      flags: payInCar,
    );
    await tester.tap(find.byKey(const ValueKey('select-ride-payment')));
    await v38Frames(tester, 20);
    await precacheShownImages(tester);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('wallet_half_sheet.png'),
    );
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await v38Frames(tester, 10);
    await v38Close(tester);
    debugDisableShadows = true;
  });

  testWidgets('wallet: voucher DEMO50 adds 50 kr to the 30 kr', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.reset);
    const shot = ValueKey('combined-wallet');
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            home: WalletAndPaymentsScreen(
              flags: payInCar,
              vouchers: CombinedDemo.vouchers(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, CombinedDemo.voucherCode);
    await tester.pump();
    await tester.tap(find.text('Add').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('80'), findsWidgets);
    await precacheShownImages(tester);
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('wallet_voucher.png'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('home with the story card', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    HomeCardsSettings.enabled = true;
    HomeCardsSettings.config.value = CombinedDemo.homeCards();
    HomeCardImages.provider = CombinedDemo.cardPicture;
    AppScope.instance.promotion.value = null;
    addTearDown(HomeCardImages.debugReset);
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.reset);
    const shot = ValueKey('combined-home');
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            navigatorKey: moveraNavigatorKey,
            home: const Home(),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(HomeCardStory), findsOneWidget);
    await precacheShownImages(tester);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byKey(shot), matchesGoldenFile('home_cards.png'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('receipt with the discount and the wallet part', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final receipt = ServerReceipt.tryParse(
      CombinedDemo.receipt('demo-trip', {
        'tripId': 'demo-trip',
        'total': {'amountMinor': 18900, 'currency': 'SEK'},
      }),
    )!;
    expect(receipt.moveraCredit, const Money(3780, 'SEK'));
    expect(receipt.walletPaid, const Money(3000, 'SEK'));
    const shot = ValueKey('combined-receipt');
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: shot,
            child: Scaffold(
              backgroundColor: Colors.white,
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ServerReceiptLines(
                    rideId: 'demo-trip',
                    showTotal: true,
                    loader: (_) async => receipt,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('receipt_movera_credit.png'),
    );
  });
}
