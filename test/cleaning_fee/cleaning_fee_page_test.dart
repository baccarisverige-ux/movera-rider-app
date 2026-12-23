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
  CleaningFeeClaim claim({int amountMinor = 60000, String currency = 'SEK'}) =>
      CleaningFeeClaim(
        id: 'c1',
        tripId: 't1',
        amount: Money(amountMinor, currency),
        rideEndedAt: DateTime(2026, 12, 23, 13, 52),
        driverFirstName: 'Ahmed',
        photoUrls: const ['p1', 'p2'],
        supportChecked: true,
        answerBy: DateTime(2026, 12, 30, 14, 20),
        state: CleaningFeeState.open,
      );

  Future<FakeCleaningFeeRepository> open(
    WidgetTester t, {
    Locale locale = const Locale('en'),
    CleaningFeeClaim? c,
    List<Object?>? popped,
  }) async {
    final repo = FakeCleaningFeeRepository(c ?? claim());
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
                      now: () => now,
                      photo: (_) => const _Blank(),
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
    repo.nextPay = CleaningFeePayResult.failed;
    await t.tap(find.text('Pay 600 kr'));
    await t.pumpAndSettle();
    expect(find.text("Couldn't send. Try again."), findsOneWidget);
    expect(find.text('Pay 600 kr'), findsOneWidget);
    expect(popped, isEmpty);
  });

  testWidgets('a ride on another day names the day', (t) async {
    await open(
      t,
      c: CleaningFeeClaim(
        id: 'c1',
        tripId: 't1',
        amount: const Money(60000),
        rideEndedAt: DateTime(2026, 12, 21, 9, 5),
        driverFirstName: 'Ahmed',
        photoUrls: const ['p1'],
        supportChecked: true,
        answerBy: DateTime(2026, 12, 28, 9, 5),
        state: CleaningFeeState.open,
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
    await open(t, c: claim(amountMinor: 4550, currency: 'EUR'));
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
}

class _Blank extends ImageProvider<_Blank> {
  const _Blank();
  @override
  Future<_Blank> obtainKey(ImageConfiguration configuration) async => this;
  @override
  ImageStreamCompleter loadImage(_Blank key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(Future.error('no image in tests'));
}
