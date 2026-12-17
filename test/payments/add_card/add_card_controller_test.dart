import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/add_card_controller.dart';
import 'package:movera_rider/features/payments/data/card_setup_repository.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';

import 'add_card_fakes.dart';

/// Payment screens D-3 (Add card v2): the 0 kr card check, Fable rules
/// a (save fails → Try again sends only the save), b (double tap = one
/// check), c (leaving mid-check: nothing saved, nothing shown), and the
/// error reasons (429 with / without reason, limits, card off, network).
void main() {
  Future<AddCardController> ready(AddFlow f) async {
    final c = f.controller();
    await c.start();
    c.cardChanged(complete: true);
    return c;
  }

  test(
    'happy path: setup → Stripe confirm (secret + key) → save pm_ → list read again',
    () async {
      final f = AddFlow();
      final c = f.controller();
      expect(c.stage, AddCardStage.starting);
      await c.start();
      expect(c.stage, AddCardStage.ready);
      expect(c.consentText, 'Server consent text.');
      expect(c.canSubmit, isFalse, reason: 'card not complete yet');
      c.cardChanged(complete: true);
      expect(c.canSubmit, isTrue);
      final card = await c.submit();
      expect(card, newCard);
      expect(f.confirm.calls, [(testSecret, testKey)]);
      expect(f.setup.saved, [testPm]);
      expect(f.refreshes, 1);
      expect(c.stage, AddCardStage.added);
    },
  );

  test(
    'no consent text from the server → null (the page shows the contract text)',
    () async {
      final f = AddFlow(consentText: null);
      final c = f.controller();
      await c.start();
      expect(c.consentText, isNull);
    },
  );

  test(
    'rule b: two fast taps make one setup-intent and one Stripe confirm',
    () async {
      final f = AddFlow();
      final c = await ready(f);
      f.confirm.gate = Completer();
      final first = c.submit();
      final second = c.submit();
      expect(c.canSubmit, isFalse, reason: 'disabled while checking');
      f.confirm.gate!.complete(const CardSetupAdded(testPm));
      await Future.wait([first, second]);
      expect(f.setup.starts, 1);
      expect(f.confirm.calls, hasLength(1));
      expect(f.setup.saved, [testPm]);
    },
  );

  for (final (name, error) in [
    ('network', apiError(null, code: 'NETWORK')),
    ('5xx', apiError(503, code: 'internal')),
  ]) {
    test(
      'rule a ($name): Stripe ok, save fails → Try again sends ONLY the save',
      () async {
        final f = AddFlow();
        final c = await ready(f);
        f.setup.saveErrors.add(error);
        expect(await c.submit(), isNull);
        expect(c.stage, AddCardStage.saveFailed);
        expect(c.isTryAgain, isTrue);
        expect(c.reason, 'save_failed');
        expect(c.canSubmit, isTrue);
        final card = await c.submit();
        expect(card, newCard);
        expect(f.setup.starts, 1, reason: 'no second setup-intent');
        expect(f.confirm.calls, hasLength(1), reason: 'no second Stripe call');
        expect(f.setup.saved, [testPm, testPm]);
        expect(c.stage, AddCardStage.added);
      },
    );
  }

  test(
    'rule c: leaving mid-check → the late Stripe answer saves nothing, no notify, no throw',
    () async {
      final f = AddFlow();
      final c = await ready(f);
      f.confirm.gate = Completer();
      var notified = 0;
      c.addListener(() => notified++);
      final pending = c.submit();
      final before = notified;
      c.dispose();
      f.confirm.gate!.complete(const CardSetupAdded(testPm));
      expect(await pending, isNull);
      expect(f.setup.saved, isEmpty);
      expect(f.refreshes, 0);
      expect(notified, before);
    },
  );

  for (final (name, error, reason) in [
    (
      '429 card_attempts_blocked',
      apiError(429, code: 'rate_limited', reason: 'card_attempts_blocked'),
      'card_attempts_blocked',
    ),
    (
      '429 card_setup_rate_limited',
      apiError(429, code: 'rate_limited', reason: 'card_setup_rate_limited'),
      'card_setup_rate_limited',
    ),
    (
      '429 without a reason',
      apiError(429, code: 'rate_limited'),
      'card_setup_rate_limited',
    ),
    ('card off (400)', apiError(400, code: 'invalid_request'), 'not_available'),
    ('no connection', apiError(null, code: 'NETWORK'), 'network'),
    ('a broken answer', const FormatException('x'), 'network'),
  ]) {
    test(
      'setup-intent refused ($name) → $reason, Stripe never called',
      () async {
        final f = AddFlow();
        f.setup.startError = error;
        final c = f.controller();
        await c.start();
        expect(c.stage, AddCardStage.failed);
        expect(c.reason, reason);
        c.cardChanged(complete: true);
        expect(c.canSubmit, isFalse);
        expect(await c.submit(), isNull);
        expect(f.confirm.calls, isEmpty);
      },
    );
  }

  for (final (name, error, reason) in [
    (
      '409 card_limit_reached',
      apiError(409, code: 'conflict', reason: 'card_limit_reached'),
      'card_limit_reached',
    ),
    (
      '400 card_not_found',
      apiError(400, code: 'invalid_request', reason: 'card_not_found'),
      'card_not_found',
    ),
    (
      '429 card_attempts_blocked',
      apiError(429, code: 'rate_limited', reason: 'card_attempts_blocked'),
      'card_attempts_blocked',
    ),
  ]) {
    test(
      'save refused ($name) → $reason, no Try again, no retry loop',
      () async {
        final f = AddFlow();
        final c = await ready(f);
        f.setup.saveErrors.add(error);
        expect(await c.submit(), isNull);
        expect(c.stage, AddCardStage.failed);
        expect(c.reason, reason);
        expect(c.canSubmit, isFalse);
        expect(f.setup.saved, [testPm]);
      },
    );
  }

  for (final (name, result, reason) in [
    (
      'declined',
      const CardSetupFailed(declineCode: 'do_not_honor'),
      'card_declined',
    ),
    ('cancelled bank check', const CardSetupCancelled(), null),
    ('could not start', const CardSetupCouldNotStart(), 'could_not_start'),
  ]) {
    test(
      'Stripe $name → back on the form (${reason ?? 'no text'}), nothing saved',
      () async {
        final f = AddFlow();
        final c = await ready(f);
        f.confirm.result = result;
        expect(await c.submit(), isNull);
        expect(c.stage, AddCardStage.ready);
        expect(c.reason, reason);
        expect(f.setup.saved, isEmpty);
        expect(c.canSubmit, isTrue, reason: 'another card can be typed');
      },
    );
  }

  group('Fable FIX 1: a decline drops the SetupIntent', () {
    test(
      'decline → Add card again → a NEW setup-intent, then the confirm (2 + 2)',
      () async {
        final f = AddFlow();
        final c = await ready(f);
        f.confirm.result = const CardSetupFailed(declineCode: 'do_not_honor');
        await c.submit();
        expect(c.reason, 'card_declined');
        f.confirm.result = const CardSetupAdded(testPm);
        expect(await c.submit(), newCard);
        expect(f.setup.starts, 2);
        expect(f.confirm.calls, hasLength(2));
      },
    );

    for (final (name, reason) in [
      ('429 card_attempts_blocked', 'card_attempts_blocked'),
      ('429 card_setup_rate_limited', 'card_setup_rate_limited'),
    ]) {
      test(
        'decline → the new setup-intent answers $name → its text, NO Stripe call',
        () async {
          final f = AddFlow();
          final c = await ready(f);
          f.confirm.result = const CardSetupFailed();
          await c.submit();
          f.setup.startError = apiError(
            429,
            code: 'rate_limited',
            reason: reason,
          );
          expect(await c.submit(), isNull);
          expect(f.setup.starts, 2);
          expect(
            f.confirm.calls,
            hasLength(1),
            reason: 'no Stripe call after the block',
          );
          expect(c.reason, reason);
          expect(c.stage, AddCardStage.failed);
          expect(c.canSubmit, isFalse);
        },
      );
    }

    test(
      'decline → the new setup-intent is lost → its text; the next tap asks again',
      () async {
        final f = AddFlow();
        final c = await ready(f);
        f.confirm.result = const CardSetupFailed();
        await c.submit();
        f.setup.startError = apiError(null, code: 'NETWORK');
        expect(await c.submit(), isNull);
        expect(c.reason, 'network');
        expect(f.confirm.calls, hasLength(1));
        f.setup.startError = null;
        f.confirm.result = const CardSetupAdded(testPm);
        expect(await c.submit(), newCard);
        expect(f.setup.starts, 3);
        expect(f.confirm.calls, hasLength(2));
      },
    );

    for (final (name, result) in [
      ('cancel', const CardSetupCancelled()),
      ('could not start', const CardSetupCouldNotStart()),
    ]) {
      test(
        '$name → Add card again → still ONE setup-intent (no bank refusal)',
        () async {
          final f = AddFlow();
          final c = await ready(f);
          f.confirm.result = result;
          await c.submit();
          f.confirm.result = const CardSetupAdded(testPm);
          expect(await c.submit(), newCard);
          expect(f.setup.starts, 1);
          expect(f.confirm.calls, hasLength(2));
        },
      );
    }
  });

  test(
    'the key is checked: not pk_test_ / pk_live_ → could not start (no Stripe call)',
    () async {
      expect(
        await stripeConfirmCardSetup(testSecret, 'sk_live_wrong'),
        isA<CardSetupCouldNotStart>(),
      );
    },
  );

  test('nothing secret in toString (logs, errors)', () {
    const setup = CardSetup(
      setupIntentId: 'seti_1Test',
      clientSecret: testSecret,
      publishableKey: testKey,
    );
    expect('$setup', isNot(contains('secret')));
    expect('$setup', isNot(contains(testKey)));
    expect('${const CardSetupAdded(testPm)}', isNot(contains(testPm)));
  });

  test(
    'logs: a whole flow with every failure prints no secret, key or pm_ id',
    () async {
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      try {
        final f = AddFlow();
        final c = await ready(f);
        f.setup.saveErrors.add(apiError(null, code: 'NETWORK'));
        await c.submit();
        await c.submit();
        final g = AddFlow()
          ..setup.startError = apiError(
            429,
            code: 'rate_limited',
            reason: 'card_attempts_blocked',
          );
        await g.controller().start();
      } finally {
        debugPrint = original;
      }
      expect(lines, isNotEmpty, reason: 'the failures are logged');
      for (final line in lines) {
        expect(line, isNot(contains(testSecret)));
        expect(line, isNot(contains('_secret_')));
        expect(line, isNot(contains(testKey)));
        expect(line, isNot(contains(testPm)));
      }
    },
  );
}
