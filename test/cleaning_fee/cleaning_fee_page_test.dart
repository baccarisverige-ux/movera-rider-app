import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/cleaning_fee/data/fake_cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/presentation/cleaning_fee_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// J23b, the customer's cleaning fee page (owner decisions 185-188, picture
/// plan/pictures/cleaning-fee-2-2026-12-23.png): the driver's photos, the
/// fee, support's check, the day to answer by; Pay now or I don't agree.
/// Never charged by itself: only the rider's own tap pays.
void main() {
  final now = DateTime(2026, 12, 23, 14, 20);
  // Contract 0.18.259 CleaningClaim (frozen 5e7fd96a).
  Map<String, Object?> wire({
    int amountMinor = 60000,
    String currency = 'SEK',
    String state = 'approved',
    String answerBy = '2026-12-30T14:20:00',
    Object? canPay,
  }) => {
    'claimId': 'c1',
    'tripId': 't1',
    'state': state,
    'amountAsked': {'amountMinor': 80000, 'currency': currency},
    'amountApproved': {'amountMinor': amountMinor, 'currency': currency},
    'words': 'Coffee on the back seat',
    'photos': [
      {'photoId': 'p1', 'url': 'u1'},
      {'photoId': 'p2', 'url': 'u2'},
    ],
    'askedAt': '2026-12-23T14:00:00',
    'decidedAt': '2026-12-23T14:10:00',
    'answerBy': answerBy,
    'canPay': ?canPay,
  };
  final today = CleaningFeeRide(
    endedAt: DateTime(2026, 12, 23, 13, 52),
    driverFirstName: 'Ahmed',
  );

  Future<FakeCleaningFeeRepository> open(
    WidgetTester t, {
    Locale locale = const Locale('en'),
    Map<String, Object?>? c,
    CleaningFeeRide? ride,
    List<Object?>? popped,
  }) async {
    final repo = FakeCleaningFeeRepository([c ?? wire()]);
    // The app's language, as the language picker sets it.
    L10n.use(locale.languageCode);
    addTearDown(() => L10n.use('en'));
    await t.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final r = await Navigator.of(context).push(
                  MaterialPageRoute<CleaningFeeOutcome>(
                    builder: (_) => CleaningFeePage(
                      claimId: 'c1',
                      repository: repo,
                      ride: ride ?? today,
                      now: () => now,
                    ),
                  ),
                );
                popped?.add(r);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return repo;
  }

  testWidgets('the approved page: fee, ride, checks, answer day, buttons', (
    t,
  ) async {
    await open(t);
    expect(find.text('Cleaning fee'), findsOneWidget);
    expect(find.text('7 days left'), findsOneWidget);
    expect(find.text('600'), findsOneWidget);
    expect(find.text('kr'), findsOneWidget);
    expect(
      find.text(
        'The car had to be cleaned after your ride today at 13:52 with Ahmed.',
      ),
      findsOneWidget,
    );
    expect(find.text('Photos from the driver'), findsOneWidget);
    expect(find.text('Checked by our support'), findsOneWidget);
    expect(find.text('Your answer'), findsOneWidget);
    expect(find.text('Until 30 December'), findsOneWidget);
    expect(find.text('Pay 600 kr'), findsOneWidget);
    expect(find.text("I don't agree"), findsOneWidget);
  });

  testWidgets('opening the page charges nothing (never by itself)', (t) async {
    final repo = await open(t);
    await t.pump(const Duration(seconds: 30));
    expect(repo.payCalls, 0);
    expect(repo.disagreeCalls, 0);
  });

  testWidgets('Pay: one charge, the page closes as paid', (t) async {
    final popped = <Object?>[];
    final repo = await open(t, popped: popped);
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(repo.payCalls, 1);
    expect(popped, [CleaningFeeOutcome.paid]);
  });

  testWidgets('a double tap on Pay charges once', (t) async {
    final repo = await open(t);
    repo.hold = true;
    await t.tap(find.text('Pay 600 kr'));
    await t.pump();
    await t.tap(find.text('Pay 600 kr'), warnIfMissed: false);
    await t.pump();
    repo.release();
    await t.pumpAndSettle();
    expect(repo.payCalls, 1);
  });

  testWidgets("I don't agree: sent, nothing charged, the page closes", (
    t,
  ) async {
    final popped = <Object?>[];
    final repo = await open(t, popped: popped);
    await t.tap(find.text("I don't agree"));
    await t.pumpAndSettle();
    expect(repo.disagreeCalls, 1);
    expect(repo.payCalls, 0);
    expect(popped, [CleaningFeeOutcome.disagreed]);
  });

  testWidgets('Pay refused: the page stays, says so, nothing else sent', (
    t,
  ) async {
    final popped = <Object?>[];
    final repo = await open(t, popped: popped);
    repo.nextPayRefusal = (500, 'internal');
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(find.text("Couldn't send. Try again."), findsOneWidget);
    expect(find.text('Pay 600 kr'), findsOneWidget);
    expect(popped, isEmpty);
  });

  testWidgets('a ride on another day names the day', (t) async {
    await open(
      t,
      c: wire(answerBy: '2026-12-28T09:05:00'),
      ride: CleaningFeeRide(
        endedAt: DateTime(2026, 12, 21, 9, 5),
        driverFirstName: 'Ahmed',
      ),
    );
    expect(
      find.text(
        'The car had to be cleaned after your ride on 21 December at 09:05 '
        'with Ahmed.',
      ),
      findsOneWidget,
    );
    expect(find.text('5 days left'), findsOneWidget);
  });

  testWidgets('euros and part amounts keep their decimals', (t) async {
    await open(t, c: wire(amountMinor: 4550, currency: 'EUR'));
    expect(find.text('45,50'), findsOneWidget);
    expect(find.text('€'), findsOneWidget);
    expect(find.text('Pay 45,50 €'), findsOneWidget);
  });

  for (final (lang, title, pay, no) in [
    ('sv', 'Städavgift', 'Betala 600 kr', 'Jag håller inte med'),
    ('fr', 'Frais de nettoyage', 'Payer 600 kr', 'Je ne suis pas d’accord'),
  ]) {
    testWidgets('$lang words', (t) async {
      await open(t, locale: Locale(lang));
      expect(find.text(title), findsOneWidget);
      expect(find.text(pay), findsOneWidget);
      expect(find.text(no), findsOneWidget);
    });
  }
  for (final (status, reason, words) in [
    (409, 'cleaning_charging_off', "Paying in the app isn't open yet."),
    (409, 'cleaning_no_card', 'Add a card to pay.'),
    (409, 'cleaning_claim_settled', 'This fee is already settled.'),
    (402, 'payment_declined', 'Your card was declined.'),
    (
      402,
      'payment_action_required',
      'Your bank needs to confirm this payment. Try again.',
    ),
  ]) {
    testWidgets('Pay refused $status $reason: its own words, the page stays', (
      t,
    ) async {
      final popped = <Object?>[];
      final repo = await open(t, popped: popped);
      repo.nextPayRefusal = (status, reason);
      await t.tap(find.text('Pay 600 kr'));
      await t.pumpAndSettle();
      expect(find.text(words), findsOneWidget);
      expect(repo.payCalls, 1);
      expect(popped, isEmpty);
    });
  }

  testWidgets('the support amount is asked, not the driver\'s', (t) async {
    await open(t);
    expect(find.text('Pay 600 kr'), findsOneWidget);
    expect(find.text('Pay 800 kr'), findsNothing);
  });

  testWidgets('canPay false: Pay cannot be tapped', (t) async {
    final repo = await open(t, c: wire(canPay: false));
    await t.tap(find.text('Pay 600 kr'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(repo.payCalls, 0);
  });

  testWidgets('already paid (state paid): Pay cannot be tapped', (t) async {
    final repo = await open(t, c: wire(state: 'paid'));
    await t.tap(find.text('Pay 600 kr'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(repo.payCalls, 0);
  });

  testWidgets('0.18.259: the sentence from the claim itself', (t) async {
    await t.pumpWidget(const SizedBox());
    final repo = FakeCleaningFeeRepository([
      {
        ...wire(),
        'rideEndedAt': '2026-12-23T13:52:00',
        'driverFirstName': 'Sara',
      },
    ]);
    L10n.use('en');
    await t.pumpWidget(
      MaterialApp(
        home: CleaningFeePage(claimId: 'c1', repository: repo, now: () => now),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.text(
        'The car had to be cleaned after your ride today at 13:52 with Sara.',
      ),
      findsOneWidget,
    );
  });

  // Contract 0.18.259 (frozen 5e7fd96a).
  testWidgets('0.18.259: upheld (support kept it after a no) is still '
      'payable', (t) async {
    final repo = await open(t, c: wire(state: 'upheld'));
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(repo.payCalls, 1);
  });

  testWidgets("0.18.259: I don't agree only before answerBy", (t) async {
    final repo = await open(t, c: wire(answerBy: '2026-12-23T14:00:00'));
    await t.tap(find.text("I don't agree"), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(repo.disagreeCalls, 0);
  });

  testWidgets("0.18.259: I don't agree not after a no (upheld)", (t) async {
    final repo = await open(t, c: wire(state: 'upheld'));
    await t.tap(find.text("I don't agree"), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(repo.disagreeCalls, 0);
  });

  testWidgets('0.18.259: the photos are read with the rider\'s sign-in', (
    t,
  ) async {
    final repo = await open(t);
    expect(repo.photosRead, contains('u1'));
  });

  // L (2026-12-23): a Pay whose answer is lost may still have charged the
  // card: the page reads the claim again and shows its real state, never
  // "Couldn't send. Try again." over money that went.
  testWidgets('a lost answer after the charge: the claim is read again, '
      'paid, no "Couldn\'t send"', (t) async {
    final popped = <Object?>[];
    final repo = await open(t, popped: popped);
    repo.nextPayLost = true;
    repo.lostPayCharges = true;
    final readsBefore = repo.claimsCalls;
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(repo.claimsCalls, readsBefore + 1);
    expect(find.text("Couldn't send. Try again."), findsNothing);
    expect(popped, [CleaningFeeOutcome.paid]);
  });

  testWidgets('a lost answer, nothing charged: still to pay, no "Couldn\'t '
      'send", Pay again', (t) async {
    final repo = await open(t);
    repo.nextPayLost = true;
    final readsBefore = repo.claimsCalls;
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(repo.claimsCalls, readsBefore + 1);
    expect(find.text("Couldn't send. Try again."), findsNothing);
    expect(find.byKey(const ValueKey('cleaning-fee-failed')), findsNothing);
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(repo.payCalls, 2);
  });

  test('CleaningClaim read from the wire (0.18.259 names)', () {
    final c = CleaningFeeClaim.fromWire(wire())!;
    expect(c.claimId, 'c1');
    expect(c.tripId, 't1');
    expect(c.state, CleaningFeeState.approved);
    expect(c.amountAsked, const Money(80000));
    expect(c.amountApproved, const Money(60000));
    expect(c.photos.map((p) => p.photoId), ['p1', 'p2']);
    expect(c.supportChecked, isTrue);
    expect(c.answerBy, DateTime(2026, 12, 30, 14, 20));
    for (final (w, s) in [
      ('asked', CleaningFeeState.asked),
      ('refused', CleaningFeeState.refused),
      ('paid', CleaningFeeState.paid),
      ('disagreed', CleaningFeeState.disagreed),
      ('no_answer', CleaningFeeState.noAnswer),
      ('upheld', CleaningFeeState.upheld),
    ]) {
      expect(CleaningFeeState.fromWire(w), s);
    }
    expect(CleaningFeeClaim.fromWire({'claimId': 'x'}), isNull);
  });
}
