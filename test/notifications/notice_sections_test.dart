import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/history/data/on_demand_ride_history_store.dart';
import 'package:movera_rider/features/history/data/ride_history_repositories.dart';
import 'package:movera_rider/features/history/domain/ride_history_repository.dart';
import 'package:movera_rider/features/history/presentation/ride_receipt_page.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/domain/notice_rows.dart';
import 'package:movera_rider/features/notifications/presentation/notification_look_row.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/push_permission_primer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../trip_details/trip_details_test.dart' show FakeSource, receiptJson;

/// The four sections of the Notification page (owner 2026-12-25, picture
/// notification-page-support-6): All, Messages, Receipts, Promotions.
DateTime _now() => DateTime(2026, 12, 25, 12);

Map<String, dynamic> _notice(
  String id,
  String kind,
  DateTime at, {
  bool read = false,
  String? tripId,
  String? link,
}) => {
  'notificationId': id,
  'kind': kind,
  'title': 'Title $id',
  'body': 'Body $id',
  'at': at.toUtc().toIso8601String(),
  'read': read,
  if (tripId != null) 'tripId': tripId,
  if (link != null) 'deepLink': link,
};

Reservation _ride(
  String id,
  DateTime ended, {
  ReservationStatus status = ReservationStatus.completed,
  bool paymentFailed = false,
  int fee = 0,
  bool noShowReversed = false,
}) => Reservation(
  reservationId: 'ondemand-$id',
  createdAt: ended,
  scheduledPickupAt: ended,
  pickup: const ReservationPlace(label: 'Odenplan'),
  destination: const ReservationPlace(label: 'Slussen'),
  categoryId: 'movera',
  categoryName: 'Movera',
  categoryImage: 'assets/images/rides/movera.webp',
  price: 259,
  paymentMethod: 'Cash',
  status: status,
  paymentFailed: paymentFailed,
  cancellationFee: fee == 0 ? null : Money(fee),
  noShowReversed: noShowReversed,
);

final _notices = [
  _notice('refund', 'refund', DateTime(2026, 12, 25, 9)),
  _notice(
    'answer',
    'support_reply',
    DateTime(2026, 12, 25, 8),
    link: 'movera://support/tkt_1',
  ),
  _notice(
    'answer2',
    'support_reply',
    DateTime(2026, 12, 25, 7),
    link: 'movera://support/tkt_1',
  ),
  _notice(
    'staff',
    'support_reply',
    DateTime(2026, 12, 23, 8),
    link: 'movera://support/tkt_2',
  ),
  _notice('credit', 'wallet_credit', DateTime(2026, 12, 22, 9), read: true),
  _notice('ride', 'trip_update', DateTime(2026, 12, 25, 11)),
];

final _rides = [
  _ride('trp_1', DateTime(2026, 12, 24, 18)),
  _ride('trp_2', DateTime(2026, 12, 21, 18)),
  _ride('trp_off', DateTime(2026, 12, 20), status: ReservationStatus.cancelled),
  _ride('trp_owed', DateTime(2026, 12, 19), paymentFailed: true),
];

NotificationsController _controller(
  Future<Map<String, dynamic>> Function(String path) fetch,
) => NotificationsController(
  store: NotificationsRepository(now: _now),
  fetch: fetch,
);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(402, 874),
  double text = 1,
  Locale locale = const Locale('en'),
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  settle ? await tester.pumpAndSettle() : await tester.pump();
}

Widget _page({
  List<Map<String, dynamic>>? notices,
  RidePages? rides,
  void Function(BuildContext, NoticeRow)? openReceipt,
  Future<bool> Function(String)? openSupport,
  PushPermissionGate? gate,
}) => NotificationScreen(
  controller: _controller((_) async => {'items': notices ?? _notices}),
  readRides: rides ?? (_) async => RideHistoryPage(_rides),
  openReceipt: openReceipt,
  openSupport: openSupport,
  pushGate: gate,
);

