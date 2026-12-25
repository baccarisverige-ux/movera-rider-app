// The rider's support screens in the look the owner approved on 2026-12-25:
// see look_pictures.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../support/support_screens_server.dart';
import 'look_pictures.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Widget _list() {
  // The rows are of this year.
  ServerClock.observeDateHeader('Fri, 25 Dec 2026 12:00:00 GMT');
  addTearDown(ServerClock.reset);
  final server = RideTicketServer()..unread = true;
  server
    ..more = {
      ...server.more,
      'lastMessageAt': '2026-12-22T21:52:00',
      'lastMessage': {
        'from': 'support',
        'text': 'We are asking the driver. You get an answer here.',
      },
    }
    ..install();
  return const SupportMessages();
}

Widget _thread({String status = 'open'}) {
  final server = RideTicketServer()
    ..status = status
    ..write(supportFirstText);
  if (status == 'open') {
    server.say('tkt_1', 'We are asking the driver. You get an answer here.');
  } else {
    server.say(
      'tkt_1',
      'We found your phone. The driver brings it back today.',
    );
  }
  server.install();
  return SupportTicketThread(
    ticketId: 'tkt_1',
    repository: SupportTicketRepository(),
  );
}

/// Two of the staff, one after the other (picture admin-support-chat-5).
Widget _joined() {
  final server = RideTicketServer()..write(supportFirstText);
  for (final (name, words) in [
    ('Anna', 'Hello, I look at your ride.'),
    ('Muhammad', 'Hello, I go on with you.'),
  ]) {
    server
      ..auto('tkt_1', 'support_joined', switch (L10n.code) {
        'sv' => '$name har gått med i konversationen',
        'fr' => '$name a rejoint la conversation',
        _ => '$name has joined the conversation',
      }, name: name)
      ..auto('tkt_1', 'later_kind', words, name: name);
  }
  server.install();
  return SupportTicketThread(
    ticketId: 'tkt_1',
    repository: SupportTicketRepository(),
  );
}

Widget _select({List<SupportRide>? rides, String topic = 'lost_item'}) =>
    SelectSupportRide(
      topic: topic,
      today: DateTime(2026, 12, 25),
      loadRides: () async => rides ?? pictureRides(),
    );

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _days(WidgetTester tester, {bool done = true}) async {
  await tester.tap(_key('support-filter-date'));
  await tester.pumpAndSettle();
  await _tap(tester, 'days-calendar-2026-12-18');
  await _tap(tester, 'days-calendar-2026-12-21');
  if (!done) return;
  await tester.tap(_key('days-calendar-done'));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    SupportTicketRepository.debugApi = null;
    SupportDraft.clear();
  });
  lookPictures(
    {
      'support_list': _list,
      'support_thread': _thread,
      'support_thread_joined': _joined,
      'support_thread_closed': () => _thread(status: 'resolved'),
      'support_select': _select,
      'support_select_none': () => _select(rides: const []),
      // Safety: the small line under the list, to write without a ride.
      'support_select_safety': () => _select(topic: 'safety'),
      'support_calendar': _select,
      'support_select_days': _select,
      'support_write': () => SupportChat(
        ride: pictureRides().first,
        topic: 'lost_item',
        initialText: 'I lost my phone',
      ),
    },
    act: {
      'support_calendar': (tester) => _days(tester, done: false),
      'support_select_days': _days,
    },
  );
}
