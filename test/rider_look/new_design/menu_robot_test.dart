// Owner 2027-01-02, the films robot-close and robot-screen: the support robot
// on the menu moves, says "Hey" and goes on blinking every three seconds.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/widgets/menu_robot.dart';

void main() {
  const moving = ValueKey('menu-robot-moving');
  const still = ValueKey('menu-support-robot');
  const hey = ValueKey('menu-robot-hey');

  setUp(() => MenuRobot.moves = true);
  tearDown(() => MenuRobot.moves = false);

  Future<void> open(
    WidgetTester t, {
    bool reduced = false,
    bool bubble = true,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Center(child: MenuRobot(bubble: bubble)),
        ),
      ),
    );
    // The pictures are read outside the test's own clock.
    for (var i = 0; i < 20 && find.byKey(moving).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
  }

  test('the timetable of the film', () {
    // Eyes closed at .5 and 2.12 s, then every three seconds from 12 on.
    for (final at in [.5, 2.12, 12.0, 15.0, 18.0, 300.0]) {
      expect(MenuRobotFilm.lids(at), closeTo(1, .001), reason: '$at');
    }
    for (final at in [0.0, 1.5, 7.0, 10.5, 13.5, 16.5, 301.5]) {
      expect(MenuRobotFilm.lids(at), 0, reason: '$at');
    }
    expect(MenuRobotFilm.look(1.6), closeTo(-17, .01));
    expect(MenuRobotFilm.look(2.9), closeTo(17, .01));
    expect(MenuRobotFilm.smile(4.5), closeTo(1, .01));
    expect(MenuRobotFilm.turnPicture(5.2), 0);
    expect(MenuRobotFilm.turnPicture(5.83), 35);
    expect(MenuRobotFilm.turnPicture(6.5), 0);
    expect(MenuRobotFilm.arm(7.5), 1);
    expect(MenuRobotFilm.arm(10), 0);
    // "Hey" comes at 6.95 s and stays.
    expect(MenuRobotFilm.heyShown(6.9), 0);
    for (final at in [7.5, 20.0, 1000.0]) {
      expect(MenuRobotFilm.heyShown(at), 1);
      expect(MenuRobotFilm.heyGrow(at), 1);
    }
    // At rest: nothing turns or leans any more.
    expect(MenuRobotFilm.lean(100), closeTo(0, 1e-9));
    expect(MenuRobotFilm.look(100), closeTo(0, 1e-9));
  });

  testWidgets('it moves through the whole film', (t) async {
    await open(t);
    expect(find.byKey(moving), findsOneWidget);
    expect(find.byKey(still), findsNothing);
    for (var i = 0; i < 130; i++) {
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
    }
    expect(t.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('with "reduce motion" it stands still, the bubble beside it', (
    t,
  ) async {
    await open(t, reduced: true);
    expect(find.byKey(moving), findsNothing);
    expect(find.byKey(still), findsOneWidget);
    expect(find.byKey(hey), findsOneWidget);
    await t.pumpAndSettle();
    // Switched on while it moves: still at once.
    await t.pumpWidget(const SizedBox());
    await open(t);
    expect(find.byKey(moving), findsOneWidget);
    await open(t, reduced: true);
    expect(find.byKey(moving), findsNothing);
    expect(find.byKey(hey), findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('without room there is no bubble', (t) async {
    await open(t, reduced: true, bubble: false);
    expect(find.byKey(hey), findsNothing);
  });

  testWidgets('a page over the menu stops it', (t) async {
    await open(t);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push<void>(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
  });
}
