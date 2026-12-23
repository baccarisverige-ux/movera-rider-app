import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'c9_slow_server_harness.dart';

/// Job C9 (owner 2026-12-22, "Some of screen was missing, them come
/// late"): the Payments tab of Wallet & Payments built itself part by part,
/// each read waiting for the one before. With a slow server:
/// - every read starts at once;
/// - at the first opening nothing jumps: once a part is seen it stays
///   where it is, and no value is shown that is then changed;
/// - the mark is never on Pay in car while the default is not known;
/// - one failed or very slow read never hides the others.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const fast = Duration(milliseconds: 300);
  const slow = Duration(seconds: 1);

  void printFrames(String name, List<Seen> frames) {
    // ignore: avoid_print
    print('--- $name\n${frames.join('\n')}');
  }

  /// The first frame from which nothing changes any more.
  Duration settledAt(List<Seen> frames) => frames.last.at;

  for (final delay in [fast, slow]) {
    final ms = delay.inMilliseconds;

    testWidgets('$ms ms per answer: every read starts at once', (t) async {
      final server = SlowServer(delay);
      final frames = await openAndWatch(t, server);
      printFrames('first opening, $ms ms', frames);
      // ignore: avoid_print
      print('starts: ${server.starts}');
      expect(server.starts.keys.toSet(), SlowServer.reads.toSet());
      for (final MapEntry(:key, :value) in server.starts.entries) {
        expect(
          value,
          lessThanOrEqualTo(const Duration(milliseconds: 50)),
          reason: '$key started late',
        );
      }
      // All of it is there after about one answer, not one after another.
      expect(settledAt(frames), lessThanOrEqualTo(delay * 1.5));
      final end = frames.last;
      expect(
        end.parts,
        containsAll(<String>[
          'refund',
          'payingAs',
          'balance',
          'voucher',
          'heading',
          'apple',
          'cash',
          'card:pm_visa',
          'addCard',
        ]),
      );
      expect(end.balance, contains('50,00'));
      expect(end.marked, 'card:pm_visa');
    });

    testWidgets('$ms ms per answer: nothing jumps at the first opening', (
      t,
    ) async {
      final frames = await openAndWatch(t, SlowServer(delay));
      final firstPlace = <String, double>{};
      String? firstBalance;
      for (final frame in frames) {
        for (final MapEntry(:key, :value) in frame.places.entries) {
          final was = firstPlace.putIfAbsent(key, () => value);
          expect(
            value,
            was,
            reason: '$key moved at ${frame.at.inMilliseconds} ms',
          );
        }
        firstBalance ??= frame.balance;
        if (frame.balance != null) {
          expect(
            frame.balance,
            firstBalance,
            reason: 'the balance changed at ${frame.at.inMilliseconds} ms',
          );
        }
      }
    });
  }

  testWidgets('the mark is never on Pay in car while the default is unknown', (
    t,
  ) async {
    final frames = await openAndWatch(
      t,
      SlowServer(fast, delays: {'defaults': slow}),
    );
    printFrames('default after 1 s', frames);
    for (final frame in frames) {
      expect(
        frame.marked,
        isNot('cash'),
        reason: 'Pay in car marked at ${frame.at.inMilliseconds} ms',
      );
    }
    expect(frames.last.marked, 'card:pm_visa');
  });

  for (final failing in ['refunds', 'balance', 'cards', 'defaults']) {
    testWidgets('$failing fails: the others still show', (t) async {
      final frames = await openAndWatch(t, SlowServer(fast, fails: {failing}));
      final end = frames.last;
      expect(
        end.parts,
        containsAll(<String>[
          'payingAs',
          // A failed balance keeps its place as a quiet block, never a
          // "0,00 kr" that is not true.
          if (failing == 'balance') 'balanceQuiet' else 'balance',
          'heading',
          'apple',
          'cash',
        ]),
      );
      if (failing != 'refunds') expect(end.parts, contains('refund'));
      if (failing != 'cards') expect(end.parts, contains('card:pm_visa'));
      if (failing != 'balance') expect(end.balance, contains('50,00'));
    });
  }

  testWidgets('a balance that takes 20 s never holds the rest', (t) async {
    final frames = await openAndWatch(
      t,
      SlowServer(fast, delays: {'balance': const Duration(seconds: 20)}),
      length: const Duration(seconds: 21),
    );
    printFrames('balance after 20 s', frames);
    final at3s = frames.lastWhere((f) => f.at <= const Duration(seconds: 3));
    expect(
      at3s.parts,
      containsAll(<String>[
        'refund',
        'payingAs',
        'heading',
        'apple',
        'cash',
        'card:pm_visa',
      ]),
    );
    expect(at3s.marked, 'card:pm_visa');
    expect(frames.last.balance, contains('50,00'));
  });
}
