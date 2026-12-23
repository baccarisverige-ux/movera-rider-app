import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/cleaning_fee/data/fake_cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/presentation/cleaning_fee_entry.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The way in to the cleaning fee page (leading 18:28: "the page opens only
/// from a claim the server really sends"): rows only for claims the server
/// listed that the rider can still act on; nothing when the list is empty,
/// fails or the switch is off; a tap opens the page of that claim.
Map<String, Object?> _claim(String id, String state, {int minor = 60000}) => {
  'claimId': id,
  'tripId': 't_$id',
  'state': state,
  'amountAsked': {'amountMinor': minor, 'currency': 'SEK'},
  'amountApproved': {'amountMinor': minor, 'currency': 'SEK'},
  'words': '',
  'photos': <Object>[],
  'askedAt': '2026-12-23T10:00:00Z',
  'decidedAt': '2026-12-23T11:00:00Z',
  'answerBy': '2026-12-30T11:00:00Z',
};

class _Failing extends FakeCleaningFeeRepository {
  _Failing() : super(const []);
  @override
  Future<List<CleaningFeeClaim>> claims() async => throw StateError('down');
}

void main() {
  setUp(() => L10n.use('en'));

  Future<List<String>> pump(
    WidgetTester t,
    CleaningFeeRepository repo, {
    bool on = true,
  }) async {
    final opened = <String>[];
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CleaningFeeEntry(
            repository: repo,
            on: on,
            onOpen: (claim) => opened.add(claim.claimId),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return opened;
  }

  Finder rows() => find.byKey(const ValueKey('cleaning-fee-entry-row'));

  testWidgets('no claim from the server: nothing', (t) async {
    await pump(t, FakeCleaningFeeRepository(const []));
    expect(rows(), findsNothing);
    expect(find.text('Cleaning fee'), findsNothing);
  });

  testWidgets('the list fails: nothing', (t) async {
    await pump(t, _Failing());
    expect(rows(), findsNothing);
  });

  testWidgets('the switch is off: nothing, the server is not even asked', (
    t,
  ) async {
    final repo = FakeCleaningFeeRepository([_claim('c1', 'approved')]);
    await pump(t, repo, on: false);
    expect(rows(), findsNothing);
    expect(repo.claimsCalls, 0);
  });

  testWidgets('an approved claim: one row with its amount; a tap opens that '
      'claim', (t) async {
    final repo = FakeCleaningFeeRepository([_claim('c1', 'approved')]);
    final opened = await pump(t, repo);
    expect(rows(), findsOneWidget);
    expect(find.textContaining('Cleaning fee'), findsOneWidget);
    expect(find.textContaining('600'), findsOneWidget);
    await t.tap(rows());
    await t.pumpAndSettle();
    expect(opened, ['c1']);
  });

  testWidgets('only claims she can still act on (approved, upheld) get a '
      'row; paid, refused, disagreed, no answer do not', (t) async {
    final repo = FakeCleaningFeeRepository([
      _claim('a', 'approved'),
      _claim('u', 'upheld'),
      _claim('p', 'paid'),
      _claim('r', 'refused'),
      _claim('d', 'disagreed'),
      _claim('n', 'no_answer'),
    ]);
    await pump(t, repo);
    expect(rows(), findsNWidgets(2));
  });
}
