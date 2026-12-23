import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/cleaning_fee/data/fake_cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/presentation/cleaning_fee_entry.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The way in to the cleaning fee page (leading 18:28: "the page opens only
/// from a claim the server really sends"): rows only for claims the server
/// listed that the rider can still act on; nothing when the list is empty,
/// fails; a tap opens the page of that claim.
Map<String, Object?> _claim(
  String id,
  String state, {
  int minor = 60000,
  String decidedAt = '2026-12-23T11:00:00Z',
  String? paidAt,
}) => {
  'claimId': id,
  'tripId': 't_$id',
  'state': state,
  'amountAsked': {'amountMinor': minor, 'currency': 'SEK'},
  'amountApproved': {'amountMinor': minor, 'currency': 'SEK'},
  'words': '',
  'photos': <Object>[],
  'askedAt': '2026-12-23T10:00:00Z',
  'decidedAt': decidedAt,
  'answerBy': '2026-12-30T11:00:00Z',
  'paidAt': ?paidAt,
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
    FakeCleaningFeeRepository repo, {
    DateTime? now,
  }) async {
    final opened = <String>[];
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CleaningFeeEntry(
            repository: repo,
            now: () => now ?? DateTime.utc(2026, 12, 24, 9),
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

  // Leading 18:34 (Q87 3): an ended claim stays visible 30 days with its
  // state, and cannot be tapped where nothing can be done.
  testWidgets('approved and upheld can be tapped; paid, refused, disagreed '
      'and no answer show their state and cannot be tapped', (t) async {
    final repo = FakeCleaningFeeRepository([
      _claim('a', 'approved'),
      _claim('u', 'upheld'),
      _claim('p', 'paid', paidAt: '2026-12-23T12:00:00Z'),
      _claim('r', 'refused'),
      _claim('d', 'disagreed'),
      _claim('n', 'no_answer'),
    ]);
    final opened = await pump(t, repo);
    expect(rows(), findsNWidgets(6));
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('No fee'), findsOneWidget);
    expect(find.text('Support is checking'), findsNWidgets(2));
    for (final id in ['p', 'r', 'd', 'n']) {
      await t.tap(find.byKey(ValueKey('cleaning-fee-entry-$id')));
      await t.pumpAndSettle();
    }
    expect(opened, isEmpty);
    await t.tap(find.byKey(const ValueKey('cleaning-fee-entry-u')));
    await t.pumpAndSettle();
    expect(opened, ['u']);
  });

  testWidgets('an ended claim older than 30 days is gone; an open one stays', (
    t,
  ) async {
    final repo = FakeCleaningFeeRepository([
      _claim('old', 'paid', paidAt: '2026-11-20T12:00:00Z'),
      _claim('new', 'refused', decidedAt: '2026-12-01T12:00:00Z'),
      _claim('open', 'upheld', decidedAt: '2026-10-01T12:00:00Z'),
    ]);
    await pump(t, repo);
    expect(rows(), findsNWidgets(2));
    expect(find.byKey(const ValueKey('cleaning-fee-entry-old')), findsNothing);
  });
}
