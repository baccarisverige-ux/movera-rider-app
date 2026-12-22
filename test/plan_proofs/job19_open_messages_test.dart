import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

/// Plan job 19, N4: "Open support messages" after Get help opens the full
/// page, with its title and a way back.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Open support messages is a full page', (tester) async {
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
    await tester.tap(find.byKey(const ValueKey('ride-help-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ride-help-send')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Subject tkt_1'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.text(L10n.current.supportMessagesTitle), findsOneWidget);
    await tester.tap(find.byTooltip(L10n.current.back));
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsOneWidget);
  });
}