typedef RidePages = Future<RideHistoryPage> Function(String? cursor);

/// The titles and lines of the rows, from the top.
List<String> _rows(WidgetTester tester) => [
  for (final row in tester.widgetList<NotificationLookRow>(
    find.byType(NotificationLookRow),
  ))
    row.notice.kind == 'receipt' ? row.notice.subtitle : row.notice.title,
];

Finder _chip(NoticeSection section) =>
    find.byKey(ValueKey('notice-chip-${section.name}'));

Future<void> _choose(WidgetTester tester, NoticeSection section) async {
  await tester.ensureVisible(_chip(section));
  await tester.pumpAndSettle();
  await tester.tap(_chip(section));
  await tester.pumpAndSettle();
}

String _receipt(String day) => 'The receipt for your trip on $day: 259,00 kr.';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('All opens first: money, account and receipts by time; no '
      'message, no ride moment', (tester) async {
    await _pump(tester, _page());
    expect(_rows(tester), [
      'Title refund',
      _receipt('24 Dec'),
      'Title credit',
      _receipt('21 Dec'),
    ]);
    expect(find.byType(PushStatusBanner), findsOneWidget);
  });

  testWidgets('the grey bell card stands over the first row, and only under '
      'All', (tester) async {
    SharedPreferences.setMockInitialValues({
      PushPermissionGate.storageKey: PushConsent.blockedBySystem.name,
    });
    final card = find.textContaining('Ride updates are off');
    await _pump(
      tester,
      _page(gate: PushPermissionGate(push: NoopPushService(), enabled: true)),
    );
    expect(card, findsOneWidget);
    expect(
      tester.getRect(card).bottom,
      lessThan(tester.getRect(find.text('Title refund')).top),
    );
    for (final section in NoticeSection.values.skip(1)) {
      await _choose(tester, section);
      expect(card, findsNothing);
    }
  });

  testWidgets('Messages: only support, with the red number of unread ones; '
      'the bell card stands only under All', (tester) async {
    await _pump(tester, _page());
    final number = find.descendant(
      of: _chip(NoticeSection.messages),
      matching: find.text('3'),
    );
    expect(number, findsOneWidget);
    await _choose(tester, NoticeSection.messages);
    expect(_rows(tester), ['Title answer', 'Title answer2', 'Title staff']);
    expect(find.byType(PushStatusBanner), findsNothing);
  });

  testWidgets('a touch on a message opens its ticket and reads all its '
      'answers; at zero there is no number', (tester) async {
    final opened = <String>[];
    await _pump(
      tester,
      _page(
        openSupport: (id) async {
          opened.add(id);
          return true;
        },
      ),
    );
    await _choose(tester, NoticeSection.messages);
    await tester.tap(find.text('Title answer'));
    await tester.pumpAndSettle();
    expect(opened, ['tkt_1']);
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('Title staff'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('notice-chip-unread')), findsNothing);
  });

  testWidgets('Receipts: one row for each finished ride, newest first, '
      'without a dot; none for a cancelled or unpaid ride', (tester) async {
    await _pump(tester, _page());
    await _choose(tester, NoticeSection.receipts);
    expect(_rows(tester), [_receipt('24 Dec'), _receipt('21 Dec')]);
    expect(find.text('Your receipt'), findsNWidgets(2));
    // The day alone, at the right.
    expect(find.text('24 Dec'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Unread')), findsNothing);
  });

  testWidgets('a receipt staff sent again takes the place of its ride\'s '
      'row, with the server\'s words', (tester) async {
    await _pump(
      tester,
      _page(
        notices: [
          _notice('sent2', 'receipt', DateTime(2026, 12, 25), tripId: 'trp_2'),
          // Without the trip's own field: the link names it.
          _notice(
            'sent1',
            'receipt',
            DateTime(2026, 12, 23),
            link: 'movera-rider://trips/trp_2/receipt',
          ),
        ],
      ),
    );
    await _choose(tester, NoticeSection.receipts);
    expect(_rows(tester), ['Body sent2', _receipt('24 Dec')]);
    await _choose(tester, NoticeSection.all);
    expect(_rows(tester), ['Body sent2', _receipt('24 Dec')]);
  });

  testWidgets('a touch on a receipt opens the receipt of that ride', (
    tester,
  ) async {
    final opened = <String?>[];
    await _pump(tester, _page(openReceipt: (_, row) => opened.add(row.tripId)));
    await _choose(tester, NoticeSection.receipts);
    await tester.tap(find.text(_receipt('21 Dec')));
    expect(opened, ['trp_2']);
  });

  testWidgets('the receipt page: as from the ride\'s details; the ride is '
      'read when only its notice is known', (tester) async {
    final asked = <String>[];
    await _pump(
      tester,
      RideReceiptPage(
        tripId: 'trp_1',
        source: FakeSource(
          receipt: receiptJson('trp_1'),
          tripJson: {'tripId': 'trp_1', 'status': 'completed'},
        ),
        readRide: (id) async {
          asked.add(id);
          return _rides.first;
        },
      ),
    );
    expect(find.byType(TripReceiptScreen), findsOneWidget);
    expect(asked, ['trp_1']);
  });

  testWidgets('a ride whose payment is not settled yet: the page says that '
      'its receipt is not ready, never an empty page', (tester) async {
    // The server answers 409 receipt_not_ready; the ride itself is read.
    final source = FakeSource(
      tripJson: {'tripId': 'trp_1', 'status': 'completed'},
    );
    await _pump(
      tester,
      RideReceiptPage(tripId: 'trp_1', ride: _rides.first, source: source),
    );
    expect(
      find.text('Your receipt is not ready yet. Try again in a few minutes.'),
      findsOneWidget,
    );
    expect(find.byType(TripReceiptScreen), findsNothing);
    source.receipt = receiptJson('trp_1');
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TripReceiptScreen), findsOneWidget);
  });

  testWidgets('a receipt that cannot be read says so; Retry reads it', (
    tester,
  ) async {
    final source = FakeSource();
    await _pump(
      tester,
      RideReceiptPage(tripId: 'trp_1', ride: _rides.first, source: source),
    );
    expect(find.text('Couldn’t load receipts'), findsOneWidget);
    source.receipt = receiptJson('trp_1');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(TripReceiptScreen), findsOneWidget);
  });

  testWidgets('older rides are read to the end, each once', (tester) async {
    final asked = <String?>[];
    await _pump(
      tester,
      _page(
        notices: [],
        rides: (cursor) async {
          asked.add(cursor);
          final page = int.parse(cursor ?? '0');
          // The second page has no finished ride at all.
          return RideHistoryPage([
            for (var i = 0; i < 12; i++)
              _ride(
                'trp_${page * 12 + i}',
                DateTime(2026, 11, 30).subtract(Duration(days: page * 12 + i)),
                status: page == 1
                    ? ReservationStatus.cancelled
                    : ReservationStatus.completed,
              ),
          ], nextCursor: page < 2 ? '${page + 1}' : null);
        },
      ),
    );
    await _choose(tester, NoticeSection.receipts);
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    expect(asked, [null, '1', '2']);
    expect(find.text(_receipt('26 Oct')), findsOneWidget);
  });

  testWidgets('a page of the server with nothing new: it reads on, and the '
      'sign of waiting goes', (tester) async {
    final asked = <String?>[];
    await _pump(
      tester,
      _page(
        notices: const [],
        rides: (cursor) async {
          asked.add(cursor);
          return switch (cursor) {
            null => RideHistoryPage([
              _ride('trp_1', DateTime(2026, 12, 24)),
            ], nextCursor: 'b'),
            'b' => RideHistoryPage([
              _ride('trp_1', DateTime(2026, 12, 24)),
            ], nextCursor: 'c'),
            _ => RideHistoryPage([_ride('trp_2', DateTime(2026, 12, 20))]),
          };
        },
      ),
      settle: false,
    );
    await tester.tap(_chip(NoticeSection.receipts));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(asked, [null, 'b', 'c']);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Your receipt'), findsNWidgets(2));
  });

  testWidgets('a cancelled ride with a fee has its receipt, with the fee; '
      'without a fee, or paid back, none', (tester) async {
    const off = ReservationStatus.cancelled;
    final rides = [
      _ride('fee', DateTime(2026, 12, 24), status: off, fee: 6500),
      _ride('free', DateTime(2026, 12, 23), status: off),
      _ride(
        'back',
        DateTime(2026, 12, 22),
        status: off,
        fee: 6500,
        noShowReversed: true,
      ),
      _ride(
        'owed',
        DateTime(2026, 12, 21),
        status: off,
        fee: 6500,
        paymentFailed: true,
      ),
    ];
    expect(
      [for (final row in NoticeRows.receipts(const [], rides)) row.tripId],
      ['fee'],
    );
    await _pump(
      tester,
      NotificationScreen(
        controller: _controller((_) async => {'items': const []}),
        readRides: (_) async => RideHistoryPage(rides),
      ),
    );
    await _choose(tester, NoticeSection.receipts);
    expect(find.text('Your receipt'), findsOneWidget);
    final body = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .singleWhere((t) => t.startsWith('The receipt for your trip'));
    expect(body, contains('65'));
    expect(body, isNot(contains('259')));
  });

  // Fable 1 on 168: the row said the fare, the receipt what the rider paid.
  test('the row says what the receipt says: the total less Movera\'s part, '
      'by the server\'s own numbers of the ride', () async {
    Map<String, dynamic> kr(int minor) => {
      'amountMinor': minor,
      'currency': 'SEK',
    };
    Map<String, dynamic> trip(
      String id, {
      String method = 'cash',
      String status = 'completed',
      Map<String, dynamic> more = const {},
    }) => {
      'tripId': id,
      'status': status,
      'version': 3,
      'categoryId': 'movera',
      'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'Odenplan'},
      'dropoff': {'lat': 59.32, 'lng': 18.07, 'address': 'Slussen'},
      'fare': kr(20000),
      'paymentMethod': method,
      'createdAt': '2026-12-24T17:00:00Z',
      'updatedAt': '2026-12-24T18:00:00Z',
      'endedAt': '2026-12-24T18:00:00Z',
      ...more,
    };
    final discount = [
      {'code': 'discount', 'paidBy': 'movera', 'amount': kr(-5000)},
    ];
    final wire = [
      trip('plain'),
      trip('credit', more: {'moveraCredit': kr(5000), 'fareLines': discount}),
      // Paid with the wallet first: the credit is still Movera's part.
      trip(
        'wallet',
        more: {
          'moveraCredit': kr(5000),
          'walletApplied': kr(4000),
          'fareLines': discount,
        },
      ),
      trip(
        'card',
        method: 'card',
        more: {'cardPart': kr(15000), 'fareLines': discount},
      ),
      // The country's switch is off: a line, but nothing taken off.
      trip('off', more: {'fareLines': discount}),
      trip(
        'early',
        status: 'cancelled_by_rider',
        more: {
          'finish': {'endedEarly': true, 'total': kr(12000)},
          'fare': kr(12000),
          'moveraCredit': kr(5000),
          'fareLines': discount,
        },
      ),
      // The driver ended it with the rider on board: driven and paid.
      trip(
        'driver',
        status: 'cancelled_by_driver',
        more: {
          'finish': {'endedEarly': true, 'total': kr(9000)},
          'fare': kr(9000),
          'paymentStatus': 'captured',
        },
      ),
      // Cancelled before the pickup: nothing paid, no receipt.
      trip('free', status: 'cancelled_by_driver'),
      trip(
        'noshow',
        status: 'no_show',
        more: {
          'fare': kr(6500),
          'cancellation': {'at': '2026-12-24T18:00:00Z', 'fee': kr(6500)},
        },
      ),
    ];
    final rides = await ApiRideHistoryRepository(
      api: ApiClient(
        client: MockClient(
          (_) async => http.Response(jsonEncode({'items': wire}), 200),
        ),
      ),
    ).loadOnDemand();
    final rows = {
      for (final row in NoticeRows.receipts(const [], rides))
        row.tripId: ReservationFormat.price(row.ride!),
    };
    String money(int minor) => ReservationFormat.money(Money(minor, 'SEK'));
    expect(rows, {
      'plain': money(20000),
      'credit': money(15000),
      'wallet': money(15000),
      'card': money(15000),
      'off': money(20000),
      'early': money(7000),
      'driver': money(9000),
      'noshow': money(6500),
    });
  });

  testWidgets('and the receipt of that ride with credit says the same', (
    tester,
  ) async {
    Map<String, dynamic> kr(int minor) => {
      'amountMinor': minor,
      'currency': 'SEK',
    };
    await _pump(
      tester,
      RideReceiptPage(
        tripId: 'credit',
        ride: _ride('credit', DateTime(2026, 12, 24, 18)),
        source: FakeSource(
          receipt: {
            ...receiptJson('credit'),
            'paymentMethod': 'cash',
            'total': kr(20000),
            'cashPaid': kr(15000),
            'walletPaid': kr(0),
            'fareLines': [
              {'code': 'discount', 'paidBy': 'movera', 'amount': kr(-5000)},
            ],
          },
        ),
      ),
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('trip-receipt-total')))
          .data,
      ReservationFormat.money(const Money(15000, 'SEK')),
    );
  });

  testWidgets('a ride that ends while the page is open shows its receipt at '
      'once; what is read already stays', (tester) async {
    var ended = false;
    await _pump(
      tester,
      NotificationScreen(
        controller: _controller((_) async => {'items': const []}),
        readRides: (cursor) async => RideHistoryPage([
          if (cursor == null) ...[
            if (ended) _ride('new', DateTime(2026, 12, 25, 11)),
            _ride('trp_1', DateTime(2026, 12, 24, 18)),
          ] else
            _ride('old', DateTime(2026, 11, 2)),
        ], nextCursor: cursor == null ? 'more' : null),
      ),
    );
    await _choose(tester, NoticeSection.receipts);
    expect(find.text('Your receipt'), findsNWidgets(2));
    ended = true;
    // What the app does when a ride ends: it keeps the ride.
    await OnDemandRideHistoryStore.clear();
    await tester.pump();
    await tester.pump();
    expect(find.text('Your receipt'), findsNWidgets(3));
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the receipts fail: the notices stay, Retry reads them', (
    tester,
  ) async {
    var fails = true;
    await _pump(
      tester,
      _page(
        rides: (_) async =>
            fails ? throw StateError('no answer') : RideHistoryPage(_rides),
      ),
    );
    expect(_rows(tester), ['Title refund', 'Title credit']);
    expect(find.text('Couldn’t load receipts'), findsOneWidget);
    await _choose(tester, NoticeSection.messages);
    expect(_rows(tester), hasLength(3));
    expect(find.text('Couldn’t load receipts'), findsNothing);
    await _choose(tester, NoticeSection.receipts);
    fails = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(_rows(tester), hasLength(2));
    expect(find.text('Couldn’t load receipts'), findsNothing);
  });

  testWidgets('the notices fail: the receipts stay, Retry reads them', (
    tester,
  ) async {
    var fails = true;
    await _pump(
      tester,
      NotificationScreen(
        controller: _controller(
          (_) async => fails
              ? throw StateError('no answer')
              : <String, dynamic>{'items': _notices},
        ),
        readRides: (_) async => RideHistoryPage(_rides),
      ),
    );
    expect(_rows(tester), hasLength(2));
    expect(find.text('Couldn’t load notifications'), findsOneWidget);
    await _choose(tester, NoticeSection.receipts);
    expect(find.text('Couldn’t load notifications'), findsNothing);
    await _choose(tester, NoticeSection.messages);
    fails = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(_rows(tester), hasLength(3));
  });

  testWidgets('while it reads, no section says it is empty but Promotions', (
    tester,
  ) async {
    final waits = Completer<RideHistoryPage>();
    await _pump(
      tester,
      _page(notices: [], rides: (_) => waits.future),
      settle: false,
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('notices-loading')), findsOneWidget);
    await tester.ensureVisible(_chip(NoticeSection.promotions));
    await tester.pump();
    expect(find.byKey(const ValueKey('notice-empty-all')), findsNothing);
    await tester.tap(_chip(NoticeSection.promotions));
    await tester.pump();
    expect(find.text('No promotions right now'), findsOneWidget);
    waits.complete(const RideHistoryPage([]));
    await _choose(tester, NoticeSection.all);
    expect(find.byKey(const ValueKey('notice-empty-all')), findsOneWidget);
  });

  for (final (code, words) in [
    (
      'en',
      [
        "You're all caught up.",
        'No messages yet',
        'No receipts yet',
        'No promotions right now',
      ],
    ),
    (
      'sv',
      [
        'Du är helt uppdaterad.',
        'Inga meddelanden än',
        'Inga kvitton än',
        'Inga kampanjer just nu',
      ],
    ),
    (
      'fr',
      [
        'Vous êtes à jour.',
        'Pas encore de message',
        'Pas encore de reçu',
        'Pas de promotion pour le moment',
      ],
    ),
  ]) {
    testWidgets('each empty section says so, $code', (tester) async {
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      await _pump(
        tester,
        _page(notices: [], rides: (_) async => const RideHistoryPage([])),
        locale: Locale(code),
      );
      for (final (i, section) in NoticeSection.values.indexed) {
        await _choose(tester, section);
        expect(find.text(words[i]), findsOneWidget);
      }
    });

    testWidgets('320 wide with the largest text, $code: every chip can be '
        'reached and touched', (tester) async {
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      await _pump(
        tester,
        _page(),
        size: const Size(320, 568),
        text: 3.12,
        locale: Locale(code),
      );
      for (final section in NoticeSection.values.reversed) {
        await _choose(tester, section);
        expect(tester.getSize(_chip(section)).height, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('the chips: the chosen one black, the others light grey; a '
      'screen reader hears which is chosen and how many are unread', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _page());
    Color? ground(NoticeSection section) {
      final box = tester.widget<Container>(
        find
            .descendant(of: _chip(section), matching: find.byType(Container))
            .first,
      );
      return (box.decoration! as BoxDecoration).color;
    }

    expect(ground(NoticeSection.all), RiderLook.ink);
    expect(ground(NoticeSection.receipts), RiderLook.card);
    expect(
      tester.getSemantics(find.bySemanticsLabel('All')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Messages, 3 unread')),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    handle.dispose();
  });

  test('a receipt that came as a push stands under Receipts', () {
    final store = NotificationsRepository(now: _now)
      ..ingest(
        PushPayload.fromMap({
          'kind': 'receipt',
          'notificationId': 'sent',
          'deepLink': 'movera-rider://trips/trp_1/receipt',
        }, title: 'Your receipt'),
        read: false,
      );
    final rows = NoticeRows.receipts(store.all(), _rides);
    expect(rows.map((row) => row.tripId), ['trp_1', 'trp_2']);
    expect(rows.first.notice, isNotNull);
  });
}
