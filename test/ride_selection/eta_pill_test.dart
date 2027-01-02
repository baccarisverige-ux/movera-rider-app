import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';
import 'package:movera_rider/features/ride_selection/presentation/eta_pill.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/widgets/rolling_digits.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/ride_selection/application/live_eta_poller.dart';
import 'package:movera_rider/features/ride_selection/domain/live_pickup_eta.dart';
import '../zone_config/zone_config_fakes.dart';

/// v0.18.204 (Fable live ETA step 4): GET /rider/pickup-eta in widget tests.
class _LiveEta implements PickupEtaSource {
  _LiveEta(this.clock);
  final DateTime Function() clock;
  int calls = 0;
  bool hold = false;
  int stale = 30;
  Map<String, (int?, bool)> cats = {'economy': (5 * 60, true)};

  @override
  Future<PickupEtaAnswer> at(GeoPoint pickup) {
    calls++;
    if (hold) {
      final gate = Completer<PickupEtaAnswer>();
      held = gate;
      return gate.future;
    }
    return Future.value(_now());
  }

  Completer<PickupEtaAnswer>? held;

  /// Answers the held request now.
  void release() {
    hold = false;
    held?.complete(_now());
    held = null;
  }

  PickupEtaAnswer _now() {
    final now = clock();
    return PickupEtaAnswer(
      serverTime: now,
      pollAfter: const Duration(seconds: 12),
      staleAfter: Duration(seconds: stale),
      readings: {
        for (final e in cats.entries)
          e.key: PickupEtaReading(
            categoryId: e.key,
            etaSeconds: e.value.$1,
            live: e.value.$2,
            measuredAt: e.value.$2 ? now : null,
          ),
      },
    );
  }
}

/// Rider job 7 idea 3 (owner 2026-12-05: the pill now, from the quote's
/// pickup ETA, with a still dot; the pulse waits for a live server ETA):
/// "21:28 · 5 min" becomes the plain clock and a light-green "• 5 min" pill.
class _Quotes implements QuoteRepository {
  int? etaSeconds = 5 * 60;
  int tripSeconds = 12 * 60;
  Duration ttl = const Duration(minutes: 10);
  Duration answerDelay = const Duration(milliseconds: 50);
  QuoteAvailability? availability = QuoteAvailability.available;
  int calls = 0;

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
    calls++;
    final eta = etaSeconds;
    final busy = availability;
    await Future<void>.delayed(answerDelay);
    return RideQuote(
      id: 'q_${rideType}_$calls',
      rideType: rideType,
      totalMinor: 28700,
      currency: 'SEK',
      expiresAt: DateTime.now().add(ttl),
      signedPayload: 'mock-api',
      pickupEtaSeconds: eta,
      tripSeconds: tripSeconds,
      availability: busy,
    );
  }
}

/// RIDER-CHOOSE-RIDE-V38 (owner 2026-12-07: "Time color is bad put time
/// first screen not like other"): the rows show plain grey "N min", no
/// green pill and no clock. These row-pill tests are kept (Rule 21) but
/// skipped; the EtaPill widget tests still run.
const _v38RowPillTests = <String>[
  // Skip reason: owner OK 2026-12-07: pill look retired in v38 (the
  // crossfade of the pill's digits, the still dot, the dot with reduce
  // motion). Kept in the code (Rule 21). testWidgets takes only a bool
  // skip, so the reason is written here.
  'reduce motion: the minutes crossfade',
  'the pill is not live',
  'reduce motion: live, but the dot',
];

