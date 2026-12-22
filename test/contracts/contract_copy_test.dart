import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/config/app_payment_method_ids.dart';
import 'package:movera_rider/core/contracts/trip_transitions.dart';

import 'contract_fixtures.dart';

/// The repo ships a byte-for-byte copy of the shared contract (v0.9.0, from the movera-contracts repository).
/// CHECKSUMS is written by the sync script; a hand edit of any contract file
/// fails here.
void main() {
  test('every contract file matches contracts/CHECKSUMS', () {
    final lines = utf8
        .decode(File('contracts/CHECKSUMS').readAsBytesSync())
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();
    expect(lines, isNotEmpty);
    final listed = <String>{};
    for (final line in lines) {
      final match = RegExp(r'^([0-9a-f]{64})  (.+)$').firstMatch(line);
      expect(match, isNotNull, reason: line);
      final path = match!.group(2)!;
      listed.add(path);
      final digest = sha256.convert(File('contracts/$path').readAsBytesSync());
      expect(digest.toString(), match.group(1), reason: path);
    }
    final onDisk = Directory('contracts')
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.path.substring('contracts/'.length))
        .where((path) => path != 'CHECKSUMS' && !path.contains('__pycache__'))
        .toSet();
    expect(onDisk, listed, reason: 'files added or removed without a re-sync');
  });

  test('the copy is contract v0.18.245 and the app claims 0.18.245', () {
    expect(contract['contract'], 'movera');
    expect(contract['version'], '0.18.245');
    // Fable 1, 2026-12-22: the copy is 0.18.245; the app claims 0.18.245; app
    // methods are locked in the app until K5b (kAppMethodsOpen). This replaces
    // the ruling of 2026-12-17, kept here:
    // P2 K5a (Fable ruling 2026-12-17): the copy is ahead of the header on
    // purpose. The app claims 0.18.229 (and so is served Klarna, Revolut Pay
    // and Link) only in K5b, when it can list AND book them. Main's claim
    // moved to 0.18.228 (debtWallet) in #822.
    expect(TripStateMachine.contractVersion, '0.18.245');
    expect(kAppMethodsOpen, isFalse);
  });

  // v0.18.89 / v0.18.92 (BQ-M22): the cancel sheet reads the server's
  // TripProjection.cancelPreview; the copy carries the field and its rule.
  test('v0.18.92: priceDisplay.cancelPreview is in the copy', () {
    final price = contract['priceDisplay'] as Map<String, dynamic>;
    final preview = price['cancelPreview'] as Map<String, dynamic>;
    expect(preview['apps'], isA<String>());
  });
}
