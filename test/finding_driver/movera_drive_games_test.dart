import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_core.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/movera_drive_games.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-03 (plan/screens-2026-12-03-games, games 1 + 2): the
/// Movera Park driving games. Written first; failed before the games existed.
Widget _app(Widget child) => MaterialApp(
  locale: const Locale('sv'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Center(child: SizedBox(width: 334, height: 300, child: child)),
  ),
);

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('sv');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MoveraDriveGames.capturingHorizontal.value = false;
  });

  group('Filbyte engine', () {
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
      expect(e.crashed, isFalse);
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

  group('Hämta resenären engine', () {
    void runTurns(PickupEngine e, {required bool swipe}) {
      for (var i = 0; i < 60 * 14 && e.phase == DriveRoundPhase.playing; i++) {
        if (swipe && e.waitingForTurn) e.steer(e.nextTurn);
        e.step(1 / 60);
      }
    }

    test('reaching the pin wins with time left', () {
      final e = PickupEngine()..start();
      runTurns(e, swipe: true);
      expect(e.won, isTrue);
      expect(e.secondsLeft, greaterThan(0));
      expect(e.stars, inInclusiveRange(1, 3));
    });

    test('no turn swipes: the timer runs out and the race is lost', () {
      final e = PickupEngine()..start();
      runTurns(e, swipe: false);
      expect(e.phase, DriveRoundPhase.over);
      expect(e.won, isFalse);
      expect(e.stars, 0);
    });

    test('a wrong-way swipe costs time and does not turn', () {
      final e = PickupEngine()..start();
      while (!e.waitingForTurn) {
        e.step(1 / 60);
      }
      final t0 = e.t;
      e.steer(-e.nextTurn);
      expect(e.t, closeTo(t0 + 0.5, 1e-9));
      expect(e.waitingForTurn, isTrue);
    });

    test('stars by time left', () {
      expect(pickupStars(5), 3);
      expect(pickupStars(4.5), 3);
      expect(pickupStars(3), 2);
      expect(pickupStars(1), 1);
      expect(pickupStars(6, won: false), 0);
    });
  });

  test('best score is kept on the phone and only rises', () async {
    expect(await DriveGameBest.read('filbyte'), 0);
    expect(await DriveGameBest.offer('filbyte', 7), 7);
    expect(await DriveGameBest.offer('filbyte', 3), 7);
    final p = await SharedPreferences.getInstance();
    expect(p.getInt(DriveGameBest.key('filbyte')), 7);
  });

  testWidgets('chooser: two buttons open each game; back returns to it', (
    tester,
  ) async {
    final key = GlobalKey<MoveraDriveGamesState>();
    await tester.pumpWidget(_app(MoveraDriveGames(key: key, onClose: () {})));
    expect(find.text('Välj ett spel'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('drive-game-pick-filbyte')));
    await tester.pumpAndSettle();
    expect(key.currentState!.game, DriveGame.filbyte);
    expect(find.byKey(const ValueKey('drive-game-ready')), findsOneWidget);
    await tester.tap(find.text('Välj spel'));
    await tester.pumpAndSettle();
    expect(key.currentState!.game, isNull);
    await tester.tap(find.byKey(const ValueKey('drive-game-pick-pickup')));
    await tester.pumpAndSettle();
    expect(key.currentState!.game, DriveGame.pickup);
  });

  testWidgets(
    'horizontal swipe is consumed only while playing; lane changes on swipe',
    (tester) async {
      final key = GlobalKey<MoveraDriveGamesState>();
      var outer = 0;
      await tester.pumpWidget(
        _app(
          GestureDetector(
            onHorizontalDragEnd: (_) => outer++,
            child: MoveraDriveGames(
              key: key,
              random: math.Random(1),
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('drive-game-pick-filbyte')));
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('drive-game-surface'));
      // Before the start: the swipe reaches the outer (card stack) detector.
      await tester.dragFrom(
        tester.getTopLeft(surface) + const Offset(40, 70),
        const Offset(-120, 0),
      );
      await tester.pump();
      expect(outer, 1);
      expect(MoveraDriveGames.capturingHorizontal.value, isFalse);

      await tester.tap(find.byKey(const ValueKey('drive-game-start')));
      await tester.pump();
      expect(MoveraDriveGames.capturingHorizontal.value, isTrue);
      await tester.dragFrom(
        tester.getTopLeft(surface) + const Offset(40, 70),
        const Offset(120, 0),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(outer, 1);
      expect(key.currentState!.filbyte!.lane, 2);

      // Game over: swipes go back to the card stack.
      await tester.pump(const Duration(milliseconds: 400));
      key.currentState!.filbyte!.placeObstacle(2, FilbyteEngine.carY);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(key.currentState!.phase, DriveRoundPhase.over);
      expect(MoveraDriveGames.capturingHorizontal.value, isFalse);
      expect(find.byKey(const ValueKey('drive-game-over')), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.dragFrom(
        tester.getTopLeft(surface) + const Offset(40, 70),
        const Offset(-120, 0),
      );
      await tester.pump();
      expect(outer, 2);
    },
  );

  testWidgets('a vertical drag is not taken by the game while playing', (
    tester,
  ) async {
    var vertical = 0;
    final key = GlobalKey<MoveraDriveGamesState>();
    await tester.pumpWidget(
      _app(
        GestureDetector(
          onVerticalDragEnd: (_) => vertical++,
          child: MoveraDriveGames(key: key, onClose: () {}),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('drive-game-pick-pickup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('drive-game-start')));
    await tester.pump();
    await tester.dragFrom(
      tester.getTopLeft(find.byKey(const ValueKey('drive-game-surface'))) +
          const Offset(40, 200),
      const Offset(0, -120),
    );
    await tester.pump();
    expect(vertical, 1);
  });

  testWidgets('pauses while the card is hidden or the app is in background', (
    tester,
  ) async {
    final key = GlobalKey<MoveraDriveGamesState>();
    Widget game(bool visible) => _app(
      MoveraDriveGames(
        key: key,
        visible: visible,
        random: math.Random(1),
        onClose: () {},
      ),
    );
    await tester.pumpWidget(game(true));
    await tester.tap(find.byKey(const ValueKey('drive-game-pick-pickup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('drive-game-start')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final e = key.currentState!.pickup!;
    expect(e.t, greaterThan(0));

    await tester.pumpWidget(game(false));
    final t1 = e.t;
    await tester.pump(const Duration(seconds: 2));
    expect(e.t, t1);
    expect(key.currentState!.paused, isTrue);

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

  testWidgets('closes by itself when a driver accepts', (tester) async {
    var closed = 0;
    Widget game(bool active) =>
        _app(MoveraDriveGames(active: active, onClose: () => closed++));
    await tester.pumpWidget(game(true));
    await tester.pumpWidget(game(false));
    await tester.pump();
    expect(closed, 1);
  });
}
