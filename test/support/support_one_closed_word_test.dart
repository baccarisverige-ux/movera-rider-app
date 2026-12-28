import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';

/// Owner 2026-12-25 "keep only Fermé": an ended conversation reads
/// "Closed", whether support solved it or closed it.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (code, closed, solved, foot) in [
    (
      'en',
      'Closed',
      'Solved',
      'This conversation is closed. To write again, go to Support.',
    ),
    (
      'sv',
      'Stängt',
      'Löst',
      'Den här konversationen är stängd. Gå till Support om du vill skriva igen.',
    ),
    (
      'fr',
      'Fermé',
      'Résolu',
      'Cette conversation est fermée. Pour écrire à nouveau, allez dans Support.',
    ),
  ]) {
    for (final status in ['resolved', 'closed']) {
      testWidgets('$code, $status: in the list and in the conversation', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        L10n.use(code);
        addTearDown(() => L10n.use('en'));
        SupportServer()
          ..status = status
          ..say('tkt_1', 'We found it.')
          ..install();
        addTearDown(() => SupportTicketRepository.debugApi = null);
        await tester.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, _) => const MaterialApp(home: SupportMessages()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(closed), findsOneWidget);
        expect(find.text(solved), findsNothing);

        await tester.tap(find.byKey(const ValueKey('support-ticket-tkt_1')));
        await tester.pumpAndSettle();
        expect(find.text(closed), findsOneWidget);
        expect(find.text(solved), findsNothing);
        // The same foot and the stars for both.
        expect(find.text(foot.replaceFirst('. ', '.\n')), findsOneWidget);
        expect(find.byType(SupportRating), findsOneWidget);
      });
    }
  }
}
