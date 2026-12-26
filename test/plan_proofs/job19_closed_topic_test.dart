import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_booking/data/driver_repository.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/data/ride_dispute_repository.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_marks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

const _closed =
    'This topic is closed. Please choose another one. '
    'Your message is still here.';

const _closedNoChooser =
    'This topic is closed. Your message is kept. '
    'Open Support and choose another topic.';

/// Plan job 19: a topic that is closed (400 topic_off) says so in the text
/// the owner approved, and the words stay, also on the next topic.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;
  final field = find.byKey(const ValueKey('support-message-field'));
  final sendButton = find.byKey(const ValueKey('support-message-send'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = SupportServer()..install();
    server.onPost = (request) async =>
        server.bodyOf(request)['category'] == 'account'
        ? null
        : SupportServer.refuse(400, 'invalid_request', 'topic_off');
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a topic from Help: the text, and the words on the next topic', (
    tester,
  ) async {
    // Owner 2026-12-25: Payment asks for the ride first.
    final noRide = find.byKey(const ValueKey('support-without-ride'));
    await pump(tester, const HowCanWeHelp());
    await tester.tap(find.byKey(const ValueKey('support-topic-payment')));
    await tester.pumpAndSettle();
    await tester.tap(noRide);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Charged twice');
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(find.text(_closed), findsOneWidget);
    expect(find.text('Charged twice'), findsOneWidget);

    await tester.enterText(field, 'Charged twice today');
    await tester.pump();
    await tester.tap(find.byType(RiderBackMark));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-topic-account')));
    await tester.pumpAndSettle();
    expect(find.text('Charged twice today'), findsOneWidget);
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(find.byType(SupportTicketThread), findsOneWidget);
    expect(server.bodyOf(server.posts.last)['text'], 'Charged twice today');

    // Sent: the next message starts empty.
    await tester.tap(find.byType(RiderBackMark));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-topic-payment')));
    await tester.pumpAndSettle();
    await tester.tap(noRide);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets('help without a ride', (tester) async {
    await pump(tester, const SupportChat());
    await tester.enterText(field, 'I need help');
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(find.text(_closed), findsOneWidget);
    expect(find.text('I need help'), findsOneWidget);
  });

  testWidgets('Get help on a ride: the text, and the words stay', (
    tester,
  ) async {
    await pump(
      tester,
      RideHelpScreen(ride: completedRides.first, initialChoice: 'payment'),
    );
    final box = find.byKey(const ValueKey('ride-help-message'));
    await tester.enterText(box, 'The price is wrong');
    await tester.pump();
    final before = tester.widget<TextField>(box).controller!.text;
    await tester.tap(find.byKey(const ValueKey('ride-help-send')));
    await tester.pumpAndSettle();
    expect(find.text(_closed), findsOneWidget);
    expect(tester.widget<TextField>(box).controller!.text, before);
  });

  testWidgets('the receipt report', (tester) async {
    await pump(
      tester,
      Scaffold(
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
    );
    await tester.tap(find.byKey(const ValueKey('receipt-report-issue')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('receipt-dispute-detail')),
      'The total is wrong',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('receipt-dispute-submit')));
    await tester.pumpAndSettle();
    expect(find.text(_closedNoChooser), findsOneWidget);
    expect(find.text('The total is wrong'), findsOneWidget);

    // Kept: Support opens the next topic with these words.
    await tester.tap(find.byType(RiderBackMark));
    await tester.pumpAndSettle();
    expect(find.byType(SupportChat), findsNothing);
    await pump(tester, const SupportChat(topic: 'account'));
    expect(find.text('The total is wrong'), findsOneWidget);
  });

  testWidgets('a ride issue has no topics on its page', (tester) async {
    final ride = SupportRide(
      title: 'Slussen',
      when: DateTime(2026, 12, 22),
      price: 122,
      image: 'assets/images/rides_upcoming_empty.webp',
      id: 'trp_1',
    );
    final disputes = RideDisputeRepository(api: server.api);
    await pump(
      tester,
      SupportChat(
        ride: ride,
        issue: 'Price',
        send: ({required rideId, required reason, detail}) =>
            disputes.submit(rideId: rideId, reason: reason, detail: detail),
      ),
    );
    await tester.enterText(field, 'Too much');
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(find.text(_closedNoChooser), findsOneWidget);
    expect(find.text('Too much'), findsOneWidget);
  });

  for (final (code, text) in [
    (
      'sv',
      'Det här ämnet är stängt. Välj ett annat. '
          'Ditt meddelande finns kvar här.',
    ),
    (
      'fr',
      'Ce sujet est fermé. Veuillez en choisir un autre. '
          'Votre message est toujours là.',
    ),
  ]) {
    testWidgets('the text in $code', (tester) async {
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      await tester.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            locale: Locale(code),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SupportChat(topic: 'payment'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(field, 'x');
      await tester.pump();
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    });
  }
}
