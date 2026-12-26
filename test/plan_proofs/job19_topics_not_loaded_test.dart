import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

/// Plan job 19: when the topics cannot be read, a topic the admin closed is
/// never offered: only "Something else" and Try again. A server without the
/// topics (404) still offers all.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;
  int? topicsStatus;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    topicsStatus = 503;
    server = SupportServer()..install();
    server.guard = (request) =>
        topicsStatus != null && request.url.path.endsWith('/support/topics')
        ? http.Response('{}', topicsStatus!)
        : null;
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle(const Duration(seconds: 5));
  }

  final again = find.text(L10n.current.tryAgain);

  final pages = <String, (Widget, String)>{
    'Help': (SupportHome(loadRides: () async => const []), 'support-topic-'),
    'How can we help': (const HowCanWeHelp(), 'support-topic-'),
    'Get help on a ride': (
      RideHelpScreen(ride: completedRides.first),
      'ride-help-choice-',
    ),
  };
  for (final MapEntry(key: name, value: (page, prefix)) in pages.entries) {
    testWidgets('$name: only "Something else", then Try again', (tester) async {
      Finder topic(String code) => find.byKey(ValueKey('$prefix$code'));
      await pump(tester, page);
      for (final code in ['payment', 'ride_dispute', 'lost_item']) {
        expect(topic(code), findsNothing, reason: code);
      }
      // "Help" also has a heading with these words.
      if (name != 'Help') {
        expect(find.text(L10n.current.supportTopicOther), findsOneWidget);
      } else {
        expect(topic('other'), findsOneWidget);
      }
      topicsStatus = null;
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(topic('payment'), findsOneWidget);
      expect(again, findsNothing);
    });
  }

  testWidgets('a ride problem already picked is not kept unseen', (
    tester,
  ) async {
    await pump(
      tester,
      RideHelpScreen(ride: completedRides.first, initialChoice: 'payment'),
    );
    // Owner 2026-12-25 (get-help-ride-3.mp4): without a topic no field.
    expect(find.byKey(const ValueKey('ride-help-chosen')), findsNothing);
    expect(find.byKey(const ValueKey('ride-help-send')), findsNothing);
    expect(server.posts, isEmpty);
    await tester.tap(find.byKey(const ValueKey('ride-help-choice-other')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ride-help-message')),
      'The price is wrong',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ride-help-send')));
    await tester.pumpAndSettle();
    expect(server.bodyOf(server.posts.single)['category'], 'other');
  });

  testWidgets('a server without topics (404): all, no Try again', (
    tester,
  ) async {
    topicsStatus = 404;
    await pump(tester, const HowCanWeHelp());
    expect(find.byKey(const ValueKey('support-topic-payment')), findsOneWidget);
    expect(again, findsNothing);
  });
}
