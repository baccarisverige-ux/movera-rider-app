import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/payments/application/payment_screen_memory.dart';
import 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'c9_slow_server_harness.dart';

/// Job C9 (owner 2026-12-22): what was known earlier in this app run for
/// THIS rider shows at once when the Payments tab opens again, then is
/// corrected in place; nothing of a rider is left after a sign-out or
/// another rider's sign-in.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const all = <String>[
    'refund',
    'payingAs',
    'balance',
    'voucher',
    'heading',
    'apple',
    'cash',
    'card:pm_visa',
    'addCard',
  ];

  for (final delay in const [
    Duration.zero,
    Duration(milliseconds: 300),
    Duration(seconds: 1),
  ]) {
    final ms = delay.inMilliseconds;
    testWidgets('second opening, $ms ms per answer: all of it at once, '
        'corrected in place', (t) async {
      final memory = PaymentScreenMemory();
      await openAndWatch(
        t,
        SlowServer(const Duration(milliseconds: 300)),
        memory: memory,
        length: const Duration(seconds: 2),
      );
      // Meanwhile the balance changed on the server.
      final frames = await openAndWatch(
        t,
        SlowServer(delay, balanceMinor: 7000),
        memory: memory,
        length: const Duration(seconds: 2),
      );
      // ignore: avoid_print
      print('--- second opening, $ms ms\n${frames.join('\n')}');
      final first = frames.first;
      expect(first.at, Duration.zero);
      expect(first.parts, all);
      expect(first.marked, 'card:pm_visa');
      for (final frame in frames) {
        expect(
          frame.places,
          first.places,
          reason: 'moved at ${frame.at.inMilliseconds} ms',
        );
      }
      expect(frames.last.balance, contains('70,00'));
      if (delay > Duration.zero) {
        expect(first.balance, contains('50,00'));
        expect(frames, hasLength(2));
        expect(frames.last.at, delay);
      }
    });
  }

  testWidgets('a tap while the default is read wins over its late answer', (
    t,
  ) async {
    final server = SlowServer(
      const Duration(milliseconds: 300),
      delays: {'defaults': const Duration(seconds: 1)},
    );
    final controller = server.controller(memory: PaymentScreenMemory());
    await openAndWatch(
      t,
      server,
      controller: controller,
      length: const Duration(milliseconds: 500),
    );
    final cash = controller.rows.firstWhere((r) => r.value.method == 'cash');
    await controller.select(cash);
    await t.pump(const Duration(seconds: 1));
    expect(controller.selected, cash.value);
  });

  group('nothing of a rider is left', () {
    void fill(PaymentScreenMemory memory) {
      memory.screen = const PaymentScreenSnapshot(
        business: false,
        rows: [],
        selected: null,
        balance: Money(5000, 'SEK'),
        balanceKnown: true,
        canAddCard: true,
        canAddVoucher: true,
      );
      memory.refunds = (
        waiting: const [],
        toCard: const [],
        refunded: const [],
      );
    }

    test('after a sign-out', () async {
      final memory = appPaymentScreenMemory();
      fill(memory);
      UserDataWipe.resetInMemory();
      expect(memory.isEmpty, isTrue);
    });

    test('after another rider signs in', () async {
      final memory = appPaymentScreenMemory();
      await UserDataWipe.enterSessionAs('phone:+46700000001');
      fill(memory);
      await UserDataWipe.enterSessionAs('phone:+46700000001');
      expect(memory.isEmpty, isFalse, reason: 'the same rider keeps it');
      await UserDataWipe.enterSessionAs('phone:+46700000002');
      expect(memory.isEmpty, isTrue);
    });

    test('the memory is the app saved cards\' companion', () {
      expect(
        identical(appPaymentScreenMemory(), appPaymentScreenMemory()),
        isTrue,
      );
      AppScope.instance.savedCards.clearLocal();
      expect(appPaymentScreenMemory().isEmpty, isTrue);
    });

    testWidgets('the next opening after a sign-out starts quiet', (t) async {
      final memory = appPaymentScreenMemory();
      await openAndWatch(
        t,
        SlowServer(const Duration(milliseconds: 300)),
        memory: memory,
        length: const Duration(seconds: 1),
      );
      expect(memory.isEmpty, isFalse);
      UserDataWipe.resetInMemory();
      final frames = await openAndWatch(
        t,
        SlowServer(const Duration(milliseconds: 300), refunds: false),
        memory: memory,
        length: const Duration(seconds: 1),
      );
      expect(frames.first.parts, isEmpty);
      expect(frames.first.balance, isNull);
    });
  });
}
