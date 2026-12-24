import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../plan_proofs/job19_support_server.dart';

/// Order 12:38 UTC 24 Dec (owner's decision): the support topic lost_item
/// asks for the exact ride at every door: pick the ride first (required),
/// its details above the message, the ticket carries tripId so the admin
/// can open the trip. Rides from the server's list; if it does not load,
/// try again. Name: "Lost or found item" / "Borttappat eller upphittat" /
/// "Objet perdu ou trouvé".
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() {
    SupportTicketRepository.debugApi = null;
    L10n.use('en');
  });

  final ride = SupportRide(
    id: 'ondemand-trp_1',
    title: 'Till Odenplan',
    when: DateTime(2026, 10, 26, 22, 32),
    price: 54,
    image: 'assets/images/rides/movera.webp',
  );

  Future<void> openLostItem(
    WidgetTester tester, {
    required Future<List<SupportRide>> Function() rides,
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SupportTopicLines(
            load: () async => supportTopics,
            loadRides: rides,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-topic-lost_item')));
    await tester.pumpAndSettle();
  }

  testWidgets('the topic opens the ride list first, never the message', (
    tester,
  ) async {
    await openLostItem(tester, rides: () async => [ride]);
    expect(find.byType(SupportChat), findsNothing);
    expect(find.byKey(const ValueKey('support-message-field')), findsNothing);
    expect(find.text('Till Odenplan'), findsOneWidget);
  });

  testWidgets('the picked ride stands above the message and the ticket '
      'carries its tripId (the server\'s answer)', (tester) async {
    final server = SupportServer()..install();
    await openLostItem(tester, rides: () async => [ride]);
    await tester.tap(find.text('Till Odenplan'));
    await tester.pumpAndSettle();
    final chat = tester.widget<SupportChat>(find.byType(SupportChat));
    expect(chat.topic, 'lost_item');
    expect(chat.ride, ride);
    final rideTop = tester.getTopLeft(find.text('Till Odenplan')).dy;
    final field = find.byKey(const ValueKey('support-message-field'));
    expect(rideTop, lessThan(tester.getTopLeft(field).dy));
    await tester.enterText(field, 'I left my bag');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('support-message-send')));
    await tester.pumpAndSettle();
    final post = server.posts.single;
    expect(post.url.path, endsWith('/support/tickets'));
    final body = jsonDecode(post.body) as Map<String, dynamic>;
    expect(body['tripId'], 'trp_1');
    expect(body['category'], 'lost_item');
    expect(body['text'], 'I left my bag');
  });

  testWidgets('the rides do not load: Try again, then the list', (
    tester,
  ) async {
    var calls = 0;
    await openLostItem(
      tester,
      rides: () async {
        calls++;
        if (calls == 1) throw StateError('offline');
        return [ride];
      },
    );
    expect(find.text('Till Odenplan'), findsNothing);
    await tester.tap(find.text(L10n.current.retry));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Till Odenplan'), findsOneWidget);
  });

  testWidgets('without a ride the lost_item message is never sent', (
    tester,
  ) async {
    final sent = <Object?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SupportChat(
          contact: const SupportContact(email: ''),
          topic: 'lost_item',
          sendTopic: ({tripId, required category, required text}) async {
            sent.add(category);
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('support-message-field'));
    if (field.evaluate().isNotEmpty) {
      await tester.enterText(field, 'My bag');
      await tester.pump();
      final send = find.byKey(const ValueKey('support-message-send'));
      if (send.evaluate().isNotEmpty) {
        await tester.tap(send, warnIfMissed: false);
        await tester.pumpAndSettle();
      }
    }
    expect(sent, isEmpty);
  });

  test('the name in the three languages', () {
    final names = <String>[];
    for (final lang in ['en', 'sv', 'fr']) {
      L10n.use(lang);
      names.add(supportTopicLabel(L10n.current, 'lost_item'));
    }
    expect(names, [
      'Lost or found item',
      'Borttappat eller upphittat',
      'Objet perdu ou trouvé',
    ]);
  });
}
