import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

/// Plan job 19, N4: after Get help the full page opens, with its title and a
/// way back. Owner 2026-12-25: his conversation, at once after sending.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the conversation after Get help is a full page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SupportServer().install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RideHelpScreen(
                    ride: completedRides.first,
                    initialChoice: 'payment',
                  ),
                ),
              ),
              child: const Text('RIDES'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('RIDES'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ride-help-message')),
      'The price is wrong',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ride-help-send')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The ticket the server made of this message, and no other.
    final open = find.byType(SupportTicketThread);
    expect(open, findsOneWidget);
    expect(tester.widget<SupportTicketThread>(open).ticketId, 'tkt_1');
    // Owner 2026-12-25 (get-help-ride-3.mp4): the same page goes on.
    expect(find.byKey(const ValueKey('ride-help-ride')), findsOneWidget);
    expect(find.text('The price is wrong'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.text(L10n.current.getHelpWithRide), findsOneWidget);
    await tester.tap(find.byTooltip(L10n.current.back));
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsOneWidget);
  });
}
