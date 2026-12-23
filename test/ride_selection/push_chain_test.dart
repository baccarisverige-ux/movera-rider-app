// The sums of the push (owner 2026-12-23: the chosen car is stuck on the
// payment line, "so in that moment it push"): nothing before it, the order of
// the touches, no overlap at any place, the same way back, one tap a touch.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/push_chain.dart';

/// a, b, c, a heading that is one part with d, d (chosen), e.
const _gaps = [26.0, 30.0, 18.0, 0.0];
const _chosen = 4;

void main() {
  late PushChain chain;
  setUp(() => chain = PushChain());

  /// The sheet [down] points down; the frame reaches the line at 100.
  void at(
    double down, {
    List<double>? base,
    List<double> gaps = _gaps,
    double tuck = 0,
  }) => chain.move(
    base: base ?? List.filled(gaps.length + 2, 0),
    chosen: gaps.length,
    gaps: gaps,
    stuck: down - 100,
    sheet: down,
    tuck: tuck,
    edge: 11,
  );

  void sound(String when, {List<double> gaps = _gaps}) {
    for (var i = 0; i < gaps.length; i++) {
      final used = chain.lifts[i + 1] - chain.lifts[i];
      expect(used, inInclusiveRange(-1e-9, gaps[i] + 1e-9), reason: when);
    }
  }

  test('one piece until the frame is on the line; then it stands there and '
      'the rows come down onto it, the nearest first', () {
    final stuck = <int>[];
    for (var s = 0; s <= 3000; s++) {
      final down = s / 10;
      at(down);
      sound('$down');
      if (down <= 100) {
        expect(chain.lifts, everyElement(0), reason: 'one piece at $down');
      }
      // On the screen: its own place goes down with the sheet, less the lift.
      expect(
        down - chain.lifts[_chosen],
        closeTo(math.min(down, 100), 1e-9),
        reason: 'the frame stands on the line',
      );
      for (var i = _chosen; i >= 0; i--) {
        if (chain.lifts[i] > 0.001 && !stuck.contains(i)) stuck.add(i);
      }
      expect(chain.lifts.last, 0, reason: 'the row under it goes on down');
    }
    expect(stuck, [4, 3, 2, 1, 0]);
    expect(chain.touches, 4, reason: 'the line, c, b, a; the heading is d\'s');
  });

  test('the same way back: the place of every row is one function of the '
      'sheet, also with turns', () {
    final way = <int, List<double>>{};
    for (var s = 0; s <= 300; s++) {
      at(s.toDouble());
      way[s] = [...chain.lifts];
    }
    final random = math.Random(5);
    var s = 300;
    for (var turn = 0; turn < 60; turn++) {
      final to = random.nextInt(301);
      while (s != to) {
        s += to > s ? 1 : -1;
        at(s.toDouble());
        expect(chain.lifts, way[s], reason: 'at $s');
      }
    }
  });

  test('random rows, turns and starts: no jump, no overlap, the sheet never '
      'goes against the finger', () {
    final random = math.Random(7);
    for (var run = 0; run < 60; run++) {
      final gaps = [
        for (var i = 0; i < 1 + random.nextInt(8); i++)
          random.nextInt(5) == 0 ? 0.0 : 6 + random.nextDouble() * 34,
      ];
      chain = PushChain();
      var s = random.nextDouble() * 300;
      at(s, gaps: gaps);
      while (random.nextInt(40) != 0) {
        final to = random.nextDouble() * 400;
        final steps = 1 + (to - s).abs().ceil();
        final from = s;
        for (var i = 1; i <= steps; i++) {
          final before = [...chain.lifts];
          final held = chain.hold;
          s = from + (to - from) * i / steps;
          at(s, gaps: gaps);
          sound('run $run', gaps: gaps);
          final finger = (to - from) / steps;
          for (var r = 0; r < before.length; r++) {
            expect(
              (chain.lifts[r] - before[r]).abs(),
              lessThanOrEqualTo(finger.abs() + 1e-6),
              reason: 'run $run row $r',
            );
          }
          if (finger != 0) {
            expect(
              (finger - (chain.hold - held)) * finger.sign,
              greaterThan(-0.06),
              reason: 'run $run at $s',
            );
          }
        }
      }
    }
  });

  test('stuck from the first moment: the push begins at once', () {
    chain.move(
      base: List.filled(6, 0),
      chosen: _chosen,
      gaps: _gaps,
      stuck: 0,
      sheet: 0,
    );
    at(100);
    at(101);
    expect(chain.lifts[_chosen], 1);
    expect(chain.touches, greaterThanOrEqualTo(1));
  });

  test('a finger that shakes on the line gives one tap', () {
    for (var s = 0; s <= 100; s++) {
      at(s.toDouble());
    }
    expect(chain.touches, 1);
    for (var i = 0; i < 50; i++) {
      at(i.isEven ? 97 : 101);
    }
    expect(chain.touches, 1);
    at(85);
    at(100);
    expect(chain.touches, 2, reason: 'really off it, then a new touch');
  });

  test('held back a little on the line, lighter at the next ones, never '
      'backwards', () {
    var line = 0.0;
    var slowest = double.infinity;
    double? before;
    for (var s = 0; s <= 3000; s++) {
      final down = s / 10;
      at(down);
      if (down < 118) line = math.max(line, chain.hold);
      if (down < 100) expect(chain.hold, lessThan(0.5));
      final drawn = down - chain.hold;
      if (before != null) slowest = math.min(slowest, (drawn - before) / 0.1);
      before = drawn;
    }
    expect(line, inInclusiveRange(4, 5));
    expect(slowest, inInclusiveRange(0.02, 0.6));
  });

  test(
    'a tap: the rows keep the lifts they have until the new one is stuck',
    () {
      // d was on the line, then b (row 1) is tapped.
      for (var s = 0; s <= 160; s++) {
        at(s.toDouble());
      }
      final kept = [...chain.lifts];
      chain.move(
        base: kept,
        chosen: 1,
        gaps: _gaps.sublist(0, 1),
        stuck: -40,
        sheet: 160,
      );
      expect(chain.lifts, kept);
    },
  );

  test(
    'at the very end the rows over it are wholly under the sheet\'s top',
    () {
      for (var s = 0; s <= 300; s++) {
        at(s.toDouble(), tuck: ((s - 240) / 60).clamp(0.0, 1.0));
        for (var i = 0; i < _chosen; i++) {
          expect(
            chain.lifts[i + 1] - chain.lifts[i],
            lessThanOrEqualTo(_gaps[i] + 1e-9),
          );
        }
      }
      for (var i = 0; i < _chosen; i++) {
        expect(chain.lifts[i], closeTo(chain.lifts[_chosen] + 11, 1e-9));
      }
    },
  );
}
