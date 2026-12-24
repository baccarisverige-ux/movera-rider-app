import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/long_ride_prompt.dart';
import 'package:movera_rider/features/active_ride/presentation/long_ride_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../contracts/contract_fixtures.dart';
import 'long_ride_harness.dart';

/// Plan job 21, rider: the ride gets much longer than booked and the rider
/// chooses (contract 0.18.244 longRide, pictures Da10 and Db5).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late TripServer server;
  late TripFeed feed;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideCheckController.sharedForTest = null;
    AppScope.instance.ride.restoreFromBackend(RideStatus.idle);
    server = TripServer();
    feed = TripFeed();
  });

  final sheet = find.byType(LongRideSheet);
  Finder key(String name) => find.byKey(ValueKey(name));
  Future<void> tap(WidgetTester tester, String name) async {
    await tester.tap(key(name));
    await settle(tester);
  }

  Future<GlobalKey<NavigatorState>> asked(
    WidgetTester tester, {
    String language = 'en',
    List<String> reasons = const ['minutes'],
  }) async {
    final nav = await pumpRide(tester, server, feed, language: language);
    feed.send(ask: longRide(reasons: reasons));
    await settle(tester);
    expect(sheet, findsOneWidget);
    return nav;
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('the wire', () {
    test('an unknown state or a missing price is no question', () {
      expect(TripLongRide.fromWire(null), isNull);
      expect(TripLongRide.fromWire(longRide(state: 'paused')), isNull);
      expect(
        TripLongRide.fromWire({...longRide()}..remove('maxPrice')),
        isNull,
      );
      expect(TripLongRide.fromWire(longRide())!.isOpen, isTrue);
    });

    test('the question and its answer are news also when nothing else of the '
        'trip changed (sent without a new version)', () async {
      final trip = <String, Object?>{
        'tripId': tripId,
        'status': 'in_trip',
        'version': 5,
        'updatedAt': '2026-12-22T09:00:00.000Z',
      };
      final realtime = ApiRideRealtime(
        api: ApiClient(
          client: MockClient((_) async => http.Response(jsonEncode(trip), 200)),
          env: liveEnv,
        ),
        connection: RealtimeConnection(),
        followStream: false,
        pollInterval: const Duration(days: 1),
      );
      addTearDown(realtime.dispose);
      final events = <RideRealtimeEvent>[];
      final sub = realtime.subscribe(tripId).listen(events.add);
      addTearDown(sub.cancel);
      Future<void> read() async {
        await realtime.reconnectAndResync(tripId);
        await pumpEventQueue();
      }

      await pumpEventQueue();
      expect(events.single.longRide, isNull);
      trip['longRide'] = longRide();
      await read();
      expect(events, hasLength(2));
      expect(events.last.longRide!.maxPrice.amountMinor, 42000);
      await read();
      expect(events, hasLength(2), reason: 'the same again is a repeat');
      trip['longRide'] = longRide(state: 'accepted');
      await read();
      expect(events.last.longRide!.state, 'accepted');
    });

    test('the push opens the ride and names the question', () {
      final push = PushPayload.fromMap({
        'kind': 'trip_update',
        'tripId': tripId,
        'moment': 'long_ride',
        'deepLink': 'movera://trips/$tripId',
      });
      expect(push.destination, PushDestination.ride);
      expect(push.routedRideId, tripId);
      expect(push.moment, PushPayload.longRideMoment);
    });
  });

  /// What the screen shows, amounts taken out: the contract's own words. A
  /// no-break space before a colon (French) reads as the contract's space.
  String wordsOf(String text) => text
      .replaceAll('420,00\u00A0kr', '{max}')
      .replaceAll('300,00\u00A0kr', '{agreed}')
      .replaceAll('\u00A0:', ' :');

  for (final code in ['en', 'sv', 'fr']) {
    testWidgets("the rider reads the contract's words, $code", (tester) async {
      final texts = (contract['longRide'] as Map)['texts'] as Map;
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      Future<void> shows(List<String> reasons, List<String> names) async {
        final controller = LongRideController(
          api: ApiClient(client: server, env: liveEnv),
          tripId: tripId,
        )..take(TripLongRide.fromWire(longRide(reasons: reasons)));
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              key: UniqueKey(),
              body: LongRideSheet(controller: controller, onChoice: (_) {}),
            ),
          ),
        );
        if (names.contains('endTitle')) {
          await tester.tap(key('long-ride-end'));
          await tester.pump();
        }
        final shown = [
          for (final text in tester.widgetList<Text>(find.byType(Text)))
            wordsOf(text.data!),
        ];
        expect(
          shown,
          containsAll([for (final name in names) (texts[name] as Map)[code]]),
        );
      }

      await shows(
        ['minutes'],
        [
          'title',
          'subtitle',
          'now',
          'newPrice',
          'upTo',
          'accept',
          'continue',
          'end',
          'info',
        ],
      );
      await shows(['km'], ['titleKm', 'subtitleKm']);
      await shows(['percent', 'km'], ['title', 'subtitleBoth']);
      await shows(
        ['minutes'],
        [
          'endTitle',
          'endText',
          'end',
          'goBack',
          'endContinueText',
          'endContinue',
        ],
      );
    });
  }

  testWidgets('switched off (no longRide from the server): nothing', (
    tester,
  ) async {
    await pumpRide(tester, server, feed);
    feed.send(ask: longRide(state: 'something_new'));
    await settle(tester);
    expect(sheet, findsNothing);
    expect(server.posts, isEmpty);
    await leave(tester);
  });

  for (final (reasons, title, subtitle) in [
    (
      ['percent'],
      'Your ride is taking longer than expected',
      'It will take more time than planned',
    ),
    (
      ['km'],
      'Your ride is longer than expected',
      'The way is longer than planned',
    ),
    (
      ['minutes', 'km'],
      'Your ride is taking longer than expected',
      'It will take more time and the way is longer than planned',
    ),
    (<String>[], 'Your ride is taking longer than expected', null),
  ]) {
    testWidgets('the words for $reasons, both prices of the server', (
      tester,
    ) async {
      await asked(tester, reasons: reasons);
      expect(find.text(title), findsOneWidget);
      for (final other in [
        'It will take more time than planned',
        'The way is longer than planned',
        'It will take more time and the way is longer than planned',
      ]) {
        expect(
          find.text(other),
          other == subtitle ? findsOneWidget : findsNothing,
        );
      }
      expect(find.text('300,00\u00A0kr'), findsOneWidget);
      expect(find.text('up to 420,00\u00A0kr'), findsOneWidget);
      expect(find.text('Accept up to 420,00\u00A0kr'), findsOneWidget);
      expect(find.text('This ride is longer than planned'), findsOneWidget);
      await leave(tester);
    });
  }

  testWidgets('accept: sent once however often it is tapped, and told', (
    tester,
  ) async {
    await asked(tester);
    server.hold = Completer<void>();
    await tester.tap(key('long-ride-accept'));
    await tester.pump();
    await tester.tap(key('long-ride-accept'), warnIfMissed: false);
    await tester.tap(key('long-ride-continue'), warnIfMissed: false);
    await tester.tap(key('long-ride-end'), warnIfMissed: false);
    await tester.pump();
    expect(server.posts, hasLength(1));
    expect(server.posts.single.path, '/api/v1/trips/$tripId/long-ride/answer');
    expect(server.posts.single.body, {'askId': 'ask_1', 'answer': 'accept'});
    expect(sheet, findsOneWidget);
    server.hold!.complete();
    await settle(tester);
    expect(sheet, findsNothing);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(
          'You accepted a price up to 420,00\u00A0kr. '
          'The final price shows at the end.',
        ),
      ),
      findsOneWidget,
    );
    // A read that left before the answer never opens it again.
    feed.send(ask: longRide());
    await settle(tester);
    expect(sheet, findsNothing);
    expect(server.posts, hasLength(1));
    await leave(tester);
  });

  group('after Accept the ride screen keeps saying it (B)', () {
    final line = key('trip-long-ride-accepted');
    String said(WidgetTester t) => t.widget<Text>(line).data!;

    testWidgets('from the tap on, and with the newest price', (tester) async {
      await asked(tester);
      expect(line, findsNothing);
      await tap(tester, 'long-ride-accept');
      expect(
        said(tester),
        'You accepted a price up to 420,00\u00A0kr. '
        'The final price shows at the end.',
      );
      final price = find.byKey(const ValueKey('trip-summary-line'));
      expect(
        tester.getTopLeft(line).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(price).dy),
      );
      // A route change after the answer moves the highest price.
      feed.send(ask: longRide(state: 'accepted', max: 45050));
      await settle(tester);
      expect(said(tester), contains('450,50\u00A0kr'));
      // An event without the question takes nothing away.
      feed.send();
      await settle(tester);
      expect(line, findsOneWidget);
      await leave(tester);
    });

    testWidgets('the app was closed: the first read says it, no sheet', (
      tester,
    ) async {
      await pumpRide(tester, server, feed);
      feed.send(ask: longRide(state: 'accepted'));
      await settle(tester);
      expect(line, findsOneWidget);
      expect(sheet, findsNothing);
      await leave(tester);
    });

    for (final state in ['open', 'continued', 'declined', 'ended', 'closed']) {
      testWidgets('$state: nothing', (tester) async {
        await pumpRide(tester, server, feed);
        feed.send(ask: longRide(state: state));
        await settle(tester);
        expect(line, findsNothing);
        await leave(tester);
      });
    }

    testWidgets('accepted, then ended: it goes', (tester) async {
      await pumpRide(tester, server, feed);
      feed.send(ask: longRide(state: 'accepted'));
      await settle(tester);
      expect(line, findsOneWidget);
      feed.send(ask: longRide(state: 'ended'));
      await settle(tester);
      expect(line, findsNothing);
      await leave(tester);
    });
  });

  testWidgets('continue: the agreed price, nothing more to read', (
    tester,
  ) async {
    await asked(tester);
    await tap(tester, 'long-ride-continue');
    expect(server.posts.single.body, {'askId': 'ask_1', 'answer': 'continue'});
    expect(sheet, findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await leave(tester);
  });

  testWidgets('offline: No connection, nothing is kept, the same key when '
      'the rider taps again', (tester) async {
    await asked(tester);
    server.offline = true;
    await tap(tester, 'long-ride-accept');
    expect(sheet, findsOneWidget);
    expect(
      find.text('No connection. Check your internet and try again.'),
      findsOneWidget,
    );
    server.offline = false;
    feed.send(ask: longRide());
    await tester.pump(const Duration(minutes: 5));
    expect(server.posts, hasLength(1), reason: 'never sent by itself');
    await tap(tester, 'long-ride-accept');
    expect(server.posts, hasLength(2));
    expect(server.posts[1].key, server.posts[0].key);
    expect(server.posts[1].body, server.posts[0].body);
    expect(sheet, findsNothing);
    await leave(tester);
  });

  testWidgets('the answer arrived but its reply was lost: the trip is read '
      'and the rider is told what the server has', (tester) async {
    await asked(tester);
    server.loseAnswer = true;
    await tap(tester, 'long-ride-accept');
    expect(server.posts, hasLength(1));
    expect(server.reads, 1);
    expect(sheet, findsNothing);
    expect(key('long-ride-accepted'), findsOneWidget);
    await leave(tester);
  });

  // L-LONG-RIDE-402-WORDS: the contract answers the SAME 402
  // payment_declined when the bank refuses AND when it only asks for a check
  // (longRide.payment.card). The words must be true in both cases: never
  // "your bank did not approve" for a bank that only wanted a check.
  for (final (why, refusal) in [
    ('the bank says no', {'code': 'conflict', 'reason': 'payment_declined'}),
    (
      'the bank asks for a check',
      {'code': 'conflict', 'reason': 'payment_declined'},
    ),
  ]) {
    testWidgets('$why (402): the agreed price stays, not asked again, and '
        'the words never say the bank refused', (tester) async {
      await asked(tester);
      server
        ..answerStatus = 402
        ..refusal = refusal;
      await tap(tester, 'long-ride-accept');
      expect(sheet, findsNothing);
      expect(
        find.text(
          'The higher amount could not be reserved. '
          'Your price stays 300,00\u00A0kr.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('did not approve'), findsNothing);
      feed.send(ask: longRide());
      await settle(tester);
      expect(sheet, findsNothing);
      await leave(tester);
    });
  }

  test('the 402 words claim no refusal in sv and fr either', () async {
    for (final (code, refused) in const [
      ('sv', 'godkände inte'),
      ('fr', "n'a pas accepté"),
      ('en', 'did not approve'),
    ]) {
      final l10n = await AppLocalizations.delegate.load(Locale(code));
      final words = l10n.longRideBankSaidNo('300 kr');
      expect(words, isNot(contains(refused)), reason: code);
      expect(words, contains('300 kr'), reason: code);
    }
  });

  for (final (state, news) in [
    ('closed', 'long-ride-closed'),
    ('continued', 'long-ride-closed'),
    ('accepted', 'long-ride-accepted'),
    ('declined', 'long-ride-bankSaidNo'),
  ]) {
    testWidgets('too late (409), the server has $state: $news', (tester) async {
      await asked(tester);
      server
        ..answerStatus = 409
        ..refusal = {'code': 'conflict', 'reason': 'long_ride_not_open'}
        ..ask = longRide(state: state);
      await tap(tester, 'long-ride-accept');
      expect(sheet, findsNothing);
      expect(key(news), findsOneWidget);
      if (news == 'long-ride-closed') {
        expect(
          find.text(
            'This question is closed. Your price stays 300,00\u00A0kr.',
          ),
          findsOneWidget,
        );
      }
      await leave(tester);
    });
  }

  testWidgets('too late and the trip cannot be read: nothing is claimed', (
    tester,
  ) async {
    await asked(tester);
    server
      ..answerStatus = 409
      ..refusal = {'code': 'conflict', 'reason': 'long_ride_not_open'}
      ..readsFail = true;
    await tap(tester, 'long-ride-accept');
    expect(sheet, findsOneWidget);
    expect(key('long-ride-trouble'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await leave(tester);
  });

  testWidgets('closed from elsewhere while it is open: the sheet goes', (
    tester,
  ) async {
    await asked(tester);
    feed.send(ask: longRide(state: 'closed'));
    await settle(tester);
    expect(sheet, findsNothing);
    expect(server.posts, isEmpty);
    await leave(tester);
  });

  group('End the ride (Db5)', () {
    testWidgets('Go back sends nothing; the green button is the answer '
        'continue', (tester) async {
      await asked(tester);
      await tap(tester, 'long-ride-end');
      expect(find.text('End the ride here?'), findsOneWidget);
      expect(
        find.text('Or continue at your approved price of 300,00\u00A0kr.'),
        findsOneWidget,
      );
      await tap(tester, 'long-ride-back');
      expect(key('long-ride-accept'), findsOneWidget);
      expect(server.posts, isEmpty);
      await tap(tester, 'long-ride-end');
      await tap(tester, 'long-ride-end-continue');
      expect(server.posts.single.body, {
        'askId': 'ask_1',
        'answer': 'continue',
      });
      expect(sheet, findsNothing);
      expect(find.byType(WaitingForDriver), findsOneWidget);
      await leave(tester);
    });

    testWidgets('ends the ride with end-early and shows the summary', (
      tester,
    ) async {
      await asked(tester);
      await tap(tester, 'long-ride-end');
      await tap(tester, 'long-ride-end-confirm');
      await settle(tester);
      expect(server.posts.single.path, '/api/v1/trips/$tripId/end-early');
      expect(sheet, findsNothing);
      final summary = tester.widget<RideCompleted>(find.byType(RideCompleted));
      expect(summary.endedEarly!.charged!.amountMinor, 18000);
      await leave(tester);
    });

    testWidgets('offline: NEVER kept for later (it could end a ride the rider '
        'let go on)', (tester) async {
      await asked(tester);
      server.offline = true;
      await tap(tester, 'long-ride-end');
      await tap(tester, 'long-ride-end-confirm');
      expect(server.posts, hasLength(1));
      expect(
        find.text('No connection. Check your internet and try again.'),
        findsOneWidget,
      );
      expect(await PendingCancelStore.all(), isEmpty);
      // The connection is back and the rider lets the ride go on.
      server.offline = false;
      await tap(tester, 'long-ride-end-continue');
      feed.send(ask: longRide(state: 'continued'));
      await tester.pump(const Duration(minutes: 5));
      expect(
        server.posts.where((post) => post.path.endsWith('/end-early')),
        hasLength(1),
      );
      expect(server.status, 'in_trip');
      expect(find.byType(WaitingForDriver), findsOneWidget);
      await leave(tester);
    });

    testWidgets('it ended but the reply was lost: the summary', (tester) async {
      await asked(tester);
      server.loseAnswer = true;
      await tap(tester, 'long-ride-end');
      await tap(tester, 'long-ride-end-confirm');
      await settle(tester);
      expect(server.posts, hasLength(1));
      expect(find.byType(RideCompleted), findsOneWidget);
      await leave(tester);
    });
  });

  group('no answer', () {
    Future<void> swipeDown(WidgetTester tester) async {
      await tester.fling(
        find.text('Your ride is taking longer than expected'),
        const Offset(0, 500),
        2500,
      );
      await settle(tester);
      expect(sheet, findsNothing);
      expect(server.posts, isEmpty);
    }

    testWidgets('swiped down: nothing sent; the next update does not bring it '
        'back, opening the app again does', (tester) async {
      await asked(tester);
      await swipeDown(tester);
      feed.send(ask: longRide());
      await settle(tester);
      expect(sheet, findsNothing);
      final binding = tester.binding;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(sheet, findsOneWidget);
      await leave(tester);
    });

    testWidgets('it comes back when the ride screen opens again', (
      tester,
    ) async {
      final nav = await asked(tester);
      await swipeDown(tester);
      nav.currentState!.popUntil((route) => route.isFirst);
      await settle(tester);
      openRide(nav, server, feed);
      await settle(tester);
      feed.send(ask: longRide());
      await settle(tester);
      expect(sheet, findsOneWidget);
      await leave(tester);
    });

    testWidgets('it comes back with the reminder push, of this ride only', (
      tester,
    ) async {
      final pushes = StreamController<PushPayload>.broadcast();
      final page = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(key: page),
        ),
      );
      final prompt = LongRidePrompt(
        controller: LongRideController(
          api: ApiClient(client: server, env: liveEnv),
          tripId: tripId,
        ),
        context: () => page.currentContext,
        mayShow: () => true,
        onEnd: () async => LongRideEnd.offline,
        onEnded: () async {},
        pushes: pushes.stream,
      );
      prompt.update(TripLongRide.fromWire(longRide()), onBoard: true);
      await settle(tester);
      expect(sheet, findsOneWidget);
      await swipeDown(tester);
      PushPayload push(String trip, String? moment) => PushPayload.fromMap({
        'kind': 'trip_update',
        'tripId': trip,
        'moment': ?moment,
      });
      pushes
        ..add(push('another', 'long_ride'))
        ..add(push(tripId, null));
      await settle(tester);
      expect(sheet, findsNothing);
      pushes.add(push(tripId, 'long_ride'));
      await settle(tester);
      expect(sheet, findsOneWidget);
      prompt.dispose();
      await settle(tester);
      expect(sheet, findsNothing);
    });
  });

  testWidgets(
    'a Ride Check question goes first; this one comes back after it',
    (tester) async {
      await asked(tester);
      RideCheckController.shared.serverAsked(
        tripId,
        const TripRideCheck(checkId: 'chk_1', trigger: 'long_stop'),
      );
      await settle(tester);
      expect(RideCheckController.shared.sessionFor(tripId), isNotNull);
      expect(sheet, findsNothing);
      feed.send(ask: longRide());
      await settle(tester);
      expect(sheet, findsNothing);
      RideCheckController.shared.imOk();
      await settle(tester);
      expect(RideCheckController.shared.sessionFor(tripId), isNull);
      expect(sheet, findsOneWidget);
      await leave(tester);
    },
  );

  testWidgets('it waits while another sheet or page is open', (tester) async {
    final nav = await pumpRide(tester, server, feed);
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      ),
    );
    await settle(tester);
    feed.send(ask: longRide());
    await settle(tester);
    expect(sheet, findsNothing);
    nav.currentState!.pop();
    await settle(tester);
    expect(sheet, findsOneWidget);
    await leave(tester);
  });

  for (final code in ['en', 'sv', 'fr']) {
    testWidgets('fits a 320 pt phone with large text, $code', (tester) async {
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final controller =
          LongRideController(
            api: ApiClient(client: server, env: liveEnv),
            tripId: tripId,
          )..take(
            TripLongRide.fromWire(
              longRide(reasons: ['minutes', 'km'], agreed: 123450, max: 185175),
            ),
          );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(code),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: LongRideSheet(controller: controller, onChoice: (_) {}),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text(L10n.current.longRideSubtitleBoth), findsOneWidget);
      await tester.ensureVisible(key('long-ride-end'));
      await tester.pump();
      await tester.tap(key('long-ride-end'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
