import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_support_server.dart';

/// Plan job 19, N2: a support answer in the Notifications list opens its
/// ticket.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideRestoreCoordinator.instance.authRootShowing = false;
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> tapRow(
    WidgetTester tester,
    NotificationsRepository store,
  ) async {
    final server = SupportServer()..say('tkt_7', 'We found your umbrella.');
    server.install();
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: NotificationScreen(
            controller: NotificationsController(store: store),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply from Movera Support'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportTicketThread), findsOneWidget);
    expect(find.text('We found your umbrella.'), findsOneWidget);
    expect(server.requests.last.url.path, '/api/v1/support/tickets/tkt_7');
  }

  testWidgets('a row read from the server opens the ticket', (tester) async {
    await tapRow(
      tester,
      NotificationsRepository()..syncServer({
        'items': [
          {
            'notificationId': 'n1',
            'kind': 'support_reply',
            'title': 'Reply from Movera Support',
            'body': 'Open the app to read it.',
            'at': '2026-12-22T10:00:00Z',
            'read': false,
            'deepLink': 'movera://support/tkt_7',
          },
        ],
      }),
    );
  });

  testWidgets('a row that came as a push opens the ticket', (tester) async {
    await tapRow(
      tester,
      NotificationsRepository()..ingest(
        PushPayload.fromMap({
          'kind': 'support_reply',
          'notificationId': 'n1',
          'title': 'Reply from Movera Support',
          'deepLink': 'movera://support/tkt_7',
        }),
        read: false,
      ),
    );
  });
}
