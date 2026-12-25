import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_booking/data/driver_repository.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/data/ride_dispute_repository.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

const _receipt = TripReceipt(
  pickup: 'Odenplan',
  destination: 'Slussen',
  total: '122 kr',
  method: 'Cash',
);

/// Plan job 19, N3: the answer to the first try is lost and the rider taps
/// send again: the same Idempotency-Key, so the server makes one ticket.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = SupportServer()..install();
    server.onPost = (_) async => server.posts.length == 1
        ? throw http.ClientException('the answer was lost')
        : null;
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> sendTwice(WidgetTester tester, Finder button) async {
    for (var i = 1; i <= 2; i++) {
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(server.posts, hasLength(i), reason: 'test setup');
    }
    expect(server.posts.first.url.path, '/api/v1/support/tickets');
    expect(server.keys.toSet(), hasLength(1));
  }

  const contact = SupportContact(email: '');
  final ride = SupportRide(
    id: 'ondemand-trp_1',
    title: 'To Odenplan',
    when: DateTime(2026, 12, 20, 12),
    price: 54,
    image: 'assets/images/rides/movera.webp',
  );

  final chats = <String, Widget>{
    'help without a ride': const SupportChat(contact: contact),
    'a topic': SupportChat(contact: contact, topic: 'account'),
  };
  for (final entry in chats.entries) {
    testWidgets('${entry.key}: one key', (tester) async {
      await pump(tester, entry.value);
      await tester.enterText(
        find.byKey(const ValueKey('support-message-field')),
        'I need help',
      );
      await tester.pump();
      await sendTwice(
        tester,
        find.byKey(const ValueKey('support-message-send')),
      );
    });
  }

  testWidgets('an issue on a ride: one key', (tester) async {
    final disputes = RideDisputeRepository(api: server.api);
    await pump(
      tester,
      SupportChat(
        contact: contact,
        ride: ride,
        send: ({required rideId, required reason, detail}) =>
            disputes.submit(rideId: rideId, reason: reason, detail: detail),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('support-message-field')),
      'The driver took a detour',
    );
    await tester.pump();
    await sendTwice(tester, find.byKey(const ValueKey('support-message-send')));
  });

  testWidgets('Get help on a past ride: one key', (tester) async {
    await pump(
      tester,
      RideHelpScreen(ride: completedRides.first, initialChoice: 'payment'),
    );
    await tester.enterText(
      find.byKey(const ValueKey('ride-help-message')),
      'The price is wrong',
    );
    await tester.pump();
    await sendTwice(tester, find.byKey(const ValueKey('ride-help-send')));
  });

  testWidgets('Report an issue on the receipt: one key', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: RideCompletedTripDetail(
          rideId: 'trp_1',
          receiptLoader: (_) async => null,
          receiptRetryDelays: const [],
          controller: RideCompleteController(
            disputes: RideDisputeRepository(api: server.api),
            trips: const TripReceiptRepository(receipt: _receipt),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('receipt-report-issue')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('receipt-dispute-detail')),
      'The total is wrong',
    );
    await tester.pump();
    await sendTwice(
      tester,
      find.byKey(const ValueKey('receipt-dispute-submit')),
    );
  });

  test('a new message after a sent one has its own key', () async {
    server.onPost = null;
    final repository = SupportTicketRepository();
    for (var i = 0; i < 2; i++) {
      await repository.open(category: 'help', subject: 'Hi', text: 'Hi');
    }
    expect(server.keys.toSet(), hasLength(2));
  });

  for (final (name, first, keys) in <(String, http.Response? Function(), int)>[
    ('a server fault keeps the key', () => http.Response('{}', 500), 1),
    ('no answer in time keeps the key', () => throw TimeoutException('x'), 1),
    (
      'a key used for something else is dropped, or it never goes out',
      () => SupportServer.refuse(409, 'conflict', 'idempotency_key_reused'),
      2,
    ),
  ]) {
    test(name, () async {
      server.onPost = (_) async => server.posts.length == 1 ? first() : null;
      final repository = SupportTicketRepository();
      Future<void> open() =>
          repository.open(category: 'help', subject: 'Hi', text: 'Hi');
      await expectLater(open(), throwsA(anything));
      await open();
      expect(server.posts, hasLength(2));
      expect(server.keys.toSet(), hasLength(keys));
    });
  }

  test('after a refusal the next try is a new request', () async {
    server.onPost = (_) async => server.posts.length == 1
        ? SupportServer.refuse(400, 'invalid_request', 'topic_off')
        : null;
    final repository = SupportTicketRepository();
    Future<void> open() =>
        repository.open(category: 'help', subject: 'Hi', text: 'Hi');
    await expectLater(open(), throwsA(anything));
    await open();
    expect(server.keys.toSet(), hasLength(2));
  });
}
