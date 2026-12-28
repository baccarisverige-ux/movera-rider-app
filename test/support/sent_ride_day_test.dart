import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support_screens_server.dart';

/// What support reads the next day must not say "today": the subject and the
/// ride's lines hold the date alone.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = RideTicketServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(() => L10n.use('en'));
  });

  for (final code in L10n.codes) {
    for (final days in [0, 1, -3]) {
      for (final fromHelp in [true, false]) {
        testWidgets('$code, ${days == 0
                ? 'today'
                : days == 1
                ? 'tomorrow'
                : 'before'}, '
            '${fromHelp ? 'Get help' : 'a topic with a ride'}', (tester) async {
          L10n.use(code);
          final now = DateTime.now();
          final at = DateTime(now.year, now.month, now.day + days, 21, 38);
          final ride = supportTrip('trp_1', at: at);
          await tester.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, _) => MaterialApp(
                home: fromHelp
                    ? RideHelpScreen(ride: ride, initialChoice: 'lost_item')
                    : SupportChat(
                        topic: 'lost_item',
                        ride: SupportController.rideFor(ride),
                      ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final name = fromHelp ? 'ride-help' : 'support-message';
          await tester.enterText(
            find.byKey(ValueKey(fromHelp ? '$name-message' : '$name-field')),
            'My words',
          );
          await tester.pump();
          await tester.tap(find.byKey(ValueKey('$name-send')));
          await tester.pumpAndSettle();
          final body = server.bodyOf(server.posts.single);
          final l = L10n.current;
          final day = days < 0
              ? L10n.formatDate(at, 'EEE, d MMM')
              : L10n.formatDate(at, 'd MMM');
          final text = '${body['text']}';
          final lines = text.split('\n');
          printOnFailure('${body['subject']}\n$text');
          // The six lines, in their order, an empty one, his words.
          expect(lines, hasLength(8));
          for (final (i, label) in [
            l.rideHelpLineType(''),
            l.rideHelpLineWhen(''),
            l.rideHelpLineFrom(''),
            l.rideHelpLineTo(''),
            l.rideHelpLinePrice(''),
            l.rideHelpLinePayment(''),
          ].indexed) {
            expect(lines[i], startsWith(label));
          }
          expect(lines.sublist(6), ['', 'My words']);
          for (final sent in [lines[1], '${body['subject']}']) {
            for (final word in [l.todayDate(''), l.tomorrowDate('')]) {
              expect(sent, isNot(contains(word)));
            }
            expect(sent, endsWith('$day · 21:38'));
          }
        });
      }
    }
  }
}
