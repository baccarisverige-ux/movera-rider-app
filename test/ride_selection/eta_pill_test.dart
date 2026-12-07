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
  // BUSY-SPINNER B (owner 2026-12-07): a turning circle, no Busy pill.
  'the grey Busy pill',
  'a pickup ETA: the plain clock',
  '5 -> 7 min on a re-quote',
  'reduce motion: the minutes crossfade',
  '320 pt, large text: the row never widens',
  'the pill is not live',
  'a quote past its expiresAt',
  'feature off: 0 requests',
  'frame sequence: static',
  '5 -> 6 -> 6',
  '5 -> 8: changes at once',
  'one animation for the whole list',
  'the pulse stops while covered',
  'the pulse stops in the background',
  'the pulse stops while a booking',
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

  String clock(int minutes) {
    final at = DateTime.now().add(Duration(minutes: minutes));
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}';
  }

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool reduce = false,
    double textScale = 1,
    void Function(_Quotes q)? before,
    PickupEtaSource? live,
  }) async {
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

  _testWidgets('a pickup ETA: the plain clock, then the "• 5 min" pill', (
    tester,
  ) async {
    await open(tester);
    expect(pill, findsOneWidget);
    expect(inTile(find.text(clock(5 + 12))), findsOneWidget);
    expect(
      find.descendant(of: pill, matching: find.text('5 min')),
      findsOneWidget,
    );
    // The mockup: #E8F6EE fill, fully rounded; a still #1E9E5A dot.
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: pill, matching: find.byType(DecoratedBox)).first,
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, const Color(0xFFE8F6EE));
    final dot = find.byKey(const ValueKey('eta-pill-dot'));
    expect(find.descendant(of: pill, matching: dot), findsOneWidget);
    expect(
      tester.getSize(find.descendant(of: pill, matching: dot)),
      const Size(6, 6),
    );
    final text = tester.widget<Text>(
      find.descendant(of: pill, matching: find.text('5 min')),
    );
    expect(text.style?.color, const Color(0xFF13703F));
    expect(text.style?.fontWeight, FontWeight.w600);
    // Still: no frames scheduled by the pill once settled.
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.descendant(of: pill, matching: find.byType(AnimatedBuilder)),
      findsNothing,
    );
    expect(EtaPill.tint, const Color(0xFFE8F6EE));
    expect(EtaPill.dotColor, const Color(0xFF1E9E5A));
    await close(tester);
  });

  _testWidgets('no pickup ETA: today\'s text, no pill', (tester) async {
    await open(tester, before: (q) => q.etaSeconds = null);
    expect(pill, findsNothing);
    await close(tester);
  });

  _testWidgets('a busy category: the grey Busy pill and no ETA pill', (
    tester,
  ) async {
    await open(
      tester,
      before: (q) {
        q
          ..availability = QuoteAvailability.busy
          ..etaSeconds = null;
      },
    );
    expect(find.byKey(const ValueKey('busy-pill-economy')), findsOneWidget);
    expect(pill, findsNothing);
    await close(tester);
  });

  _testWidgets('5 -> 7 min on a re-quote: only the changed digit rolls and '
      'the clock moves in the same frame', (tester) async {
    await open(tester);
    quotes.etaSeconds = 7 * 60;
    await requote(tester);
    // The first frame that shows the new minutes also shows the new clock.
    final slots = tester
        .widgetList<RollingDigitSlot>(
          find.descendant(of: pill, matching: find.byType(RollingDigitSlot)),
        )
        .toList();
    expect(slots, isNotEmpty);
    expect(
      slots.where((s) => s.moving).map((s) => '${s.from}${s.to}').toList(),
      ['57'],
    );
    expect(inTile(find.text(clock(7 + 12))), findsOneWidget);
    expect(inTile(find.text(clock(5 + 12))), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.descendant(of: pill, matching: find.text('7 min')),
      findsOneWidget,
    );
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
    await open(tester);
    // The row reads as one button; its time part is plain words.
    final label = tester.getSemantics(tile).label;
    expect(label, contains('Arrive by ${clock(17)}, Pickup in 5 min'));
    expect(label, isNot(contains('·')));
    handle.dispose();
    await close(tester);
  });

  _testWidgets('320 pt, large text: the row never widens; the clock gives '
      'way first and the price keeps its 30%', (tester) async {
    await open(tester, size: const Size(320, 700), textScale: 1.6);
    expect(tester.takeException(), isNull);
    expect(pill, findsOneWidget);
    final row = tester.getRect(tile);
    expect(tester.getRect(pill).right, lessThanOrEqualTo(row.right));
    final price = find
        .ancestor(
          of: inTile(find.text('287,00 kr')),
          matching: find.byType(ConstrainedBox),
        )
        .first;
    expect(tester.getSize(price).width, lessThanOrEqualTo(320 * 0.3 + 0.01));
    // The pill keeps its words whole; the clock is what gives.
    expect(
      find.descendant(of: pill, matching: find.text('5 min')),
      findsOneWidget,
    );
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

  _testWidgets('a quote past its expiresAt: plain text, no pill', (
    tester,
  ) async {
    addTearDown(ServerClock.reset);
    await open(tester);
    expect(pill, findsOneWidget);
    // The next quote never answers in time.
    quotes.answerDelay = const Duration(minutes: 5);
    // The quote runs out (the server clock moves 11 minutes on; the test
    // clock does not move DateTime.now), and the screen builds again as
    // its expiry timer makes it do.
    final server = DateTime.utc(2026, 12, 5, 12);
    ServerClock.observeDateHeader(
      HttpDate.format(server),
      receivedAt: server.subtract(const Duration(minutes: 11)),
    );
    tester.element(find.byType(SelectRide)).markNeedsBuild();
    await tester.pump();
    expect(pill, findsNothing);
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

    _testWidgets('feature off: 0 requests and the still pill', (tester) async {
      final live = liveOn(tester, on: false);
      await open(tester, live: live);
      await tester.pump(const Duration(seconds: 30));
      expect(live.calls, 0);
      expect(pill, findsOneWidget);
      expect(pulse, findsNothing);
      await close(tester);
    });

    _testWidgets('frame sequence: static -> live (pulses) -> stale (still, '
        'the number stays)', (tester) async {
      final live = liveOn(tester)..hold = true;
      await open(tester, live: live);
      // Frame 1, static: the quote's 5 min, a still dot.
      expect(live.calls, 1);
      expect(
        find.descendant(of: pill, matching: find.text('5 min')),
        findsOneWidget,
      );
      expect(pulse, findsNothing);
      // Frame 2, live: the answer lands; the dot pulses.
      live.release();
      await tester.pump();
      await tester.pump();
      expect(live.calls, 1);
      expect(pulse, findsOneWidget);
      expect(tester.widget<EtaPill>(pill).live, isTrue);
      // Frame 3, stale: no answer for 30 s; at that moment the pulse stops.
      live.hold = true;
      await tester.pump(const Duration(seconds: 29));
      expect(pulse, findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(pulse, findsNothing);
      expect(
        find.descendant(of: pill, matching: find.text('5 min')),
        findsOneWidget,
      );
      await close(tester);
    });

    _testWidgets('5 -> 6 -> 6: the minute changes on the second 6, only the '
        'changed digit rolls, the clock in the same frame', (tester) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      await tester.pump();
      expect(
        find.descendant(of: pill, matching: find.text('5 min')),
        findsOneWidget,
      );
      live.cats = {'economy': (6 * 60, true)};
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(
        find.descendant(of: pill, matching: find.text('5 min')),
        findsOneWidget,
      );
      expect(inTile(find.text(clock(5 + 12))), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      final slots = tester
          .widgetList<RollingDigitSlot>(
            find.descendant(of: pill, matching: find.byType(RollingDigitSlot)),
          )
          .toList();
      expect(
        slots.where((s) => s.moving).map((s) => '${s.from}${s.to}').toList(),
        ['56'],
      );
      expect(inTile(find.text(clock(6 + 12))), findsOneWidget);
      await close(tester);
    });

    _testWidgets('5 -> 8: changes at once', (tester) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      live.cats = {'economy': (8 * 60, true)};
      await tester.pump(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.descendant(of: pill, matching: find.text('8 min')),
        findsOneWidget,
      );
      expect(inTile(find.text(clock(8 + 12))), findsOneWidget);
      await close(tester);
    });

    _testWidgets('live with no free car: no pill, today\'s text', (
      tester,
    ) async {
      final live = liveOn(tester)..cats = {'economy': (null, true)};
      await open(tester, live: live);
      await tester.pump();
      expect(pill, findsNothing);
      await close(tester);
    });

    _testWidgets('busy: the grey Busy pill even with a live answer', (
      tester,
    ) async {
      final live = liveOn(tester);
      await open(
        tester,
        live: live,
        before: (q) => q
          ..availability = QuoteAvailability.busy
          ..etaSeconds = null,
      );
      expect(find.byKey(const ValueKey('busy-pill-economy')), findsOneWidget);
      expect(pill, findsNothing);
      await close(tester);
    });

    _testWidgets('one animation for the whole list while live; none with '
        'reduce motion or when nothing is live', (tester) async {
      final live = liveOn(tester)
        ..cats = {
          'economy': (5 * 60, true),
          'comfort': (7 * 60, true),
          'premium': (9 * 60, false),
        };
      await open(tester, live: live);
      await tester.pump();
      final fades = tester.widgetList<FadeTransition>(pulse).toList();
      expect(fades.length, greaterThanOrEqualTo(2));
      final parents = fades
          .map((f) => (f.opacity as dynamic).parent as Animation<double>)
          .toSet();
      expect(parents, hasLength(1), reason: 'one controller drives every dot');
      final controller = parents.single as AnimationController;
      expect(controller.isAnimating, isTrue);
      // Nothing live: the controller stops.
      live.cats = {'economy': (5 * 60, false)};
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(pulse, findsNothing);
      expect(controller.isAnimating, isFalse);
      await close(tester);
    });

    AnimationController pulseOf(WidgetTester tester) =>
        (tester.widget<FadeTransition>(pulse).opacity as dynamic).parent
            as AnimationController;

    _testWidgets(
      'Fable: the pulse stops while covered, and starts again on return',
      (tester) async {
        final live = liveOn(tester);
        await open(tester, live: live);
        await tester.pump();
        final controller = pulseOf(tester);
        expect(controller.isAnimating, isTrue);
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
        expect(controller.isAnimating, isFalse, reason: 'covered');
        nav.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(controller.isAnimating, isTrue, reason: 'back');
        await close(tester);
      },
    );

    _testWidgets('Fable: the pulse stops in the background', (tester) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      await tester.pump();
      final controller = pulseOf(tester);
      expect(controller.isAnimating, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump();
      expect(controller.isAnimating, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(controller.isAnimating, isTrue);
      await close(tester);
    });

    _testWidgets('Fable: the pulse stops while a booking is in flight', (
      tester,
    ) async {
      final live = liveOn(tester);
      await open(tester, live: live);
      await tester.pump();
      final controller = pulseOf(tester);
      expect(controller.isAnimating, isTrue);
      await tester.tap(find.byKey(const ValueKey('select-ride-book')));
      await tester.pump();
      await tester.pump();
      expect(controller.isAnimating, isFalse);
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
