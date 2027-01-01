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

  test('the copy is contract v0.18.356 and the app claims 0.18.258', () {
    expect(contract['contract'], 'movera');
    expect(contract['version'], '0.18.356');
    // 0.18.346 on 2026-12-30 (movera-contracts claude/sound-voice 60a61e7, working
    // number; driver sounds and offer sounds), the same copy in all five
    // repositories. The copy only; the rider app reads nothing new from it.
    // 0.18.345 on 2026-12-29 (movera-contracts 71936ad, working number on
    // claude/orbit-repair-2026-12-29: the Support page join 0.18.344 and the
    // AI support join, the AI named Orbit; the release session gives the
    // real number), copied by tool/sync_contract.sh. The copy only.
    // Train C join 2026-12-30: rider main (0.18.343, movera-contracts
    // 03cf8771) merged in; the copy is the C1 head 4b608833 (0.18.345, on top
    // of 0.18.343), copied by tool/sync_contract.sh.
    // 0.18.342 on 2026-12-29 (movera-contracts 20803774, job 13: the words
    // of a refund given back by hand; before it 0.18.341, 34584209, and
    // 0.18.339, 0d989e9c), copied by
    // tool/sync_contract.sh, the same copy in all five repositories. The copy
    // only; the app reads nothing new from it, so the claim stays 0.18.258.
    // 0.18.258 on 2026-12-23 (tag v0.18.258), copied by tool/sync_contract.sh
    // (L-REFUND-SAME-METHOD H4: RiderRefund.paymentMethod, the method named
    // on the Wallet refund row). Session D searched the whole contract: the
    // highest claim gate is 0.18.247, nothing is gated on 0.18.254 to
    // 0.18.258, so the claim changes nothing the server does. Rider items of
    // 0.18.254 to 0.18.257 (walkToPickup, topRatedRow, pickup-walk) are
    // optional and wait for their own jobs.
    // 0.18.253 on 2026-12-23 (contracts #275, tag v0.18.253), copied by
    // tool/sync_contract.sh. No server answer depends on a claim of 0.18.252
    // or later, so the claim changes nothing the server does. 0.18.252 the
    // same day (cardPayments.renewalRefused, shown on the booked ride,
    // session E). Rider items of 0.18.252/0.18.253 built in Q48: callsOn,
    // reschedule 402, switchDeclined, call_not_live, payment_method_locked
    // words; voucher_tries_limit leaves with the voucher server (session F).
    // 0.18.252 (1c) cardHold is read as sent, never added up.
    // Row L-RIDER-CLAIM-250 (session D, 2026-12-22): copy and claim 0.18.250;
    // 0.18.251 on 2026-12-23, when it was on contracts main.
    // From 0.18.247 a claim of 0.18.247 or later lets the server give the
    // promotion discount on a card price (promotions.everyMethod R14): the
    // app shows the quote's appliedDiscount for every method and holds the
    // server's Quote.cardHold, so it never books at a price it did not show.
    // 0.18.248 to 0.18.251 ask nothing new of the rider app (0.18.251: admin
    // only). Kept:
    // Fable 1, 2026-12-22: the copy is 0.18.245; the app claims 0.18.245; app
    // methods are locked in the app until K5b (kAppMethodsOpen). This replaces
    // the ruling of 2026-12-17, kept here:
    // P2 K5a (Fable ruling 2026-12-17): the copy is ahead of the header on
    // purpose. The app claims 0.18.229 (and so is served Klarna, Revolut Pay
    // and Link) only in K5b, when it can list AND book them. Main's claim
    // moved to 0.18.228 (debtWallet) in #822.
    expect(TripStateMachine.contractVersion, '0.18.258');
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
