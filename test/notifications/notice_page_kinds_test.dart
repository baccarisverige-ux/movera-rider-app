import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-25: the Notification page shows no ride status notice;
/// messages from support, money and account notices and receipts stand there.
///
/// Every kind the server writes to a rider (server main, 2026-12-25).
const _hidden = [
  'trip_update',
  'ride_check',
  'call_ringing',
  'trip_message',
  'reservation_reminder',
  'reservation_driver_found',
  'reservation_no_driver',
  'reservation_no_driver_found',
  'reservation_rider_blocked',
  'ride.driver_arrived',
  'trip.updated',
];

const _shown = [
  'support_reply',
  'refund',
  'receipt',
  'wallet_credit',
  'card_confirm_needed',
  'card_renewal_refused',
  'card_renewal_pay_in_car',
  'card_debt_paid',
  'card_debt_paid_by_credit',
  'card_debt_try_failed',
  'card_debt_try_stopped',
  'card_debt_try_needs_you',
  'phone_changed',
  'email_changed',
  'review_warning',
  'biometric_invite',
  // Not known to this app: never hidden by accident.
  'reservation_something_new',
  'something_new',
];

DateTime _now() => DateTime.utc(2026, 12, 25, 12);

Map<String, dynamic> _row(String id, String kind, {int minutesAgo = 0}) => {
  'notificationId': id,
  'kind': kind,
  'title': 'Title $id',
  'body': 'Body $id',
  'at': _now().subtract(Duration(minutes: minutesAgo)).toIso8601String(),
  'read': false,
  if (kind == 'support_reply') 'deepLink': 'movera://support/tkt_1',
};

/// `GET /notifications` as the live server answers it: newest first, in
/// pages, `nextCursor` null at the end.
class _Server {
  _Server(this.rows);

  final List<Map<String, dynamic>> rows;
  final asked = <String>[];

  Future<Map<String, dynamic>> get(String path) async {
    asked.add(path);
    final query = Uri.parse(path).queryParameters;
    final cursor = query['cursor'] ?? 'at 0+/=';
    final start = int.parse(RegExp(r'^at (\d+)\+/=$').firstMatch(cursor)![1]!);
    final end = start + int.parse(query['limit']!);
    return {
      'items': rows.skip(start).take(end - start).toList(),
      // Signs a query must escape.
      'nextCursor': rows.length > end ? 'at $end+/=' : null,
    };
  }
}

(NotificationsRepository, NotificationsController, _Server) _page(
  List<Map<String, dynamic>> rows,
) {
  final store = NotificationsRepository(now: _now);
  final server = _Server(rows);
  return (
    store,
    NotificationsController(store: store, fetch: server.get),
    server,
  );
}

Future<void> _show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // The page reads the rides kept on the phone too, for their receipts.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('from the server: no ride notice; the others stay', () async {
    final (store, controller, _) = _page([
      for (final kind in _hidden) _row('h_$kind', kind),
      for (final kind in _shown) _row('s_$kind', kind),
    ]);
    await controller.refreshFromServer();
    expect(store.all().map((n) => n.kind).toSet(), _shown.toSet());
  });

  test('a push kept on the phone: the same rule', () {
    final store = NotificationsRepository(now: _now);
    for (final kind in [..._hidden, ..._shown]) {
      store.ingest(
        PushPayload.fromMap({
          'kind': kind,
          'notificationId': 'n_$kind',
        }, title: 'Title'),
        read: false,
      );
    }
    expect(store.all().map((n) => n.messageId).toSet(), {
      for (final kind in _shown) 'n_$kind',
    });
  });

  test('support messages under 120 ride notices are still found', () async {
    final (store, controller, server) = _page([
      for (var i = 0; i < 120; i++) _row('ride_$i', 'trip_update'),
      _row('answer', 'support_reply', minutesAgo: 200),
      _row('credit', 'wallet_credit', minutesAgo: 300),
    ]);
    await controller.refreshFromServer();
    expect(store.all().map((n) => n.messageId), ['answer', 'credit']);
    expect(server.asked, hasLength(2));
    expect(server.asked.first, NotificationsController.serverPath);
  });

  test('a page full of shown notices is read once', () async {
    final (store, controller, server) = _page([
      for (var i = 0; i < 130; i++)
        _row('r_$i', 'wallet_credit', minutesAgo: i),
    ]);
    await controller.refreshFromServer();
    expect(store.all(), hasLength(50));
    expect(server.asked, hasLength(1));
  });

  test('it reads on only so far', () async {
    final (store, controller, server) = _page([
      for (var i = 0; i < 2000; i++) _row('ride_$i', 'trip_update'),
    ]);
    await controller.refreshFromServer();
    expect(store.all(), isEmpty);
    // Up to 650 rows in four calls (Fable 1 on 168: it was ten).
    expect(server.asked, hasLength(4));
  });

  test('an answer without a new cursor ends the reading', () async {
    final store = NotificationsRepository(now: _now);
    var asked = 0;
    await NotificationsController(
      store: store,
      fetch: (_) async {
        asked++;
        return {
          'items': [_row('ride', 'trip_update')],
          'nextCursor': 'same',
        };
      },
    ).refreshFromServer();
    expect(asked, 2);
  });

  test('a later page that fails keeps what was read', () async {
    final store = NotificationsRepository(now: _now);
    final server = _Server([
      _row('credit', 'wallet_credit'),
      for (var i = 0; i < 80; i++) _row('ride_$i', 'trip_update'),
    ]);
    await NotificationsController(
      store: store,
      fetch: (path) => path.contains('cursor')
          ? Future.error(StateError('no answer'))
          : server.get(path),
    ).refreshFromServer();
    expect(store.all().map((n) => n.messageId), ['credit']);
  });

  test('a sign-out while reading ends it; nothing of it is kept', () async {
    final store = NotificationsRepository(now: _now);
    final server = _Server([
      for (var i = 0; i < 60; i++) _row('ride_$i', 'trip_update'),
      _row('answer', 'support_reply'),
    ]);
    await NotificationsController(
      store: store,
      fetch: (path) async {
        final page = await server.get(path);
        store.clear();
        return page;
      },
    ).refreshFromServer();
    expect(server.asked, hasLength(1));
    expect(store.all(), isEmpty);
  });

  testWidgets('on the page: the support message, its dot, and a tap opens the '
      'ticket', (tester) async {
    final (_, controller, _) = _page([
      _row('ride', 'trip_update'),
      _row('answer', 'support_reply', minutesAgo: 5),
      _row('chat', 'trip_message', minutesAgo: 6),
    ]);
    await controller.refreshFromServer();
    final opened = <String>[];
    await _show(
      tester,
      NotificationScreen(
        controller: controller,
        openSupport: (ticket) async {
          opened.add(ticket);
          return true;
        },
      ),
    );
    expect(find.text('Title answer'), findsNothing);
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    expect(find.text('Title answer'), findsOneWidget);
    expect(find.text('Title ride'), findsNothing);
    expect(find.text('Title chat'), findsNothing);
    // One shown row, one dot.
    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('Unread')), findsOneWidget);
    handle.dispose();
    await tester.tap(find.text('Title answer'));
    await tester.pumpAndSettle();
    expect(opened, ['tkt_1']);
  });

  testWidgets('only ride notices: the page is empty as today', (tester) async {
    final (_, controller, _) = _page([_row('ride', 'trip_update')]);
    await controller.refreshFromServer();
    await _show(tester, NotificationScreen(controller: controller));
    expect(find.text('Title ride'), findsNothing);
    expect(find.text("You're all caught up."), findsOneWidget);
  });
}
