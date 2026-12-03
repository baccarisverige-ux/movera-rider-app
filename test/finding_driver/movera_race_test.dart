import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_core.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/movera_race.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-03: ONE game, "Movera Race" (mockup game 1, lane switch),
/// played INSIDE the 4th card of the searching card stack. Written first;
/// failed before (no MoveraRace, no in-card content).
Widget _app(Widget child, {String lang = 'sv'}) => MaterialApp(
  locale: Locale(lang),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

/// The searching card stack wired as the screens wire it; [toGame] moves
/// it to the game card first.
class _Host extends StatelessWidget {
  const _Host({required this.race, required this.stackKey});
  final MoveraRaceController race;
  final GlobalKey<SearchingCardStackState> stackKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: MoveraRaceInCard(
      race: race,
      stackKey: stackKey,
      stack: SearchingCardStack(
        key: stackKey,
        cards: SearchingSheetSettings.current.shown,
        lang: 'sv',
        autoAdvanceSeconds: 0,
        onAction: (id) {
          if (id == 'game') race.openGame();
        },
      ),
    ),
  );
}

Future<void> _toGame(
  WidgetTester tester,
  GlobalKey<SearchingCardStackState> key,
) async {
  final ids = SearchingSheetSettings.current.shown.map((c) => c.id).toList();
  while (ids[key.currentState!.index] != 'game') {
    key.currentState!.go(1);
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('sv');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MoveraRace.capturingHorizontal.value = false;
  });

  group('engine', () {
    test('a swipe changes lane, clamped to the 3 lanes', () {
      final e = FilbyteEngine(random: math.Random(1))..start();
      e.steer(1);
      expect(e.lane, 2);
      e.steer(1);
      expect(e.lane, 2);
      e
        ..steer(-1)
        ..steer(-1)
        ..steer(-1);
      expect(e.lane, 0);
    });

    test('hitting a car ends the round', () {
      final e = FilbyteEngine(random: math.Random(1))
        ..start()
        ..holdSpawns()
        ..placeObstacle(1, FilbyteEngine.carY - 50);
      for (var i = 0; i < 20 && e.phase == DriveRoundPhase.playing; i++) {
        e.step(1 / 60);
      }
      expect(e.phase, DriveRoundPhase.over);
      expect(e.crashed, isTrue);
    });

    test('a coin in the lane adds one', () {
      final e = FilbyteEngine(random: math.Random(1))
        ..start()
        ..holdSpawns()
        ..placeCoin(1, FilbyteEngine.carY - 30);
      for (var i = 0; i < 10; i++) {
        e.step(1 / 60);
      }
      expect(e.coins, 1);
    });

    test('speed slowly rises', () {
      final e = FilbyteEngine(random: math.Random(1))
        ..start()
        ..holdSpawns();
      final s0 = e.speed;
      for (var i = 0; i < 120; i++) {
        e.step(1 / 60);
      }
      expect(e.speed, greaterThan(s0));
    });

    test('stars by coins: 1 under 6, 2 from 6, 3 from 12', () {
      expect(filbyteStars(0), 1);
      expect(filbyteStars(5), 1);
      expect(filbyteStars(6), 2);
      expect(filbyteStars(11), 2);
      expect(filbyteStars(12), 3);
    });
  });

  test('best score is kept on the phone and only rises', () async {
    expect(await DriveGameBest.read('race'), 0);
    expect(await DriveGameBest.offer('race', 7), 7);
    expect(await DriveGameBest.offer('race', 3), 7);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt(DriveGameBest.key('race')), 7);
  });

  testWidgets('the name is "Movera Race" in sv, en and fr', (tester) async {
    for (final lang in ['sv', 'en', 'fr']) {
      final race = MoveraRaceController(random: math.Random(1));
      final key = GlobalKey<SearchingCardStackState>();
      await tester.pumpWidget(
        _app(
          _Host(race: race, stackKey: key),
          lang: lang,
        ),
      );
      race.openGame();
      await tester.pumpAndSettle();
      expect(find.text('Movera Race'), findsWidgets, reason: lang);
      await tester.pumpWidget(const SizedBox());
      race.dispose();
    }
  });

  testWidgets(
    'Spela on the card plays the game INSIDE the card: one game, no sheet',
    (tester) async {
      final race = MoveraRaceController(random: math.Random(1));
      addTearDown(race.dispose);
      final key = GlobalKey<SearchingCardStackState>();
      await tester.pumpWidget(_app(_Host(race: race, stackKey: key)));
      await _toGame(tester, key);
      expect(find.byType(MoveraRace), findsNothing);
      final barriers = find.byType(ModalBarrier).evaluate().length;
      await tester.tap(
        find.byKey(const ValueKey('searching-card-button-game')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MoveraRace), findsOneWidget);
      final card = tester.getRect(
        find.byKey(const ValueKey('searching-card-game')).last,
      );
      final game = tester.getRect(find.byType(MoveraRace));
      expect(game, card);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ModalBarrier).evaluate().length, barriers);
      expect(find.text('Hämta resenären'), findsNothing);
      expect(find.text('Välj ett spel'), findsNothing);
      expect(find.byKey(const ValueKey('race-ready')), findsOneWidget);
    },
  );

  testWidgets(
    'horizontal swipe steers only while playing; idle it changes card; '
    'game over and Spela igen stay inside the card',
    (tester) async {
      final race = MoveraRaceController(random: math.Random(1));
      addTearDown(race.dispose);
      final key = GlobalKey<SearchingCardStackState>();
      await tester.pumpWidget(_app(_Host(race: race, stackKey: key)));
      await _toGame(tester, key);
      final gameIndex = key.currentState!.index;
      race.openGame();
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('race-surface'));
      Offset at() => tester.getTopLeft(surface) + const Offset(40, 70);

      await tester.tap(find.byKey(const ValueKey('race-start')));
      await tester.pump();
      expect(MoveraRace.capturingHorizontal.value, isTrue);
      await tester.dragFrom(at(), const Offset(120, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(race.engine.lane, 2);
      expect(key.currentState!.index, gameIndex);
      expect(race.open, isTrue);

      await tester.pump(const Duration(milliseconds: 400));
      race.engine.placeObstacle(race.engine.lane, FilbyteEngine.carY);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(race.engine.phase, DriveRoundPhase.over);
      expect(MoveraRace.capturingHorizontal.value, isFalse);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('race-over')), findsOneWidget);
      expect(find.byKey(const ValueKey('race-stars-1')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('race-start')));
      await tester.pump();
      expect(race.engine.phase, DriveRoundPhase.playing);
      race.engine.placeObstacle(race.engine.lane, FilbyteEngine.carY);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpAndSettle();

      // Idle: a left swipe closes the game and shows the next card.
      await tester.dragFrom(at(), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(race.open, isFalse);
      expect(key.currentState!.index, isNot(gameIndex));
    },
  );

  testWidgets('pauses when the card is not visible or the app backgrounds', (
    tester,
  ) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    Widget game(bool visible) => _app(
      SizedBox(
        width: 340,
        height: 360,
        child: MoveraRace(controller: race, visible: visible),
      ),
    );
    race.openGame();
    await tester.pumpWidget(game(true));
    await tester.pumpAndSettle();
    race.engine.holdSpawns();
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    race.engine.holdSpawns();
    await tester.pump(const Duration(milliseconds: 500));
    final e = race.engine;
    expect(e.t, greaterThan(0));

    await tester.pumpWidget(game(false));
    final t1 = e.t;
    await tester.pump(const Duration(seconds: 2));
    expect(e.t, t1);

    await tester.pumpWidget(game(true));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 100));
    expect(e.t, greaterThan(t1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    final t2 = e.t;
    await tester.pump(const Duration(seconds: 1));
    expect(e.t, t2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });

  testWidgets('a vertical drag on the game is not taken while playing', (
    tester,
  ) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    var vertical = 0;
    race.openGame();
    await tester.pumpWidget(
      _app(
        GestureDetector(
          onVerticalDragEnd: (_) => vertical++,
          child: SizedBox(
            width: 340,
            height: 360,
            child: MoveraRace(controller: race),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    await tester.dragFrom(
      tester.getTopLeft(find.byKey(const ValueKey('race-surface'))) +
          const Offset(40, 250),
      const Offset(0, -120),
    );
    await tester.pump();
    expect(vertical, 1);
  });

  testWidgets('closes back to the card when a driver accepts', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    final key = GlobalKey<SearchingCardStackState>();
    await tester.pumpWidget(_app(_Host(race: race, stackKey: key)));
    race.openGame();
    await tester.pumpAndSettle();
    expect(find.byType(MoveraRace), findsOneWidget);
    race.close();
    await tester.pumpAndSettle();
    expect(find.byType(MoveraRace), findsNothing);
    expect(MoveraRace.capturingHorizontal.value, isFalse);
  });
}
