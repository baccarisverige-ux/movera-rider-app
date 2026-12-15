import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';

/// Fable security C1 (contract.json#cardPayments.refundDestinationCard): the
/// card part of a refund is written by the server with `destination: "card"`
/// and no `choices`; it always goes back to the card, the rider chooses
/// nothing for it (POST .../destination on it is 409 destination_chosen).
void main() {
  Map<String, Object?> wire({
    String id = 'rfd_card',
    Object? destination = 'card',
    List<Object?>? choices,
    String status = 'done',
  }) => {
    'refundId': id,
    'tripId': 'trp_1',
    'amount': {'amountMinor': 9900, 'currency': 'SEK'},
    'reason': 'Driver took a long way',
    'status': status,
    'destination': destination,
    'payoutStatus': null,
    'createdAt': '2026-12-15T10:00:00Z',
    if (choices != null) 'choices': choices,
  };

  group('RiderRefund.fromWire, destination card', () {
    test('parses as a card refund: back to the card, never waiting', () {
      final r = RiderRefund.fromWire(wire())!;
      expect(r.refundId, 'rfd_card');
      expect(r.amount, const Money(9900, 'SEK'));
      expect(r.destination, 'card');
      expect(r.toCard, isTrue);
      expect(r.waiting, isFalse);
      expect(r.choices, isEmpty);
    });

    test('a card row never offers a choice, even if choices came with it', () {
      final r = RiderRefund.fromWire(
        wire(choices: const ['wallet', 'swish', 'bank']),
      )!;
      expect(r.toCard, isTrue);
      expect(r.choices, isEmpty);
      expect(r.waiting, isFalse);
    });

    test('card is never a choice the app could send', () {
      expect(RefundChoice.fromWire('card'), isNull);
      expect(RefundChoice.values.map((c) => c.wire), isNot(contains('card')));
    });

    test('wallet / Swish / bank and a waiting refund are not card', () {
      for (final d in ['wallet', 'swish', 'bank']) {
        final r = RiderRefund.fromWire(wire(destination: d))!;
        expect(r.toCard, isFalse, reason: d);
        expect(r.destination, d);
        expect(r.waiting, isFalse);
      }
      final waiting = RiderRefund.fromWire(
        wire(destination: null, choices: const ['wallet', 'bank']),
      )!;
      expect(waiting.toCard, isFalse);
      expect(waiting.waiting, isTrue);
      expect(waiting.choices, [RefundChoice.wallet, RefundChoice.bank]);
    });

    test('an unknown destination never crashes parsing and offers nothing', () {
      for (final d in <Object?>[
        'crypto',
        'CARD',
        42,
        true,
        const {'x': 1},
      ]) {
        final r = RiderRefund.fromWire(
          wire(destination: d, choices: const ['wallet']),
        );
        expect(r, isNotNull, reason: '$d');
        expect(r!.toCard, isFalse, reason: '$d');
        expect(r.waiting, isFalse, reason: '$d');
      }
    });
  });
}
