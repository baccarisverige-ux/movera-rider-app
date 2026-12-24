import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/cleaning_fee/data/api_cleaning_fee_repository.dart';

/// The wire names the cleaning fee page reads are the ones of the copied,
/// frozen contract 0.18.259 (contracts/openapi.yaml), not a summary.
void main() {
  final openapi = File('contracts/openapi.yaml').readAsStringSync();

  /// The text of one schema under components/schemas.
  String schema(String name) {
    final start = openapi.indexOf('\n    $name:\n');
    expect(start, greaterThan(0), reason: '$name is in the contract');
    final rest = openapi.substring(start + 1);
    final end = RegExp(r'\n    [A-Za-z0-9_]+:\n').firstMatch(rest.substring(1));
    return end == null ? rest : rest.substring(0, end.start + 1);
  }

  test('the routes the app calls', () {
    const base = ApiCleaningFeeRepository.path;
    expect(base, '/api/v1/rider/cleaning-claims');
    for (final route in [
      '/rider/cleaning-claims:',
      '/rider/cleaning-claims/{claimId}/pay:',
      '/rider/cleaning-claims/{claimId}/disagree:',
      '/rider/cleaning-claims/{claimId}/photos/{photoId}:',
    ]) {
      expect(openapi, contains('\n  $route\n'), reason: route);
    }
  });

  test('CleaningClaim has every name the app reads', () {
    final s = schema('CleaningClaim');
    for (final name in [
      'claimId',
      'tripId',
      'state',
      'amountAsked',
      'amountApproved',
      'words',
      'photos',
      'askedAt',
      'decidedAt',
      'answerBy',
      'paidAt',
      'canPay',
      'canDisagree',
      'rideEndedAt',
      'driverFirstName',
    ]) {
      expect(s, contains('\n        $name:'), reason: name);
    }
  });

  test('photos, list, disagree and the states', () {
    final photo = schema('CleaningClaimPhoto');
    expect(photo, contains('\n        photoId:'));
    expect(photo, contains('\n        url:'));
    expect(photo, isNot(contains('expiresAt')));
    final list = schema('CleaningClaimList');
    expect(list, contains('\n        items:'));
    expect(list, contains('\n        nextCursor:'));
    expect(schema('CleaningClaimDisagree'), contains('\n        words:'));
    final states = schema('CleaningClaimState');
    for (final s in [
      'asked',
      'refused',
      'approved',
      'paid',
      'disagreed',
      'no_answer',
      'upheld',
    ]) {
      expect(states, contains('- $s\n'), reason: s);
    }
  });

  test('the refusal reasons of Pay', () {
    for (final r in [
      'cleaning_charging_off',
      'cleaning_no_card',
      'cleaning_claim_settled',
    ]) {
      expect(openapi, contains(r), reason: r);
    }
  });
}
