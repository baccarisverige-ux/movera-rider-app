import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract 0.18.231 `supportDesk.releaseConditions` (1) and (2): the server
/// sends new fields (auto, unread, feedback.stars) and automatic messages
/// without a name; the app on main reads them as before.
void main() {
  final message = {
    'messageId': 'm1',
    'from': 'support',
    'text': 'We are on it.',
    'at': '2026-12-22T10:00:00Z',
    'auto': 'first_reply',
  };
  final ticket = {
    'ticketId': 'tkt_1',
    'subject': 'Help',
    'category': 'help',
    'status': 'resolved',
    'updatedAt': '2026-12-22T10:00:00Z',
    'unread': true,
    'origin': 'person',
    'feedback': {'stars': 5, 'text': '', 'at': '2026-12-22T11:00:00Z'},
    'messages': [message],
  };

  SupportTicketRepository server() => SupportTicketRepository(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.staging.movera.example',
      ),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/support/tickets')) {
          return http.Response(
            jsonEncode({
              'items': [ticket],
              'nextCursor': null,
            }),
            200,
          );
        }
        return http.Response(jsonEncode(ticket), 200);
      }),
    ),
  );

  void same(SupportTicketView view) {
    expect(view.id, 'tkt_1');
    expect(view.subject, 'Help');
    expect(view.status, 'resolved');
    expect(view.updatedAt, DateTime.utc(2026, 12, 22, 10));
    expect(view.messages, hasLength(1));
    expect(view.messages.single.fromSupport, isTrue);
    expect(view.messages.single.text, 'We are on it.');
  }

  test('(1) a ticket with unknown fields is read as before', () async {
    same(await server().one('tkt_1'));
  });

  test('(1) a ticket list with unknown fields is read as before', () async {
    final list = await server().mine();
    expect(list, hasLength(1));
    expect(list.single.id, 'tkt_1');
  });

  test('(1) a message with unknown fields is read as before', () {
    final read = SupportTicketMessage.fromJson({
      ...message,
      'unread': true,
      'feedback': {'stars': 4},
    });
    expect(read.fromSupport, isTrue);
    expect(read.text, 'We are on it.');
    expect(read.adminName, isNull);
    expect(read.supportName, isNull);
  });

  test('(2) a message without adminName and supportName: Movera Support', () {
    final read = SupportTicketMessage.fromJson(message);
    String line(String code) =>
        supportSenderLine(lookupAppLocalizations(Locale(code)), read);
    expect(line('en'), 'Movera Support');
    expect(line('sv'), 'Movera Support');
    // French keeps its approved word for the same name.
    expect(
      line('fr'),
      lookupAppLocalizations(const Locale('fr')).supportMovera,
    );
  });
}
