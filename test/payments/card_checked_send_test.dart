import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';

import '../booking/card_check_booking_test.dart'
    show FakeConfirmer, apiError, pi;

/// The bank's check around any request that holds money on a card.
void main() {
  final action = apiError(
    'payment_action_required',
    details: ['paymentIntentId:$pi'],
  );

  /// Answers in order (an ApiError is thrown); returns what was sent.
  Future<(CardSendResult<String>, List<String>, FakeConfirmer)> run(
    List<Object> answers, {
    CardActionResult check = const CardActionSucceeded(),
    bool withRepeat = false,
    bool open = true,
  }) async {
    final sent = <String>[];
    final confirmer = FakeConfirmer(check);
    Future<String> send(String what) async {
      sent.add(what);
      final answer = answers.removeAt(0);
      if (answer is String) return answer;
      throw answer;
    }

    final result = await CardCheckedSend(confirmer, isOpen: () => open).send(
      () => send('same'),
      repeat: withRepeat ? (id) => send('repeat $id') : null,
    );
    return (result, sent, confirmer);
  }

  test('no refusal: sent once', () async {
    final (result, sent, confirmer) = await run(['ok']);
    expect((result as CardSendDone<String>).value, 'ok');
    expect(sent, ['same']);
    expect(confirmer.calls, isEmpty);
  });

  test('bank check: the same request once more', () async {
    final (result, sent, confirmer) = await run([action, 'ok']);
    expect(result, isA<CardSendDone<String>>());
    expect(sent, ['same', 'same']);
    expect(confirmer.calls, [pi]);
  });

  test('bank check: the caller\'s own repeat gets the pi_ id', () async {
    final (_, sent, _) = await run([action, 'ok'], withRepeat: true);
    expect(sent, ['same', 'repeat $pi']);
  });

  test('a second check is refused, never opened', () async {
    final (result, sent, confirmer) = await run([action, action]);
    expect(result, isA<CardSendRefused<String>>());
    expect(sent, hasLength(2));
    expect(confirmer.calls, [pi]);
  });

  test('closed, failed, could not start: nothing more is sent', () async {
    final (closed, a, _) = await run([
      action,
    ], check: const CardActionCancelledByRider());
    expect(closed, isA<CardSendClosed<String>>());
    final (failed, b, _) = await run([action], check: const CardActionFailed());
    expect(failed, isA<CardSendRefused<String>>());
    final (noStart, c, _) = await run([
      action,
    ], check: const CardActionCouldNotStart());
    expect(noStart, isA<CardSendCouldNotStart<String>>());
    final (gone, d, _) = await run([action], open: false);
    expect(gone, isA<CardSendClosed<String>>());
    expect([a, b, c, d], everyElement(['same']));
  });

  test('declined and blocked', () async {
    final (declined, _, _) = await run([apiError('payment_declined')]);
    expect(declined, isA<CardSendRefused<String>>());
    final (blocked, _, _) = await run([
      apiError('card_attempts_blocked', status: 429),
    ]);
    expect(blocked, isA<CardSendBlocked<String>>());
  });

  test('any other refusal is thrown', () async {
    final other = apiError('price_changed_ask', status: 409);
    await expectLater(run([other]), throwsA(same(other)));
  });
}
