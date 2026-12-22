// M10 (ORDERS-M, proof only; row L-PUSH-NO-END-TIME, rider column): a
// phone that was off gets an "Incoming call" notice whose ringing ended
// long ago. With the app closed the rider taps it. What does the rider
// see? Proof only: no change in lib/.
//
// Answer pinned here: the tap opens the TRIP (openRide with its trip id),
// as every trip notice does; it is no Notifications row; and the notice
// itself never opens the call screen: RiderTripCalls opens it only for a
// call_ringing that comes on the trip's live line (rider_trip_calls.dart
// receive), and that line drops a ring older than 120 s
// (api_ride_realtime.dart _staleRing, L's half of M10).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/calls/application/rider_trip_calls.dart';
import 'package:movera_rider/features/calls/domain/trip_call_session.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app was closed: the tapped notice is the initial message.
class _ClosedAppPush implements PushService {
  _ClosedAppPush(this.initial);
  final PushPayload initial;
  @override
  Stream<PushPayload> get foregroundMessages => const Stream.empty();
  @override
  Stream<PushPayload> get openedMessages => const Stream.empty();
  @override
  Future<PushPayload?> takeInitialMessage() async => initial;
  @override
  Future<void> register() async {}
  @override
  Future<void> unregister() async {}
}

class _NoCallApi implements CallApi {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('no call API in this proof');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final age in const [Duration(minutes: 5), Duration(seconds: 10)]) {
    test(
      'app closed, tap on a call notice ${age.inSeconds} s old: the trip '
      'opens, no call screen from the notice, no Notifications row',
      () async {
        // The rider signed in on this phone yesterday (before the call).
        SharedPreferences.setMockInitialValues({
          UserDataWipe.sessionStartedKey: DateTime.now()
              .subtract(const Duration(days: 1))
              .toUtc()
              .toIso8601String(),
        });
        final calls = RiderTripCalls(api: _NoCallApi());
        var callScreens = 0;
        calls.onIncoming = (_) => callScreens++;
        RiderTripCalls.instance = calls;
        addTearDown(() => RiderTripCalls.instance = null);
        final openedTrips = <String>[];
        var notificationsOpened = 0;
        final store = NotificationsRepository();
        final notice = PushPayload.fromMap(
          {
            'kind': PushPayload.callRingingKind,
            'tripId': 'trp_old_call',
            'callId': 'call_1',
            'deepLink': 'movera://trips/trp_old_call/call',
          },
          title: 'Incoming call',
          body: 'Ali is calling',
          messageId: 'n-call-1',
          sentAt: DateTime.now().subtract(age),
        );
        expect(notice.isIncomingCall, isTrue);
        final coordinator = PushCoordinator(
          push: _ClosedAppPush(notice),
          notifications: NotificationsController(store: store),
          openRide: (tripId) async {
            openedTrips.add(tripId);
            return true;
          },
          openNotifications: () => notificationsOpened++,
        );
        addTearDown(coordinator.stop);
        await coordinator.start();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(openedTrips, ['trp_old_call'], reason: 'the trip opens');
        expect(notificationsOpened, 0);
        expect(store.all(), isEmpty, reason: 'no Notifications row');
        expect(callScreens, 0, reason: 'the notice opens no call screen');
        expect(calls.incoming.value, isNull);
      },
    );
  }
}
