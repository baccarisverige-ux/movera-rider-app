import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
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
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;
import 'job19_support_server.dart';

const _tooLong =
    'Your message is too long. Please shorten it to at most 5000 characters.';

/// Plan job 19: the server takes at most 5000 characters in a message
/// (contract `TicketRequest.text`). A longer first message says so, keeps the
/// words and sends nothing; it never says "Check your connection".
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = SupportServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  const contact = SupportContact(email: '');
  final long = 'a' * 5001;

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> send(
    WidgetTester tester, {
    required String field,
    required String button,
    required String text,
  }) async {
    await tester.enterText(find.byKey(ValueKey(field)), text);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(ValueKey(button)));
    await tester.tap(find.byKey(ValueKey(button)));
    await tester.pumpAndSettle();
  }

  void refusedInWords(String field) {
    expect(find.text(_tooLong), findsOneWidget);
    expect(find.text(L10n.current.supportSendFailed), findsNothing);
    expect(server.posts, isEmpty);
    expect(
      find.descendant(
        of: find.byKey(ValueKey(field)),
        matching: find.text(long),
      ),
      findsOneWidget,
      reason: 'the words stay',
    );
  }

  RideDisputeRepository disputes() => RideDisputeRepository(api: server.api);

  final chats = <String, Widget Function()>{
    'help without a ride': () => const SupportChat(contact: contact),
    'a topic': () => const SupportChat(contact: contact, topic: 'account'),
    'an issue on a ride': () => SupportChat(
      contact: contact,
      ride: SupportRide(
        id: 'ondemand-trp_1',
        title: 'To Odenplan',
        when: DateTime(2026, 12, 20, 12),
        price: 54,
        image: 'assets/images/rides/movera.webp',
      ),
      send: ({required rideId, required reason, detail}) =>
          disputes().submit(rideId: rideId, reason: reason, detail: detail),
    ),
  };
  for (final entry in chats.entries) {
    testWidgets('${entry.key}: too long', (tester) async {
      await pump(tester, entry.value());
      await send(
        tester,
        field: 'support-message-field',
        button: 'support-message-send',
        text: long,
      );
      refusedInWords('support-message-field');
    });
  }

  testWidgets('Get help on a past ride: too long', (tester) async {
    await pump(
      tester,
      RideHelpScreen(ride: completedRides.first, initialChoice: 'payment'),
    );
    await send(
      tester,
      field: 'ride-help-message',
      button: 'ride-help-send',
      text: long,
    );
    refusedInWords('ride-help-message');
  });

  testWidgets('Report an issue on the receipt: too long', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: RideCompletedTripDetail(
          rideId: 'trp_1',
          receiptLoader: (_) async => null,
          receiptRetryDelays: const [],
          controller: RideCompleteController(
            disputes: disputes(),
            trips: const TripReceiptRepository(
              receipt: TripReceipt(
                pickup: 'Odenplan',
                destination: 'Slussen',
                total: '122 kr',
                method: 'Cash',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('receipt-report-issue')));
    await tester.pumpAndSettle();
    await send(
      tester,
      field: 'receipt-dispute-detail',
      button: 'receipt-dispute-submit',
      text: long,
    );
    refusedInWords('receipt-dispute-detail');
  });

  // The server counts characters, not the phone's 16-bit units: an emoji is one.
  for (final text in ['a' * 5000, '😀' * 5000]) {
    testWidgets('exactly 5000 (${text.length} units): sent', (tester) async {
      await pump(tester, const SupportChat(contact: contact));
      await send(
        tester,
        field: 'support-message-field',
        button: 'support-message-send',
        text: text,
      );
      expect(server.posts, hasLength(1));
      expect(server.bodyOf(server.posts.single)['text'], text);
    });
  }
}
