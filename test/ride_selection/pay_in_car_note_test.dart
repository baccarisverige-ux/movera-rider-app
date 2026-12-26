// Owner 2026-12-23 (decisions 248 to 252): a ride paid in the car. The
// button says "Confirm" without the word pay, the map zooms out, the booking
// is sent at once, and over the searching screen stands how one pays.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_card_film.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_in_car_note.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/paid_in_car.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/wallet_pay_flow_harness.dart';
import '../fixtures/pay_card_words.dart';
import '../fixtures/set_pickup_spot_stand.dart';
import 'real_fonts.dart';

typedef _Open = ({FindingDriverController match, _Realtime live});
BuildContext? _here;
const _pay = 'Pay the driver after the ride, with card, phone or cash.';

/// The words under a picture, also those with the small card and cash.
Finder _line(String words) =>
    words == _pay ? payCardWords(words) : find.text(words);

final _note = find.byKey(const ValueKey('pay-in-car-note'));
final _go = find.byKey(const ValueKey('pay-in-car-note-continue'));
final _searching = find.byKey(const ValueKey('held-searching'));

class _Quotes implements QuoteRepository {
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
  }) async => RideQuote(
    id: 'quote-$rideType',
    rideType: rideType,
    totalMinor: 25900,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    signedPayload: 'signature',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
    // Read once in real time, before a test's own clock asks for them.
    await GlobePictures.load();
  });
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('only what is paid in the car, all of it', () {
    expect(paidInCar('cash'), isTrue);
    expect(paidInCar('cash', walletMinor: 100), isFalse);
    for (final other in [
      'wallet',
      'card:x',
      'cards',
      'apple',
      'google',
      null,
    ]) {
      expect(paidInCar(other), isFalse, reason: '$other');
    }
  });

  group('which pictures', () {
    List<String> titles(String? method, {int wallet = 0, int pay = 25900}) => [
      for (final slide in PayInCarNote.storyFor(
        method,
        walletMinor: wallet,
        payMinor: pay,
      ))
        slide.title(lookupAppLocalizations(const Locale('en'))),
    ];
    const plate = 'Check the plate';
    const ready = "You're all set";
    const app = [
      'card:pm_visa',
      'cards',
      'apple',
      'google',
      'wallet',
      'klarna',
      'revolut_pay',
      'link',
    ];

    test('by how the ride is paid', () {
      expect(titles('cash'), ['Pay in the car', plate]);
      for (final method in app) {
        expect(titles(method), [ready, plate], reason: method);
      }
      expect(titles('cash', wallet: 25900), [ready, plate]);
      // A part by the wallet, the rest to the driver: neither is true.
      expect(titles('cash', wallet: 5000), [plate]);
      expect(titles('cash', pay: 0), [plate]);
      expect(titles('apple', pay: 0), [plate]);
      expect(titles(null), [plate]);
      expect(titles('something new'), [plate]);
    });

    test('paid in the app: never a word about paying in the car', () {
      for (final lang in ['en', 'sv', 'fr']) {
        final l10n = lookupAppLocalizations(Locale(lang));
        for (final method in app) {
          for (final slide in PayInCarNote.storyFor(method, payMinor: 25900)) {
            final said = '${slide.title(l10n)} ${slide.text(l10n)}';
            for (final words in [
              l10n.payInCarInfoTitle,
              l10n.payCash,
              l10n.payInCarNoteBody,
            ]) {
              expect(said, isNot(contains(words)), reason: '$lang $method');
            }
            expect(
              said,
              isNot(
                matches(
                  RegExp(
                    r"\bpay|\bpaid|in the car|betala|i bilen|pay(er|ez)|à bord|espèces|kontant|\bcash",
                    caseSensitive: false,
                  ),
                ),
              ),
              reason: '$lang $method',
            );
          }
        }
      }
    });
  });

  Future<void> book(
    WidgetTester tester,
    WalletBooking booking, {
    String brand = 'cash',
    int wait = 30,
    Future<void> Function()? atPickup,
  }) async {
    final s = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
          ),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: _Quotes(),
      flags: const FeatureFlags(),
      savedCards: SavedCardsController(store: MemorySavedCardsStore(const [])),
    );
    await tester.runAsync(s.loadSavedCards);
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(s.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Arlanda Airport',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.6519, 17.9186),
          selection: s,
          booking: booking,
        ),
      ),
    );
    await settle(tester, 5);
    s.setZonePaymentMethods(const ['cash', 'card', 'apple_pay', 'google_pay']);
    s.selectPaymentByBrand(brand);
    await tester.pump();
    await tester.tap(find.text('Select Movera'));
    await settle(tester, 28);
    await atPickup?.call();
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await settle(tester, wait);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
  }

  testWidgets('sent at once under the zoomed-out map; the note over the '
      'searching screen; I understand leaves the whole screen', (tester) async {
    final booking = _Books();
    await book(tester, booking, wait: 2);
    expect(booking.posts, ['POST:cash'], reason: 'nothing waits');
    await settle(tester, 28);
    expect(find.byType(FindingDrivers), findsOneWidget);
    expect(_note.hitTestable(), findsOneWidget);
    expect(find.text('Pay in the car'), findsWidgets);
    expect(_line(_pay), findsOneWidget);
    expect(
      find.descendant(of: _note, matching: find.textContaining('kr')),
      findsNothing,
      reason: 'no price',
    );
    final safety = find.text('Safety Kit').hitTestable();
    expect(safety, findsNothing);
    await tester.tap(_go);
    // At once, also while it goes.
    await tester.pump();
    expect(safety, findsOneWidget);
    await settle(tester, 6);
    expect(_note, findsNothing);
    expect(safety, findsOneWidget);
    expect(booking.posts, hasLength(1));
    await leave(tester);
  });

  testWidgets('the moving drawings are read while the rider sets the pickup, '
      'so the first card has them', (tester) async {
    PayInCarNote.forgetDrawings();
    // A read an earlier test left behind never ends in this one's clock.
    rootBundle.clear();
    await book(
      tester,
      _Books(),
      atPickup: () async {
        for (var i = 0; i < 60 && !PayInCarNote.drawingsRead; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        expect(PayInCarNote.drawingsRead, isTrue);
      },
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PayScenePainter,
      ),
      findsOneWidget,
    );
    await leave(tester);
  });

  testWidgets('the zoomed-out searching look stands while it is booked', (
    tester,
  ) async {
    final gate = Completer<void>();
    final booking = _Books(gate.future);
    await book(tester, booking, wait: 3);
    expect(booking.posts, ['POST:cash']);
    expect(_searching, findsOneWidget);
    expect(_note, findsNothing, reason: 'not before the booking is there');
    gate.complete();
    await settle(tester, 20);
    expect(_note, findsOneWidget);
    await leave(tester);
  });

  testWidgets('refused by the server: never shown', (tester) async {
    await book(tester, WalletBooking([Exception('refused')]));
    expect(_note, findsNothing);
    expect(find.byType(FindingDrivers), findsNothing);
    expect(find.text('Select Movera'), findsOneWidget);
    await leave(tester);
  });

  Future<void> onIphone(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('Apple Pay: its own two pictures, once the ride is searching', (
    tester,
  ) async {
    await onIphone(() async {
      final gate = Completer<void>();
      final booking = _Books(gate.future);
      await book(tester, booking, brand: 'apple');
      expect(booking.posts, ['POST:apple']);
      expect(_note, findsNothing, reason: 'the payment is not over');
      gate.complete();
      await settle(tester, 20);
      expect(find.byType(FindingDrivers), findsOneWidget);
      expect(_note, findsOneWidget);
      expect(find.text("You're all set"), findsOneWidget);
      expect(find.text('Check the plate'), findsOneWidget);
      expect(_line(_pay), findsNothing);
      await tester.tap(_go);
      await settle(tester, 5);
      expect(_note, findsNothing);
      await leave(tester);
    });
  });

  testWidgets('the card is refused: none', (tester) async {
    await onIphone(() async {
      final booking = WalletBooking([walletRefusal('payment_declined')]);
      await book(tester, booking, brand: 'apple');
      expect(booking.posts, hasLength(1));
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      expect(_note, findsNothing);
      await leave(tester);
    });
  });

  group('over the searching screen', () {
    Future<_Open> open(
      WidgetTester tester, {
      bool note = true,
      String method = 'cash',
      bool still = false,
      bool spoken = false,
      Size size = const Size(402, 874),
      double text = 1,
      Locale? locale,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final live = _Realtime();
      addTearDown(live.dispose);
      FindingDriverController.active = null;
      AppScope.instance.ride
        ..rideId = 'ride-1'
        ..status = RideStatus.findingDriver
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null;
      final match = FindingDriverController(realtime: live);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorObservers: [HomeHistoryObserver()],
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
              accessibleNavigation: spoken,
            ),
            child: child!,
          ),
          home: FindingDrivers(
            pickupAddress: 'Klockarvägen 37',
            destinationAddress: 'Arlanda',
            pickupPosition: pickupHome,
            destinationPosition: const LatLng(59.65, 17.91),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Pay in car',
            paymentMethodId: 'cash',
            controller: match,
            realtime: live,
            story: note
                ? PayInCarNote.storyFor(method, payMinor: 25900)
                : const [],
          ),
        ),
      );
      await settle(tester, 6);
      return (match: match, live: live);
    }

    testWidgets('not on a restored ride (nobody asks for it)', (tester) async {
      await open(tester, note: false);
      expect(_note, findsNothing);
      await leave(tester);
    });

    for (final (how, close) in <(String, Future<void> Function(WidgetTester))>[
      ('a tap outside', (t) => t.tapAt(const Offset(200, 40))),
      ('a swipe', (t) => t.drag(_note, const Offset(0, 200))),
      (
        'Android back',
        (t) async {
          await t.binding.handlePopRoute();
        },
      ),
    ]) {
      // Owner 2026-12-24 (the big card): "closes only with I understand".
      testWidgets('$how does not close it, only I understand does', (
        tester,
      ) async {
        await open(tester);
        expect(_note, findsOneWidget);
        await close(tester);
        await settle(tester, 8);
        expect(_note, findsOneWidget);
        expect(find.byType(FindingDrivers), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text('Safety Kit').hitTestable(), findsNothing);
        await tester.tap(_go);
        await settle(tester, 8);
        expect(_note, findsNothing);
        expect(find.byType(FindingDrivers), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text('Safety Kit').hitTestable(), findsOneWidget);
        await leave(tester);
      });
    }

    RideRealtimeEvent event(RideStatus status) => RideRealtimeEvent(
      tripId: 'ride-1',
      status: status,
      sequence: 2,
      version: 2,
      driver: status.isMatched
          ? const MatchedDriver(id: 'd', firstName: 'Ali')
          : null,
      serverTime: DateTime.utc(2027),
    );

    for (final (what, happens) in <(String, void Function(_Open))>[
      (
        'a driver is found',
        (o) => o.live.c.add(event(RideStatus.driverAssigned)),
      ),
      ('the search ends', (o) => o.live.c.add(event(RideStatus.noDriverFound))),
      (
        'the price changes',
        (o) {
          o.match.adoptRouteChange(
            o.match.ownershipSnapshot!.copyWith(price: 300),
          );
          o.match.debugAdvance(1);
        },
      ),
      (
        'another window opens over the screen',
        (o) => showDialog<void>(
          context: _here!,
          builder: (_) => const AlertDialog(title: Text('other')),
        ),
      ),
    ]) {
      testWidgets('$what: it closes by itself', (tester) async {
        final it = await open(tester);
        expect(_note, findsOneWidget);
        _here = tester.element(find.byType(FindingDrivers));
        happens(it);
        await settle(tester, 9);
        expect(_note, findsNothing);
        await leave(tester);
      });
    }

    double bar(WidgetTester t, int i) => t
        .widget<FractionallySizedBox>(
          find.byKey(ValueKey('pay-in-car-note-bar-$i')),
        )
        .widthFactor!;
    double seen(WidgetTester t, String words) => t
        .renderObject<RenderAnimatedOpacity>(
          find
              .ancestor(of: _line(words), matching: find.byType(FadeTransition))
              .first,
        )
        .opacity
        .value;
    const nothing = 'Pay the driver after the ride, with card, phone or cash.';
    const plate = 'Make sure the number plate is the same as in the app.';

    testWidgets('a story: 3 seconds a picture, the old words gone before the '
        'new come, round and round until I understand', (tester) async {
      await open(tester);
      expect(bar(tester, 0), inExclusiveRange(0, .3));
      expect(bar(tester, 1), 0);
      expect(seen(tester, nothing), 1);
      expect(seen(tester, plate), 0);
      var changed = false;
      for (var i = 0; i < 200 && !changed; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        final (old, next) = (seen(tester, nothing), seen(tester, plate));
        expect(math.min(old, next), lessThan(.05));
        changed = next == 1;
      }
      expect(changed, isTrue);
      // The dot of the picture that stands fills up, the other is grey.
      expect(bar(tester, 0), 0);
      expect(bar(tester, 1), greaterThan(0));
      expect(find.text('Check the plate'), findsOneWidget);
      await settle(tester, 20);
      expect(seen(tester, plate), 1);
      // Then the first again; it never goes by itself.
      await settle(tester, 13);
      expect(seen(tester, nothing), 1);
      await settle(tester, 30);
      expect(seen(tester, plate), 1);
      await settle(tester, 100);
      expect(_note, findsOneWidget);
      await tester.tap(_go);
      await settle(tester, 8);
      expect(_note, findsNothing);
      expect(find.text('Safety Kit').hitTestable(), findsOneWidget);
      await leave(tester);
    });

    testWidgets('right half on, left half back; a finger held down stops it; '
        'I understand takes all away', (tester) async {
      await open(tester);
      await tester.tapAt(const Offset(320, 500));
      await settle(tester, 8);
      expect(seen(tester, plate), 1);
      await tester.tapAt(const Offset(80, 500));
      await settle(tester, 8);
      expect(seen(tester, nothing), 1);
      final finger = await tester.startGesture(const Offset(320, 500));
      await tester.pump(const Duration(milliseconds: 50));
      final at = bar(tester, 0);
      await settle(tester, 60);
      expect(bar(tester, 0), closeTo(at, .02));
      await finger.up(timeStamp: const Duration(seconds: 6));
      await settle(tester, 5);
      expect(seen(tester, nothing), 1, reason: 'held, not tapped');
      expect(bar(tester, 0), greaterThan(at));
      await tester.tap(_go);
      await settle(tester, 5);
      expect(_note, findsNothing);
      await leave(tester);
    });

    for (final (name, size, text, lang) in const [
      ('402', Size(402, 874), 1.0, 'en'),
      ('320', Size(320, 568), 1.0, 'en'),
      ('large_text', Size(402, 874), 2.0, 'sv'),
      ('app', Size(402, 874), 1.0, 'en'),
      ('app_320', Size(320, 568), 1.0, 'fr'),
      ('sv', Size(402, 874), 1.0, 'sv'),
      ('app_fr', Size(402, 874), 1.0, 'fr'),
    ]) {
      testWidgets('as the picture: $name', (tester) async {
        L10n.use(lang);
        final story = PayInCarNote.storyFor(
          name.startsWith('app') ? 'card:pm_visa' : 'cash',
          payMinor: 25900,
        );
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        if (size.width == 402) {
          tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
        }
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(text),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Scaffold(
              backgroundColor: const Color(0xFFF0F2EF),
              body: PayInCarNote(open: ValueNotifier(true), slides: story),
            ),
          ),
        );
        await tester.runAsync(() async {
          for (final asset in [
            for (final slide in story) slide.picture.asset,
            RiderSticker.card.asset,
            RiderSticker.cash.asset,
          ]) {
            final loader = SvgAssetLoader(asset);
            await svg.cache.putIfAbsent(
              loader.cacheKey(null),
              () => loader.loadBytes(null),
            );
          }
        });
        await tester.pump();
        if (name == '402') {
          expect(
            tester.getRect(_note),
            rectMoreOrLessEquals(
              // big1.cjs: from side to side, 515.3 high, at the foot.
              const Rect.fromLTWH(0, 1076 / 3, 402, 1546 / 3),
              epsilon: 1,
            ),
          );
          // Owner 2026-12-24, clean: the black round main button, 20 from the
          // sides (it was a blue bar over the whole foot).
          final go = tester.getRect(_go);
          expect(go.left, 20);
          expect(go.right, 402 - 20);
          expect(go.height, closeTo(164 / 3, .1));
          final style = tester.widget<FilledButton>(_go).style!;
          expect(style.backgroundColor!.resolve({}), RiderLook.ink);
          expect(style.shape!.resolve({}), const StadiumBorder());
          expect(
            tester.getRect(find.text('Pay in the car')).top,
            closeTo((1076 + 912) / 3, 1),
          );
          expect(
            tester.getRect(_line(_pay)).top,
            closeTo((1076 + 1016) / 3, 1),
          );
          expect(tester.getRect(_line(_pay)).height, closeTo(44, 1));
          expect(find.text('I understand'), findsOneWidget);
        }
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('goldens/pay_in_car_note_${name}_1.png'),
        );
        await tester.tapAt(Offset(size.width * .75, size.height * .6));
        await settle(tester, 4);
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('goldens/pay_in_car_note_${name}_2.png'),
        );
        await leave(tester);
      });
    }

    testWidgets('an unknown way to pay: only the plate, no dots, it stands '
        'until I understand', (tester) async {
      await open(tester, method: 'something new');
      expect(seen(tester, plate), 1);
      expect(_line(nothing), findsNothing);
      expect(find.byKey(const ValueKey('pay-in-car-note-bar-0')), findsNothing);
      await settle(tester, 100);
      expect(_note, findsOneWidget);
      expect(seen(tester, plate), 1);
      await tester.tap(_go);
      await settle(tester, 8);
      expect(_note, findsNothing);
      await leave(tester);
    });

    testWidgets('a screen reader: no clock, it waits for I understand', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, spoken: true);
      await settle(tester, 100);
      expect(_note, findsOneWidget);
      expect(find.bySemanticsLabel(nothing), findsOneWidget);
      expect(find.bySemanticsLabel(plate), findsNothing);
      expect(find.bySemanticsLabel('Safety Kit'), findsNothing);
      await tester.tap(_go);
      await settle(tester, 5);
      expect(_note, findsNothing);
      semantics.dispose();
      await leave(tester);
    });

    testWidgets('reduce motion: there at once, gone at once', (tester) async {
      await open(tester, still: true);
      await settle(tester, 100);
      final at = tester.getRect(_note);
      expect(at.left, closeTo(0, .01));
      expect(at.right, closeTo(402, .01));
      expect(at.bottom, closeTo(874, .01));
      await tester.tap(_go);
      await tester.pump();
      await tester.pump();
      expect(_note, findsNothing);
      await leave(tester);
    });

    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 2.0),
      (Size(402, 874), 3.0),
      (Size(844, 390), 1.0),
    ]) {
      for (final lang in ['en', 'sv', 'fr']) {
        testWidgets('$size text $text $lang: the button always seen, the '
            'text can be read', (tester) async {
          L10n.use(lang);
          await open(tester, size: size, text: text, locale: Locale(lang));
          final screen = Offset.zero & size;
          for (final f in [_note, _go]) {
            final box = tester.getRect(f);
            expect(screen.expandToInclude(box), screen, reason: '$box');
          }
          expect(_go.hitTestable(), findsOneWidget);
          final body = payCardWords(L10n.current.payInCarNoteBody);
          Scrollable.of(tester.element(body)).position.jumpTo(
            Scrollable.of(tester.element(body)).position.maxScrollExtent,
          );
          await tester.pump();
          expect(
            tester.getRect(body).bottom,
            lessThanOrEqualTo(tester.getRect(_go).top + .1),
          );
          expect(tester.takeException(), isNull);
          await leave(tester);
        });
      }
    }
  });

  group('the button', () {
    late GeolocatorPlatform before;
    setUp(() {
      before = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = HereGeolocator(pickupHome);
    });
    tearDown(() => GeolocatorPlatform.instance = before);

    for (final (lang, word) in [
      ('en', 'Confirm'),
      ('sv', 'Bekräfta'),
      ('fr', 'Confirmer'),
    ]) {
      testWidgets('$lang: $word, and with a new price', (tester) async {
        L10n.use(lang);
        final stand = SpotStand(tester)
          ..newPrice = (_) =>
              const SetPickupFare(totalKr: 165, quoteId: 'q2', lockMeters: 0);
        await stand.open(
          locale: Locale(lang),
          fare: const SetPickupFare(totalKr: 150, quoteId: 'q1'),
        );
        final button = find.byKey(const ValueKey('set-pickup-confirm'));
        String said() => find
            .descendant(of: button, matching: find.byType(RichText))
            .evaluate()
            .map((e) => (e.widget as RichText).text.toPlainText())
            .join()
            .replaceAll('\u00a0', ' ');
        expect(said(), word);
        await stand.startDrag(north: 400);
        await stand.endDrag();
        await stand.settle(20);
        expect(said(), '$word · 165,00 kr');
        await stand.close();
      });
    }

    for (final (brand, wallet) in [('apple', 0.0), ('cash', 50.0)]) {
      testWidgets('$brand, wallet $wallet: as it was', (tester) async {
        final stand = SpotStand(tester);
        await stand.open(
          fare: SetPickupFare(totalKr: 150, walletKr: wallet, quoteId: 'q1'),
          payment: SetPickupPayment(brand: brand, name: brand, detail: ''),
        );
        expect(find.text('Confirm and pay'), findsOneWidget);
        await stand.close();
      });
    }
  });
}

/// The server's answer: the ride, once [gate] is open.
class _Books extends WalletBooking {
  _Books([this.gate]) : super([]);
  final Future<void>? gate;

  @override
  Future<String> submitFinding({
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required String rideType,
    required double price,
    required String paymentMethod,
    String? quoteId,
    String? quoteSignedPayload,
    DateTime? quoteExpiresAt,
    int? quoteTotalMinor,
    String quoteCurrency = 'SEK',
    String? rideTypeLabel,
    String? paymentMethodLabel,
    RideNotes notes = RideNotes.empty,
    List<RouteStop> stops = const <RouteStop>[],
    bool useWalletFirst = false,
    int walletAmountMinor = 0,
    String? agreedQuoteId,
    bool priceAccepted = false,
    Money? cardHoldShown,
  }) async {
    log.add('POST:$paymentMethod');
    await gate;
    return 'ride-1';
  }

  @override
  Future<String> reconcileCreatedFinding(String rideId) async => rideId;
}

/// The ride's live messages, sent by the test.
class _Realtime extends RideRealtime {
  final c = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => c.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void researchAfterDriverCancel() {}
  @override
  void dispose() => c.close();
}
