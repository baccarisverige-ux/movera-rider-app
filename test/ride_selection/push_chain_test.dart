// The sums of the push (owner 2026-12-23, job-11-push-both-ways.mp4): order
// of the touches, no overlap at any place, both ways, turning back, one tap
// a touch, no jump.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/push_chain.dart';

/// Three rides, a heading that is one part with the chosen ride, the ride.
const _gaps = [26.0, 30.0, 18.0, 0.0];
const _top = 430.0;
const _way = 309.0;

void main() {
  late PushChain chain;
  setUp(() => chain = PushChain());

  void at(double share, {List<double> gaps = _gaps, double home = 0}) =>
      chain.move(
        gaps: gaps,
        home: home,
        top: _top,
        share: share,
        sheet: share * _way,
      );

  void sound(String when, {List<double> gaps = _gaps}) {
    for (var i = 0; i < gaps.length; i++) {
      final used = chain.lifts[i + 1] - chain.lifts[i];
      expect(used, inInclusiveRange(-1e-9, gaps[i] + 1e-9), reason: when);
    }
  }

  test(
    'closing: the chosen ride first, then the rows one by one from it up',
    () {
      final started = <int>[];
      for (var s = 0; s <= 1000; s++) {
        at(s / 1000);
        sound('closing $s');
        expect(chain.lifts.last, closeTo(_top * s / 1000, 1e-6));
        for (var i = 4; i >= 0; i--) {
          if (chain.lifts[i] > 0.001 && !started.contains(i)) started.add(i);
        }
      }
      expect(started, [4, 3, 2, 1, 0]);
      expect(chain.touches, 3, reason: 'the heading is no touch of its own');
      expect(chain.lifts, everyElement(_top), reason: 'all under the edge');
      expect(chain.hold, 0);
    },
  );

  test('opening: the first row first, the chosen ride last; each at home', () {
    at(0);
    at(1);
    chain.touches = 0;
    final started = <int>[];
    for (var s = 1000; s >= 0; s--) {
      at(s / 1000);
      sound('opening $s');
      for (var i = 0; i < 5; i++) {
        if (chain.lifts[i] < _top - 0.001 && !started.contains(i)) {
          started.add(i);
        }
      }
    }
    expect(started, [0, 1, 2, 3, 4]);
    expect(chain.touches, 3);
    expect(chain.lifts, everyElement(closeTo(0, 1e-9)));
    expect(chain.hold, 0);
  });

  test(
    'turning back anywhere: no jump, no overlap, all at home at the end',
    () {
      final random = math.Random(7);
      for (var run = 0; run < 40; run++) {
        final gaps = [
          for (var i = 0; i < 1 + random.nextInt(8); i++)
            random.nextInt(5) == 0 ? 0.0 : 6 + random.nextDouble() * 34,
        ];
        chain = PushChain();
        var s = 0.0;
        at(s, gaps: gaps);
        while (random.nextInt(60) != 0) {
          final to = random.nextDouble();
          final steps = 1 + ((to - s).abs() * 200).ceil();
          final from = s;
          for (var i = 1; i <= steps; i++) {
            final before = [...chain.lifts];
            final held = chain.hold;
            s = from + (to - from) * i / steps;
            at(s, gaps: gaps);
            sound('run $run', gaps: gaps);
            final moved = (to - from).abs() / steps * _top;
            for (var r = 0; r < before.length; r++) {
              // At the middle stop the rows under the edge fall into line,
              // out of sight; every other step is as small as the finger's.
              if (s > 0.98) continue;
              expect(
                (chain.lifts[r] - before[r]).abs(),
                lessThan(moved * 4 + 0.01),
                reason: 'run $run row $r at $s',
              );
            }
            // The drawn sheet never goes against the finger.
            final finger = (to - from) / steps * _way;
            expect(
              (finger - (chain.hold - held)) * finger.sign,
              greaterThan(-0.02),
              reason: 'run $run at $s',
            );
          }
        }
        for (var i = 100; i >= 0; i--) {
          at(math.min(s, i / 100), gaps: gaps);
        }
        expect(chain.lifts, everyElement(closeTo(0, 1e-6)));
      }
    },
  );

  test('a finger that shakes around a touch gives one tap', () {
    double? touched;
    for (var s = 0; s <= 1000 && touched == null; s++) {
      at(s / 1000);
      if (chain.touches == 1) touched = s / 1000;
    }
    for (var i = 0; i < 50; i++) {
      at(touched! + (i.isEven ? -0.008 : 0.004));
    }
    expect(chain.touches, 1);
    at(touched! - 0.05);
    at(touched + 0.002);
    expect(chain.touches, 2, reason: 'really apart, then a new touch');
  });

  test('held back a little at a touch, never backwards, then free again', () {
    var most = 0.0;
    var slowest = double.infinity;
    double? before;
    for (var s = 0; s <= 3090; s++) {
      final sheet = s / 10;
      at(sheet / _way);
      final drawn = sheet - chain.hold;
      if (before != null) slowest = math.min(slowest, (drawn - before) / 0.1);
      before = drawn;
      most = math.max(most, chain.hold);
      expect(chain.hold, greaterThanOrEqualTo(0));
    }
    expect(most, inInclusiveRange(3, 10), reason: 'very light, but felt');
    expect(slowest, inInclusiveRange(0.02, 0.6), reason: 'slower, never back');
    at(0.999);
    expect(chain.hold, lessThan(0.3), reason: 'no resistance any more');
  });

  test(
    'nothing over the chosen ride, or it stands over the list: one part',
    () {
      at(0.5, gaps: const []);
      expect(chain.lifts, [_top / 2]);
      chain.move(
        gaps: const [26, 26],
        home: 200,
        top: 100,
        share: 0.5,
        sheet: 150,
      );
      expect(chain.lifts, [150, 150, 150]);
      expect(chain.touches, 0);
      expect(chain.hold, 0);
    },
  );
}
