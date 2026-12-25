// The sums of the push: one lift for the whole list (owner 2026-12-25: no
// card gives way, no space closes), and one tick for a card that goes under
// the sheet's top.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/presentation/push_chain.dart';

void main() {
  test('the list goes with the sheet until the chosen frame is on the line, '
      'then stays there; the same way back', () {
    final chain = PushChain();
    double at(double sheet) {
      chain.move(base: 20, stuck: sheet - 100, sheet: sheet);
      return chain.lift;
    }

    expect(at(0), 20);
    expect(at(120), 20, reason: 'just on the line');
    expect(at(121), 21, reason: 'stuck: a point for a point');
    final down = [for (var s = 0; s <= 400; s++) at(s.toDouble())];
    for (var s = 400; s >= 0; s--) {
      expect(at(s.toDouble()), down[s]);
      if (s > 0) expect(down[s] - down[s - 1], inInclusiveRange(0, 1));
    }
    chain.clear();
    expect(chain.lift, 0);
  });

  test('one card under, one back; a shake at the edge counts once', () {
    final chain = PushChain();
    expect(chain.crossed({0: 50, 1: 150}), 0, reason: 'the first look');
    expect(chain.crossed({0: 1, 1: 101}), 0);
    expect(chain.crossed({0: -7, 1: 93}), 1);
    for (var i = 0; i < 20; i++) {
      expect(chain.crossed({0: i.isEven ? 5 : -5, 1: 100}), 0);
    }
    expect(chain.crossed({0: 7, 1: 107}), 1, reason: 'back');
    expect(chain.crossed({0: -100, 1: -20}), 2, reason: 'a fast swipe');
    chain.forget();
    expect(chain.crossed({0: 40, 1: 140}), 0, reason: 'another list');
  });

  test('a touch holds the sheet a little, never against the finger; the frame '
      'stays on the line under a sheet drawn higher', () {
    final chain = PushChain();
    var drawn = 0.0;
    var most = 0.0;
    for (var s = 0.0; s <= 300; s += 0.5) {
      chain.move(base: 0, stuck: s - 100, sheet: s);
      chain.crossed({0: 160 - s});
      final now = s - chain.hold;
      expect(now, greaterThanOrEqualTo(drawn - 1e-9), reason: 'at $s');
      drawn = now;
      if (chain.hold > most) most = chain.hold;
      chain.drawnStuckAt(s - 100 - chain.hold);
      final free = s - 100 - chain.hold;
      expect(chain.lift, closeTo(free > 0 ? free : 0, 1e-9));
    }
    expect(most, inInclusiveRange(3, 6.5));
    expect(chain.hold, lessThan(0.1), reason: 'it is gone again');
    // Opening holds nothing.
    for (var s = 300.0; s >= 0; s -= 1) {
      chain.move(base: 0, stuck: s - 100, sheet: s);
    }
    expect(chain.hold, 0);
    // The first car has no card to push.
    chain.clear();
    for (var s = 0.0; s <= 150; s++) {
      chain.move(base: 0, stuck: s - 100, sheet: s, pushes: false);
      expect(chain.hold, 0);
    }
  });
}
