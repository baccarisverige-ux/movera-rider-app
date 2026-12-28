import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

/// Row L-SUPPORT-RIDER-SMALL, part 3 (session G, G4): Get help on a ride.
/// Once the server says a topic is closed (400 topic_off), the screen no
/// longer offers it; the approved text "Please choose another one" is then
/// true without opening the page again. The words of the message stay.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = SupportServer()..install();
    server.onPost = (request) async =>
        server.bodyOf(request)['category'] == 'payment'
        ? SupportServer.refuse(400, 'invalid_request', 'topic_off')
        : null;
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
  });

  testWidgets('a closed topic is no longer offered; another one sends', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: RideHelpScreen(
            ride: completedRides.first,
            initialChoice: 'payment',
            topics: () async => ['payment', 'ride_dispute', 'lost_item'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final payment = find.byKey(const ValueKey('ride-help-choice-payment'));
    final lost = find.byKey(const ValueKey('ride-help-choice-lost_item'));
    final box = find.byKey(const ValueKey('ride-help-message'));
    final send = find.byKey(const ValueKey('ride-help-send'));
    // Owner 2026-12-25 (get-help-ride-3.mp4): his choice is a bubble.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ride-help-chosen')),
        matching: find.text('Price or payment'),
      ),
      findsOneWidget,
    );
    await tester.enterText(box, 'My words');
    await tester.pump();
    final words = tester.widget<TextField>(box).controller!.text;

    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.textContaining('This topic is closed'), findsOneWidget);
    expect(payment, findsNothing, reason: 'the closed topic is gone');
    expect(find.text('Price or payment'), findsNothing);
    expect(lost, findsOneWidget);
    expect(tester.widget<TextField>(box).controller!.text, words);

    // Nothing is chosen any more: Send does not send the closed topic again.
    final before = server.posts.length;
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(server.posts.length, before);

    await tester.tap(lost);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(server.bodyOf(server.posts.last)['category'], 'lost_item');
  });
}
