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

/// The searching card stack wired as the screens wire it (#738 stack:
/// left/right swipes, full width, dots under the cards).
class _Host extends StatelessWidget {
  const _Host({
    required this.race,
    required this.stackKey,
    this.auto = 0,
    this.width,
    this.onAction,
  });
  final MoveraRaceController race;
  final GlobalKey stackKey;
  final int auto;
  final double? width;
  final ValueChanged<String>? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width ?? 358,
        child: KeyedSubtree(
          key: stackKey,
          child: MoveraRaceInCard(
            race: race,
            stackKey: stackKey,
            stack: SearchingCardStack(
              cards: SearchingSheetSettings.current.shown,
              lang: 'sv',
              autoAdvanceSeconds: auto,
              swipeBlocked: race.capturing,
              onAction: (id) {
                onAction?.call(id);
                // The real guard, as the screens call it.
                if (id == 'game') {
                  race.openGame(
                    frontIsGame: moveraRaceFrontIsGame(
                      stackKey,
                      SearchingSheetSettings.current.shown
                          .map((c) => c.id)
                          .toList(),
                    ),
                  );
                }
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// Taps the real Spela button of the front card.
Future<void> _spela(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey('searching-card-button-game')).hitTestable(),
  );
  await tester.pumpAndSettle();
}

SearchingCardStackState _stack(WidgetTester tester) =>
    tester.state<SearchingCardStackState>(find.byType(SearchingCardStack));

String _front(WidgetTester tester) =>
    SearchingSheetSettings.current.shown[_stack(tester).index].id;

Future<void> _toGame(WidgetTester tester) async {
  while (_front(tester) != 'game') {
    _stack(tester).go(1);
    await tester.pumpAndSettle();
  }
}

/// The front card's rect (the hit-testable copy).
Rect _frontCard(WidgetTester tester) => tester.getRect(
  find.byKey(const ValueKey('searching-card-game')).hitTestable().first,
);

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('sv');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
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
      await tester.pumpWidget(
        _app(
          _Host(race: race, stackKey: GlobalKey()),
          lang: lang,
        ),
      );
      await _toGame(tester);
      await _spela(tester);
      await tester.pumpAndSettle();
      expect(find.text('Movera Race'), findsWidgets, reason: lang);
      await tester.pumpWidget(const SizedBox());
      race.dispose();
    }
  });

  testWidgets(
    'Spela on the card plays the game INSIDE the card (real #738 card rect): '
    'one game, no sheet',
    (tester) async {
      final race = MoveraRaceController(random: math.Random(1));
      addTearDown(race.dispose);
      await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
      await _toGame(tester);
      expect(find.byType(MoveraRace), findsNothing);
      final barriers = find.byType(ModalBarrier).evaluate().length;
      final card = _frontCard(tester);
      await tester.tap(
        find.byKey(const ValueKey('searching-card-button-game')).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(MoveraRace), findsOneWidget);
      expect(tester.getRect(find.byType(MoveraRace)), card);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ModalBarrier).evaluate().length, barriers);
      expect(find.text('Hämta resenären'), findsNothing);
      expect(find.text('Välj ett spel'), findsNothing);
      expect(find.byKey(const ValueKey('race-ready')), findsOneWidget);
    },
  );

  test('the game opens only when the front card is the game card', () {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    race.openGame(frontIsGame: false);
    expect(race.open, isFalse);
    race.openGame(frontIsGame: true);
    expect(race.open, isTrue);
  });

  test('no notifyListeners after dispose (late best-score read)', () async {
    final race = MoveraRaceController(random: math.Random(1));
    var calls = 0;
    race.addListener(() => calls++);
    race.openGame(frontIsGame: true);
    race.dispose();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(calls, 1);
  });

  /// 9 x 8 start points over the whole card.
  List<Offset> grid(Rect r) => [
    for (var i = 0; i < 9; i++)
      for (var j = 0; j < 8; j++)
        Offset(
          r.left + r.width * (i + 0.5) / 9,
          r.top + r.height * (j + 0.5) / 8,
        ),
  ];

  testWidgets(
    'idle (before the start and after game over): a horizontal swipe from '
    'ANY point of the card changes the card (9x8 grid)',
    (tester) async {
      for (final over in [false, true]) {
        for (final p in grid(const Rect.fromLTWH(0, 0, 1, 1))) {
          final race = MoveraRaceController(random: math.Random(1));
          await tester.pumpWidget(
            _app(_Host(race: race, stackKey: GlobalKey())),
          );
          await _toGame(tester);
          await _spela(tester);
          await tester.pumpAndSettle();
          if (over) {
            race.start();
            race.engine.placeObstacle(race.engine.lane, FilbyteEngine.carY);
            await tester.pump(const Duration(milliseconds: 16));
            await tester.pump(const Duration(milliseconds: 16));
            await tester.pumpAndSettle();
            expect(race.engine.phase, DriveRoundPhase.over);
          }
          final r = tester.getRect(find.byType(MoveraRace));
          final at = Offset(r.left + r.width * p.dx, r.top + r.height * p.dy);
          await tester.timedDragFrom(
            at,
            const Offset(-160, 0),
            const Duration(milliseconds: 200),
          );
          await tester.pumpAndSettle();
          expect(_front(tester), isNot('game'), reason: 'over=$over at $p');
          expect(race.open, isFalse, reason: 'over=$over at $p');
          await tester.pumpWidget(const SizedBox());
          race.dispose();
        }
      }
    },
  );

  testWidgets(
    'playing: a horizontal swipe from ANY point of the card steers and never '
    'changes the card (9x8 grid, hint bar and pills included)',
    (tester) async {
      final race = MoveraRaceController(random: math.Random(1));
      addTearDown(race.dispose);
      await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
      await _toGame(tester);
      await _spela(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('race-start')));
      await tester.pump();
      race.engine.holdSpawns();
      expect(race.capturing.value, isTrue);
      final r = tester.getRect(find.byType(MoveraRace));
      var dir = 1;
      for (final p in grid(r)) {
        final before = race.engine.lane;
        final want = (before + dir).clamp(0, 2);
        if (want == before) dir = -dir;
        await tester.timedDragFrom(
          p,
          Offset(90.0 * dir, 0),
          const Duration(milliseconds: 120),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(race.engine.lane, (before + dir).clamp(0, 2), reason: '$p');
        expect(_front(tester), 'game', reason: '$p');
        expect(race.engine.phase, DriveRoundPhase.playing);
      }
    },
  );

  testWidgets('a steering swipe still in flight when the car crashes does '
      'not close the game', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
    await _toGame(tester);
    await _spela(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    final r = tester.getRect(find.byType(MoveraRace));
    final g = await tester.startGesture(r.center);
    race.engine.holdSpawns();
    await g.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 400));
    race.engine.placeObstacle(race.engine.lane, FilbyteEngine.carY);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(race.engine.phase, DriveRoundPhase.over);
    await g.moveBy(const Offset(-120, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await g.up();
    await tester.pumpAndSettle();
    expect(race.open, isTrue);
    expect(_front(tester), 'game');
    expect(find.byKey(const ValueKey('race-over')), findsOneWidget);
  });

  testWidgets('game over and Spela igen stay inside the card', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
    await _toGame(tester);
    await _spela(tester);
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byType(MoveraRace));
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    race.engine.placeObstacle(race.engine.lane, FilbyteEngine.carY);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pumpAndSettle();
    expect(race.capturing.value, isFalse);
    final over = tester.getRect(find.byKey(const ValueKey('race-over')));
    expect(card.contains(over.center), isTrue);
    expect(find.byKey(const ValueKey('race-stars-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    expect(race.engine.phase, DriveRoundPhase.playing);
    expect(_front(tester), 'game');
  });

  testWidgets('a vertical drag on the game card moves the sheet, not the '
      'game or the cards', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    var vertical = 0;
    await tester.pumpWidget(
      _app(
        GestureDetector(
          onVerticalDragEnd: (_) => vertical++,
          child: _Host(race: race, stackKey: GlobalKey()),
        ),
      ),
    );
    await _toGame(tester);
    await _spela(tester);
    await tester.pumpAndSettle();
    final r = tester.getRect(find.byType(MoveraRace));
    await tester.dragFrom(r.center, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(vertical, 1);
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    await tester.dragFrom(r.center, const Offset(0, -120));
    await tester.pump();
    expect(vertical, 2);
    expect(_front(tester), 'game');
  });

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
    race.openGame(frontIsGame: true);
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

  testWidgets('pauses while a modal covers the screen (route not current)', (
    tester,
  ) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    race.openGame(frontIsGame: true);
    await tester.pumpWidget(
      _app(
        SizedBox(width: 340, height: 360, child: MoveraRace(controller: race)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump();
    race.engine.holdSpawns();
    await tester.pump(const Duration(milliseconds: 200));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('modal')));
    await tester.pumpAndSettle();
    final t1 = race.engine.t;
    await tester.pump(const Duration(seconds: 1));
    expect(race.engine.t, t1);
    nav.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    expect(race.engine.t, greaterThan(t1));
  });

  testWidgets('closes back to the card when a driver accepts', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
    await _toGame(tester);
    await _spela(tester);
    await tester.pumpAndSettle();
    expect(find.byType(MoveraRace), findsOneWidget);
    race.close();
    await tester.pumpAndSettle();
    expect(find.byType(MoveraRace), findsNothing);
    expect(race.capturing.value, isFalse);
  });

  testWidgets('Spela tapped while the game card is leaving (real auto-advance '
      'tick, 44 ms later) does not open the game over the next card', (
    tester,
  ) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(_app(_Host(race: race, stackKey: key, auto: 2)));
    // Auto-advance runs to the game card (index 3).
    while (_front(tester) != 'game') {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(_stack(tester).autoRunning, isTrue);
    final button = tester.getCenter(
      find.byKey(const ValueKey('searching-card-button-game')).first,
    );
    // The next real tick starts the change away from the game card.
    for (var i = 0; i < 200 && _stack(tester).atRest; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 44));
    expect(_stack(tester).atRest, isFalse);
    await tester.tapAt(button);
    await tester.pumpAndSettle();
    expect(race.open, isFalse);
    expect(find.byType(MoveraRace), findsNothing);
  });

  testWidgets('Spela during go(1) + 3 frames does not open the game', (
    tester,
  ) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
    await _toGame(tester);
    final button = tester.getCenter(
      find.byKey(const ValueKey('searching-card-button-game')).first,
    );
    _stack(tester).go(1);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tapAt(button);
    await tester.pumpAndSettle();
    expect(race.open, isFalse);
  });

  testWidgets('the game follows the front card on EVERY frame while the card '
      'moves, and after a width change', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    final key = GlobalKey();
    Widget host(double w) => _app(_Host(race: race, stackKey: key, width: w));
    await tester.pumpWidget(host(358));
    await _toGame(tester);
    await _spela(tester);
    expect(race.open, isTrue);
    for (final v in [0.08, 0.05, 0.03, 0.01, 0.0]) {
      _stack(tester).showTransition(v);
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        tester.getRect(find.byType(MoveraRace)),
        _frontCard(tester),
        reason: 'at $v',
      );
    }
    await tester.pumpWidget(host(300));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(find.byType(MoveraRace)), _frontCard(tester));
    expect(tester.getRect(find.byType(MoveraRace)).width, 300);
  });

  testWidgets('swapping card stacks mid-round throws nothing (per-game '
      'swipe block, trip start)', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final a = MoveraRaceController(random: math.Random(1));
    final b = MoveraRaceController(random: math.Random(2));
    addTearDown(b.dispose);
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            Expanded(
              child: _Host(race: a, stackKey: GlobalKey()),
            ),
            Expanded(
              child: _Host(race: b, stackKey: GlobalKey()),
            ),
          ],
        ),
      ),
    );
    a.openGame(frontIsGame: true);
    a.start();
    await tester.pump(const Duration(milliseconds: 16));
    expect(a.capturing.value, isTrue);
    expect(b.capturing.value, isFalse);
    // Trip start: the searching stack (a) leaves, the trip stack (b) stays.
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            Expanded(
              child: _Host(race: b, stackKey: GlobalKey()),
            ),
          ],
        ),
      ),
    );
    a.dispose();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dispose during a round throws nothing', (tester) async {
    final race = MoveraRaceController(random: math.Random(1));
    await tester.pumpWidget(_app(_Host(race: race, stackKey: GlobalKey())));
    await _toGame(tester);
    await _spela(tester);
    await tester.tap(find.byKey(const ValueKey('race-start')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    race.dispose();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on the open game never reaches the hidden card Spela', (
    tester,
  ) async {
    final race = MoveraRaceController(random: math.Random(1));
    addTearDown(race.dispose);
    final actions = <String>[];
    await tester.pumpWidget(
      _app(_Host(race: race, stackKey: GlobalKey(), onAction: actions.add)),
    );
    await _toGame(tester);
    final under = tester.getCenter(
      find.byKey(const ValueKey('searching-card-button-game')).first,
    );
    await _spela(tester);
    expect(actions, ['game']);
    await tester.tapAt(under);
    await tester.pumpAndSettle();
    expect(actions, ['game']);
  });
}
