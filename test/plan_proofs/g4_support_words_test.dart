import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/reservations/presentation/paused_booking_note.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Row L-SUPPORT-RIDER-SMALL, parts 1 and 2 (session G, G4; words from the
/// leading session 2026-12-22 22:35).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() {
    L10n.use('en');
    RiderModeration.current.value = RiderModeration.none;
  });

  Widget app(Widget child, String lang) => MaterialApp(
    locale: Locale(lang),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  for (final (lang, paused, blocked) in [
    (
      'en',
      'Your account is paused. To cancel this booked ride, write to support.',
      'Your account is blocked. To cancel this booked ride, write to support.',
    ),
    (
      'sv',
      'Ditt konto är pausat. Skriv till supporten för att avboka den här '
          'bokade resan.',
      'Ditt konto är spärrat. Skriv till supporten för att avboka den här '
          'bokade resan.',
    ),
    (
      'fr',
      "Votre compte est suspendu. Pour annuler cette course programmée, "
          "écrivez à l'assistance.",
      "Votre compte est bloqué. Pour annuler cette course programmée, "
          "écrivez à l'assistance.",
    ),
  ]) {
    testWidgets('$lang: a banned account is not told "paused"', (tester) async {
      L10n.use(lang);
      RiderModeration.current.value = const RiderModeration(
        level: ModerationLevel.banned,
      );
      await tester.pumpWidget(app(const PausedBookingNote(), lang));
      await tester.pumpAndSettle();
      expect(find.text(blocked), findsOneWidget);
      expect(find.text(paused), findsNothing);

      RiderModeration.current.value = const RiderModeration(
        level: ModerationLevel.paused,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const PausedBookingNote(), lang));
      await tester.pumpAndSettle();
      expect(find.text(paused), findsOneWidget);
    });
  }

  for (final (lang, note) in [
    ('en', 'This conversation is closed. To write again, go to Support.'),
    (
      'sv',
      'Den här konversationen är stängd. Gå till Support om du vill skriva '
          'igen.',
    ),
    (
      'fr',
      'Cette conversation est fermée. Pour écrire à nouveau, allez dans '
          'Support.',
    ),
  ]) {
    testWidgets('$lang: a closed ticket names no button that is not there', (
      tester,
    ) async {
      L10n.use(lang);
      final closed = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.staging.movera.example',
        ),
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'ticketId': 'tkt_1',
              'subject': 'Lost my umbrella',
              'category': 'help',
              'status': 'closed',
              'updatedAt': '2026-10-27T10:00:00Z',
              'messages': const [],
            }),
            200,
          ),
        ),
      );
      await tester.pumpWidget(
        app(
          SupportTicketThread(
            ticketId: 'tkt_1',
            repository: SupportTicketRepository(api: closed),
          ),
          lang,
        ),
      );
      await tester.pumpAndSettle();
      // Each sentence on its own line (chat-2-6).
      expect(find.text(note.replaceFirst('. ', '.\n')), findsOneWidget);
      expect(find.byKey(const ValueKey('support-ticket-new')), findsNothing);
    });
  }
}