void _testWidgets(
  String description,
  WidgetTesterCallback callback, {
  Timeout? timeout,
}) => testWidgets(
  description,
  callback,
  timeout: timeout,
  skip: _v38RowPillTests.any(description.contains),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppScope.instance.promotion.value = null;
  });
  tearDown(() => AppScope.instance.promotion.value = null);

  late _Quotes quotes;
  late RideSelectionController selection;
  final tile = find.byKey(const ValueKey('select-ride-tile-economy'));
  Finder inTile(Finder f) => find.descendant(of: tile, matching: f);
  final pill = find.byKey(const ValueKey('eta-pill-economy'));
  final minutes = find.byKey(const ValueKey('select-ride-minutes-economy'));
  final noTime = find.byKey(const ValueKey('select-ride-no-time-economy'));
  final noTimeLabel = find.byKey(
    const ValueKey('select-ride-no-time-label-economy'),
  );

  // L-FLAKY-ETA-PILL-TEST: the app reads the arrival time from
  // ServerClock.now() (the wall clock; it takes no injected clock), and this
  // test used to read DateTime.now() again at the assertion. When the minute
  // ticked between the build and the assertion (a loaded machine), the
  // strings differed by one minute. The window is pinned: [openedAt] is read
  // before the screen is built, and the expected time is any minute between
  // openedAt and the assertion (normally one, at most two values).
  late DateTime openedAt;
  String two(int v) => v.toString().padLeft(2, '0');
  String hhmm(DateTime at) => '${two(at.hour)}:${two(at.minute)}';
  Set<String> clocks(int minutes) {
    final shift = Duration(minutes: minutes);
    final end = DateTime.now().add(shift);
    final out = <String>{hhmm(end)};
    var at = openedAt.add(shift);
    while (!at.isAfter(end)) {
      out.add(hhmm(at));
      at = at.add(const Duration(minutes: 1));
    }
    return out;
  }

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool reduce = false,
    double textScale = 1,
    void Function(_Quotes q)? before,
    PickupEtaSource? live,
  }) async {
    openedAt = DateTime.now();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    quotes = _Quotes();
    before?.call(quotes);
    selection = RideSelectionController(
      store: RideSelectionRepository(),
      quotes: quotes,
      flags: FeatureFlags(),
      currency: 'SEK',
    );
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduce,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: SelectRide(
          pickupAddress: 'Västberga',
          destinationAddress: 'Hornstull, Stockholm',
          pickupPosition: const LatLng(59.295, 18.006),
          destinationPosition: const LatLng(59.3157, 18.034),
          selection: selection,
          pickupEta: live ?? _LiveEta(DateTime.now),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  }

  Future<void> requote(WidgetTester tester) async {
    final screen = tester.element(find.byType(SelectRide));
    unawaited(
      selection
          .loadQuotes(
            generation: selection.beginQuotes(),
            pickup: 'Västberga',
            destination: 'Hornstull, Stockholm',
          )
          .then((_) {
            if (screen.mounted) screen.markNeedsBuild();
          }),
    );
    // The answers land 50 ms per batch (5 batches).
    await tester.pump(const Duration(milliseconds: 300));
  }

  // RIDER-CHOOSE-RIDE-V38 (rewritten from the pill test): plain grey
  // "5 min" and no pill on the row. CHOOSE-RIDE-REDESIGN point 2 (deliberate
  // update, mockup choose-ride-ALL-DESIGN-v2.png): the arrival clock is back
  // in front, "12:39 · 5 min"; the minutes stay their own grey text.
  _testWidgets('a pickup ETA: grey "<arrival> · 5 min", no pill', (
    tester,
  ) async {
    await open(tester);
    expect(pill, findsNothing);
    expect(
      inTile(find.byKey(const ValueKey('select-ride-arrival-economy'))),
      findsOneWidget,
    );
    final arrivals = {for (final c in clocks(5 + 12)) '$c · '};
    final arrival = find.byWidgetPredicate(
      (w) => w is Text && arrivals.contains(w.data),
    );
    expect(inTile(arrival), findsOneWidget);
    final text = tester.widget<Text>(minutes);
    expect(text.data, '5 min');
    // Exact-v2 mockup (owner after TestFlight 92): line 2 is 16 pt BLACK
    // (was 14 pt grey #6C6C70).
    // Rider look (owner 2026-12-24): #3C404A.
    expect(text.style?.color, const Color(0xFF3C404A));
    // New rider design (owner 2027-01-02): 14.1.
    expect(text.style?.fontSize, 14.1);
    expect(text.style?.fontWeight, FontWeight.w400);
    expect(noTime, findsNothing);
    await close(tester);
  });

  _testWidgets('no pickup ETA: today\'s text, no pill', (tester) async {
    await open(tester, before: (q) => q.etaSeconds = null);
    expect(pill, findsNothing);
    await close(tester);
  });

  // RIDER-CHOOSE-RIDE-V38 (rewritten): BUSY-SPINNER B, a turning circle
  // and "min", spoken as the Busy text; no Busy pill.
  _testWidgets('a busy category: the turning circle, spoken "Busy"', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(
      tester,
      before: (q) {
        q
          ..availability = QuoteAvailability.busy
          ..etaSeconds = null;
      },
    );
    expect(find.byKey(const ValueKey('busy-pill-economy')), findsNothing);
    expect(noTime, findsOneWidget);
    expect(minutes, findsNothing);
    // Exact-v2 mockup (owner after TestFlight 92): the chosen row's
    // description is hidden below FULL, so "Busy" ends the row's label
    // (was followed by '\n' and the description).
    expect(tester.getSemantics(noTimeLabel).label, contains('\nBusy\n'));
    handle.dispose();
    await close(tester);
  });

  // RIDER-CHOOSE-RIDE-V38 (rewritten): a re-quote moves the plain minutes.
  _testWidgets('5 -> 7 min on a re-quote: the row reads "7 min"', (
    tester,
  ) async {
    await open(tester);
    expect(tester.widget<Text>(minutes).data, '5 min');
    quotes.etaSeconds = 7 * 60;
    await requote(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Text>(minutes).data, '7 min');
    await close(tester);
  });

  _testWidgets('reduce motion: the minutes crossfade, nothing rolls', (
    tester,
  ) async {
    await open(tester, reduce: true);
    quotes.etaSeconds = 7 * 60;
    await requote(tester);
    expect(
      find.descendant(of: pill, matching: find.byType(RollingDigitSlot)),
      findsNothing,
    );
    expect(
      find.descendant(of: pill, matching: find.byType(FadeTransition)),
      findsWidgets,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(of: pill, matching: find.text('7 min')),
      findsOneWidget,
    );
    await close(tester);
  });

  _testWidgets('semantics read plain words', (tester) async {
    final handle = tester.ensureSemantics();
    // #898: the row reads the server's clock when it is built and the test
    // read the device clock a moment later; across a minute change the two
    // differed (row 23:12, test 23:13). The server's clock is set to the
    // first second of a minute, and both read it, so the minute is the same.
    final device = DateTime.now().toUtc();
    final server = DateTime.utc(
      device.year,
      device.month,
      device.day,
      device.hour,
      device.minute,
    ).add(const Duration(minutes: 2, seconds: 1));
    ServerClock.observeDateHeader(HttpDate.format(server), receivedAt: device);
    addTearDown(ServerClock.reset);
    expect(ServerClock.offset, isNot(Duration.zero));
    await open(tester);
    final at = ServerClock.now().add(const Duration(minutes: 17));
    String two(int v) => v.toString().padLeft(2, '0');
    // The row reads as one button; its time part is plain words.
    final label = tester.getSemantics(tile).label;
    expect(
      label,
      contains('Arrive by ${two(at.hour)}:${two(at.minute)}, Pickup in 5 min'),
    );
    expect(label, isNot(contains('·')));
    handle.dispose();
    await close(tester);
  });

  // RIDER-CHOOSE-RIDE-V38 (rewritten): at 320 pt and large text the row
  // never widens; the minutes stay whole and the price keeps its 30%.
  _testWidgets('320 pt, large text: the row never widens; "5 min" stays '
      'whole and the price keeps its 30%', (tester) async {
    await open(tester, size: const Size(320, 700), textScale: 1.6);
    expect(tester.takeException(), isNull);
    final row = tester.getRect(tile);
    expect(tester.getRect(minutes).right, lessThanOrEqualTo(row.right));
    final price = find
        .ancestor(
          of: inTile(find.text('287,00 kr')),
          matching: find.byType(ConstrainedBox),
        )
        .first;
    expect(tester.getSize(price).width, lessThanOrEqualTo(320 * 0.3 + 0.01));
    expect(tester.widget<Text>(minutes).data, '5 min');
    await close(tester);
  });

  // Fable 2026-12-05 (#757 conditions).
  test('the pill text meets 4.5:1 on its fill (about 5.5:1)', () {
    double channel(double c) => c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    double luminance(Color c) =>
        0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
    final fill = luminance(EtaPill.tint);
    final ink = luminance(EtaPill.ink);
    final ratio = (fill + 0.05) / (ink + 0.05);
    expect(ratio, greaterThanOrEqualTo(4.5));
    expect(ratio, closeTo(5.5, 0.4));
  });

  _testWidgets('the pill is not live: the dot is still (live is false)', (
    tester,
  ) async {
    await open(tester);
    expect(tester.widget<EtaPill>(pill).live, isFalse);
    await close(tester);
  });

  // RIDER-CHOOSE-RIDE-V38 (rewritten): a spent quote's minutes are never
  // shown; the row turns to the circle (one rule: _rowTimeFor).
  _testWidgets('a quote past its expiresAt: no minutes, the circle', (
    tester,
  ) async {
    addTearDown(ServerClock.reset);
    await open(tester);
    expect(minutes, findsOneWidget);
    quotes.answerDelay = const Duration(minutes: 5);
    final server = DateTime.utc(2026, 12, 5, 12);
    ServerClock.observeDateHeader(
      HttpDate.format(server),
      receivedAt: server.subtract(const Duration(minutes: 11)),
    );
    tester.element(find.byType(SelectRide)).markNeedsBuild();
    await tester.pump();
    expect(minutes, findsNothing);
    expect(noTime, findsOneWidget);
    await close(tester);
  });

  // v0.18.204 (contract.json#livePickupEta; Fable live ETA step 4).
  group('live pickup ETA', () {
    late RiderConfigRepository saved;
    late DateTime start;
    setUp(() => saved = AppScope.instance.riderConfig);
    tearDown(() {
      AppScope.instance.riderConfig = saved;
      LiveEtaPoller.debugElapsed = null;
    });
    final pulse = find.byKey(const ValueKey('eta-pill-pulse'));

    _LiveEta liveOn(WidgetTester tester, {bool on = true}) {
      AppScope.instance.riderConfig = EditedZoneConfigs({
        'Z001': {
          'features': {'livePickupEta': on},
        },
      });
      start = tester.binding.clock.now();
      LiveEtaPoller.debugElapsed = () =>
          tester.binding.clock.now().difference(start);
      return _LiveEta(() => tester.binding.clock.now().toUtc());
    }

    // RIDER-CHOOSE-RIDE-V38 (rewritten): feature off, nothing is asked and
    // the row keeps the quote's minutes.
    _testWidgets('feature off: 0 requests, the quote\'s "5 min"', (
      tester,
    ) async {
      final live = liveOn(tester, on: false);
      await open(tester, live: live);
      await tester.pump(const Duration(seconds: 30));
      expect(live.calls, 0);
      expect(tester.widget<Text>(minutes).data, '5 min');
      expect(pulse, findsNothing);
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten without the pulse frames): static,
    // live, then stale: the number stays and nothing pulses.
    _testWidgets('static -> live -> stale: the number stays, nothing pulses', (
      tester,
    ) async {
      final live = liveOn(tester)..hold = true;
      await open(tester, live: live);
      expect(live.calls, 1);
      expect(tester.widget<Text>(minutes).data, '5 min');
      live.release();
      await tester.pump();
      await tester.pump();
      expect(pulse, findsNothing);
      live.hold = true;
      await tester.pump(const Duration(seconds: 31));
      expect(tester.widget<Text>(minutes).data, '5 min');
      expect(pulse, findsNothing);
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten): the display rule on the plain
    // minutes.
    _testWidgets('5 -> 6 -> 6: the minute changes on the second 6', (
      tester,
    ) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      await tester.pump();
      expect(tester.widget<Text>(minutes).data, '5 min');
      live.cats = {'economy': (6 * 60, true)};
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(tester.widget<Text>(minutes).data, '5 min');
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(tester.widget<Text>(minutes).data, '6 min');
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten).
    _testWidgets('5 -> 8: changes at once', (tester) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      live.cats = {'economy': (8 * 60, true)};
      await tester.pump(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.widget<Text>(minutes).data, '8 min');
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten): live with no free car while the
    // quote has minutes: the circle, spoken "Finding time".
    _testWidgets('live with no free car (the quote has 5 min): the circle', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final live = liveOn(tester)..cats = {'economy': (null, true)};
      await open(tester, live: live);
      await tester.pump();
      expect(minutes, findsNothing);
      expect(noTime, findsOneWidget);
      // Exact-v2 mockup (owner after TestFlight 92): the chosen row's
      // description is hidden below FULL, so "Finding time" ends the row's
      // label (was followed by '\n' and the description).
      expect(
        tester.getSemantics(noTimeLabel).label,
        contains('\nFinding time\n'),
      );
      handle.dispose();
      await close(tester);
    });

    // Fable fix 2: live minutes while the quote has none: the minutes.
    _testWidgets('live 6 min while the quote has none: "6 min"', (
      tester,
    ) async {
      final live = liveOn(tester)..cats = {'economy': (6 * 60, true)};
      await open(tester, live: live, before: (q) => q.etaSeconds = null);
      await tester.pump();
      expect(tester.widget<Text>(minutes).data, '6 min');
      expect(noTime, findsNothing);
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten): busy wins over a live answer.
    _testWidgets('busy: the circle, spoken "Busy", even with a live answer', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final live = liveOn(tester);
      await open(
        tester,
        live: live,
        before: (q) => q
          ..availability = QuoteAvailability.busy
          ..etaSeconds = null,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('busy-pill-economy')), findsNothing);
      expect(noTime, findsOneWidget);
      // Exact-v2 mockup (owner after TestFlight 92): the chosen row's
      // description is hidden below FULL, so "Busy" ends the row's label
      // (was followed by '\n' and the description).
      expect(tester.getSemantics(noTimeLabel).label, contains('\nBusy\n'));
      handle.dispose();
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten, Fable fix 6): live on several rides,
    // the one pulse ticker is never started.
    _testWidgets('live on every row: the pulse ticker is not started', (
      tester,
    ) async {
      final live = liveOn(tester)
        ..cats = {'economy': (5 * 60, true), 'comfort': (7 * 60, true)};
      await open(tester, live: live);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(pulse, findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten from the pulse test): the poller
    // stops asking while covered and asks again on return.
    _testWidgets(
      'Fable: the poller stops while covered, and asks again on return',
      (tester) async {
        final live = liveOn(tester);
        await open(tester, live: live);
        await tester.pump();
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        unawaited(
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('cover')),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final covered = live.calls;
        await tester.pump(const Duration(seconds: 60));
        expect(live.calls, covered, reason: 'covered');
        nav.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(seconds: 13));
        expect(live.calls, greaterThan(covered), reason: 'back');
        await close(tester);
      },
    );

    // RIDER-CHOOSE-RIDE-V38 (rewritten): the poller stops in the background.
    _testWidgets('Fable: the poller stops in the background', (tester) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump();
      final paused = live.calls;
      await tester.pump(const Duration(seconds: 60));
      expect(live.calls, paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(seconds: 13));
      expect(live.calls, greaterThan(paused));
      await close(tester);
    });

    // RIDER-CHOOSE-RIDE-V38 (rewritten): the poller stops during booking.
    _testWidgets('Fable: the poller stops while a booking is in flight', (
      tester,
    ) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('select-ride-book')));
      await tester.pump();
      await tester.pump();
      final booking = live.calls;
      await tester.pump(const Duration(seconds: 30));
      expect(live.calls, booking);
      await close(tester);
    });

    _testWidgets(
      'Fable: the touch hook: a pointer down anywhere restarts the idle limit; after dispose nothing is called',
      (tester) async {
        final live = liveOn(tester);
        await open(tester, live: live);
        await tester.pump();
        // 4 min, then a touch anywhere, then 4 more min: still asking.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(seconds: 12));
        }
        await tester.tapAt(const Offset(5, 400));
        await tester.pump();
        final before = live.calls;
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(seconds: 12));
        }
        expect(
          live.calls,
          greaterThan(before + 15),
          reason: 'the touch restarted the 5 minutes',
        );
        // Untouched for 5 more minutes: it stops.
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(seconds: 12));
        }
        final stopped = live.calls;
        await tester.pump(const Duration(minutes: 2));
        expect(live.calls, stopped);
        await close(tester);
        // After dispose: a pointer event reaches nothing and throws nothing.
        final calls = live.calls;
        final g = await tester.startGesture(const Offset(10, 10));
        await g.up();
        await tester.pump(const Duration(minutes: 1));
        expect(tester.takeException(), isNull);
        expect(live.calls, calls);
      },
    );

    _testWidgets('reduce motion: live, but the dot does not animate', (
      tester,
    ) async {
      final live = liveOn(tester);
      await open(tester, live: live, reduce: true);
      await tester.pump();
      final fade = tester.widget<FadeTransition>(pulse);
      final controller =
          (fade.opacity as dynamic).parent as AnimationController;
      expect(controller.isAnimating, isFalse);
      await close(tester);
    });

    _testWidgets(
      'the quote and its price are untouched while the poller runs',
      (tester) async {
        final live = liveOn(tester)..cats = {'economy': (9 * 60, true)};
        await open(tester, live: live);
        final before = selection.authoritativeQuotes['economy']!;
        await tester.pump(const Duration(seconds: 24));
        await tester.pump();
        final after = selection.authoritativeQuotes['economy']!;
        expect(after.id, before.id);
        expect(after.totalMinor, before.totalMinor);
        expect(after.pickupEtaSeconds, before.pickupEtaSeconds);
        expect(inTile(find.text('287,00 kr')), findsOneWidget);
        await close(tester);
      },
    );
  });
}
