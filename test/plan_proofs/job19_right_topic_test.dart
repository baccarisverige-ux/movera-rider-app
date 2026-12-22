import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_booking/data/driver_repository.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/data/ride_dispute_repository.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_support_server.dart';

/// Plan job 19, N9: each ride issue goes to its own topic. N10: a receipt
/// report without text sends words, never the code.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('N9: the topic of every issue the rider can pick', () async {
    final l = L10n.current;
    final expected = {
      l.issueChargedMore: 'payment',
      l.issueChargedTwice: 'payment',
      l.issueLostItem: 'lost_item',
      l.issueRideWithoutMe: 'ride_dispute',
      l.issueDriverExpectations: 'ride_dispute',
      l.issueWaitFee: 'payment',
      l.issueTips: 'payment',
    };
    expect(expected.keys, SelectIssue.issues, reason: 'every issue');
    final server = SupportServer();
    final disputes = RideDisputeRepository(api: server.api);
    for (final issue in SelectIssue.issues) {
      await disputes.submit(
        rideId: 'trp_1',
        reason: SelectIssue.codeFor(issue),
        detail: issue,
      );
    }
    await disputes.submit(
      rideId: 'trp_1',
      reason: SelectIssue.codeFor(null),
      detail: 'Something else happened',
    );
    expect(
      [for (final r in server.posts) server.bodyOf(r)['category']],
      [...expected.values, 'other'],
    );
  });

  testWidgets('N10: an empty receipt report sends words', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = SupportServer();
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: RideCompletedTripDetail(
              rideId: 'trp_1',
              receiptLoader: (_) async => null,
              receiptRetryDelays: const [],
              controller: RideCompleteController(
                disputes: RideDisputeRepository(api: server.api),
                trips: const TripReceiptRepository(
                  receipt: TripReceipt(
                    pickup: 'Odenplan',
                    destination: 'Slussen',
                    total: '122 kr',
                    method: 'Cash',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('receipt-report-issue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('receipt-dispute-submit')));
    await tester.pumpAndSettle();
    final body = server.bodyOf(server.posts.single);
    expect(body['text'], 'Report an issue with this receipt');
    expect(body['subject'], 'Report an issue with this receipt');
    expect(body['category'], 'payment');
  });
}
