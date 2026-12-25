import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';

/// Contract v0.18.51 §73 (riderTripPushBell, S4 ISSUE 2): the server writes
/// the rider's pushes with bell true, so each is also a row of
/// GET /notifications. A push the app already showed (foreground, kept
/// under its message id) and the server's row of the same notice (its
/// notificationId) must be ONE bell row.
///
/// Owner 2026-12-25: the moments of a ride are no rows of the page.
void main() {
  final at = DateTime.utc(2026, 11, 7, 15, 30);

  Map<String, dynamic> serverPage(String kind) => {
    'items': [
      {
        'notificationId': 'ntf_77',
        'kind': kind,
        'title': 'Confirm your card',
        'body': 'For your booked ride.',
        'tripId': 'trp_7',
        'deepLink': 'movera://trips/trp_7',
        'at': at.toIso8601String(),
        'read': false,
      },
    ],
    'nextCursor': null,
  };

  test('a trip push the server lists is no row; a card notice is', () {
    final store = NotificationsRepository(now: () => at);
    store.syncServer(serverPage('trip_update'));
    expect(store.all(), isEmpty);
    store.syncServer(serverPage('card_confirm_needed'));
    expect(store.all().single.title, 'Confirm your card');
  });

  test('a foreground push and its server row are one bell row', () {
    final store = NotificationsRepository(now: () => at);
    // As FirebasePushService builds it: the FCM message id and the data.
    final push = PushPayload.fromMap(
      {
        'kind': 'card_confirm_needed',
        'notificationId': 'ntf_77',
        'tripId': 'trp_7',
        'deepLink': 'movera://trips/trp_7',
      },
      messageId: '0:1730993400000000%fcm',
      title: 'Confirm your card',
      body: 'For your booked ride.',
      sentAt: at,
    );
    store.ingest(push, read: false);
    expect(store.all(), hasLength(1));
    store.syncServer(serverPage('card_confirm_needed'));
    expect(store.all(), hasLength(1), reason: '${store.all().length} rows');
  });
}
