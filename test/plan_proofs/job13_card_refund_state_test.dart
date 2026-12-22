import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';

/// Plan job 13, contract v0.18.245 `RiderRefund.cardRefund`: "refunded" only
/// when Stripe confirmed it (`sent`). A refund Stripe could not give back is
/// the rider's to choose (`destination: null` + choices, state `failed`):
/// the box "Refund waiting", the push and the bell all open that choice.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideRestoreCoordinator.instance.authRootShowing = false;
  });
  tearDown(() => L10n.use('en'));

  String ago(int days) =>
      DateTime.now().subtract(Duration(days: days)).toUtc().toIso8601String();

  Map<String, Object?> refund({
    String id = 'rfd_1',
    int minor = 8000,
    String? destination = 'card',
    List<String>? choices,
    Map<String, Object?>? cardRefund,
    int createdDaysAgo = 1,
  }) => {
    'refundId': id,
    'tripId': 'trp_1',
    'amount': {'amountMinor': minor, 'currency': 'SEK'},
    'reason': 'x',
    'status': 'done',
    'destination': destination,
    'payoutStatus': null,
    'createdAt': ago(createdDaysAgo),
    'choices': ?choices,
    'cardRefund': ?cardRefund,
  };

  /// What the server sends when Stripe finally could not give it back
  /// (movera-server 20f51e96, test/payments/card_refund_state.test.ts).
  Map<String, Object?> failed() => refund(
    id: 'rfd_failed',
    destination: null,
    choices: ['wallet', 'swish', 'bank'],
    cardRefund: {'state': 'failed'},
  );

  RiderRefundsRepository serving(List<Map<String, Object?>> items) =>
      RiderRefundsRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'items': items, 'nextCursor': null}),
              200,
            ),
          ),
        ),
      );

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> app(WidgetTester t, Widget home) async {
    phone(t);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> payments(WidgetTester t, List<Map<String, Object?>> items) =>
      app(
        t,
        Scaffold(
          body: WalletPaymentsTab(
            refunds: serving(items),
            controller: Harness(balance: const Money(0)).controller,
            onAddVoucher: () async => false,
          ),
        ),
      );

  final told = find.textContaining('refunded to your card');

  group('the row', () {
    testWidgets('sent: "refunded to your card"', (t) async {
      await payments(t, [
        refund(cardRefund: {'state': 'sent', 'sentAt': ago(1)}),
      ]);
      expect(told, findsOneWidget);
    });

    for (final (name, state) in <(String, Map<String, Object?>?)>[
      ('on_its_way', {'state': 'on_its_way'}),
      ('failed', {'state': 'failed'}),
      ('not_charged', {'state': 'not_charged'}),
      ('a state this app does not know', {'state': 'later_value'}),
      ('no field (an old refund, an older server)', null),
    ]) {
      testWidgets('$name: never "refunded"', (t) async {
        await payments(t, [refund(cardRefund: state)]);
        expect(told, findsNothing);
      });
    }

    testWidgets('the 14 days count from the day Stripe sent it', (t) async {
      await payments(t, [
        refund(
          createdDaysAgo: 16,
          cardRefund: {'state': 'sent', 'sentAt': ago(2)},
        ),
      ]);
      expect(told, findsOneWidget);
    });

    Map<String, Object?> sentPart(int minor) => refund(
      cardRefund: {
        'state': 'sent',
        'sentAt': ago(1),
        'amount': {'amountMinor': minor, 'currency': 'SEK'},
      },
    );

    for (final (lang, rest) in [
      ('en', 'The rest lowered what you owed for this ride.'),
      ('sv', 'Resten minskade det du var skyldig för resan.'),
      ('fr', 'Le reste a réduit ce que vous deviez pour cette course.'),
    ]) {
      testWidgets('$lang: a part lowered the debt first: the title tells what '
          'went to the card, a second grey line the rest', (t) async {
        L10n.use(lang);
        await payments(t, [sentPart(5000)]);
        expect(find.textContaining('50,00'), findsOneWidget);
        expect(find.textContaining('80,00'), findsNothing);
        expect(find.text(rest), findsOneWidget);
      });
    }

    testWidgets('the whole refund went to the card: no second line', (t) async {
      await payments(t, [sentPart(8000)]);
      expect(find.textContaining('80,00'), findsOneWidget);
      expect(find.textContaining('The rest lowered'), findsNothing);
    });

    testWidgets('three newer ones that are not sent do not push out a sent '
        'one', (t) async {
      await payments(t, [
        for (var i = 0; i < 3; i++)
          refund(id: 'rfd_way$i', cardRefund: {'state': 'on_its_way'}),
        refund(id: 'rfd_sent', cardRefund: {'state': 'sent', 'sentAt': ago(1)}),
      ]);
      expect(told, findsOneWidget);
    });
  });

  group('Stripe could not give it back', () {
    testWidgets('the box "Refund waiting" opens the choice', (t) async {
      await payments(t, [failed()]);
      expect(told, findsNothing);
      await t.tap(find.text('Refund waiting'));
      await t.pumpAndSettle();
      expect(find.byType(RefundChoicePage), findsOneWidget);
    });

    testWidgets('50 of 80 failed, 30 lowered the debt: the box offers 50, '
        'nothing is told as refunded', (t) async {
      await payments(t, [
        {
          ...failed(),
          'amount': {'amountMinor': 5000, 'currency': 'SEK'},
        },
        refund(minor: 3000, cardRefund: {'state': 'not_charged'}),
      ]);
      expect(told, findsNothing);
      expect(find.textContaining('30,00'), findsNothing);
      expect(find.textContaining('50,00'), findsOneWidget);
      await t.tap(find.text('Refund waiting'));
      await t.pumpAndSettle();
      final page = t.widget<RefundChoicePage>(find.byType(RefundChoicePage));
      expect(page.refund.amount.amountMinor, 5000);
    });

    testWidgets('chosen: the row keeps "failed" and shows nothing', (t) async {
      for (final choice in ['wallet', 'swish', 'bank']) {
        await payments(t, [
          refund(destination: choice, cardRefund: {'state': 'failed'}),
        ]);
        expect(told, findsNothing);
        expect(find.text('Refund waiting'), findsNothing);
      }
    });

    /// The server's refund notice (src/admin/trips.ts noticeRefund).
    final push = PushPayload.fromMap({
      'kind': 'refund',
      'notificationId': 'ntf_1',
      'tripId': 'trp_1',
      'title': 'Refund',
      'body': 'x',
      'deepLink': 'movera://trips/trp_1/receipt',
    });

    Future<bool> open(String trip) =>
        openRefundFromNotification(trip, repository: serving([failed()]));

    Future<void> settle(WidgetTester t) async {
      await t.runAsync(() => Future<void>.delayed(Duration(milliseconds: 50)));
      await t.pumpAndSettle();
    }

    testWidgets('a tap on the push opens the choice', (t) async {
      await app(t, const Text('HOME'));
      final service = _Push();
      final coordinator = PushCoordinator(
        push: service,
        notifications: NotificationsController(
          store: NotificationsRepository(),
        ),
        openRide: (_) async => fail('not a ride'),
        openRefund: open,
        openNotifications: () => fail('the choice must open'),
      );
      await coordinator.start();
      service.opened.add(push);
      await settle(t);
      expect(find.byType(RefundChoicePage), findsOneWidget);
      await t.runAsync(coordinator.stop);
    });

    for (final (name, fromServer) in [
      ('read from the server', true),
      ('that came as a push while the app was open', false),
    ]) {
      testWidgets('a tap on the bell row $name opens the choice', (t) async {
        final store = NotificationsRepository();
        if (fromServer) {
          store.syncServer({
            'items': [
              {
                'notificationId': 'ntf_1',
                'kind': 'refund',
                'title': 'Refund',
                'body': 'x',
                'at': ago(0),
                'read': false,
                'tripId': 'trp_1',
                'deepLink': 'movera://trips/trp_1/receipt',
              },
            ],
          });
        } else {
          store.ingest(push, read: false);
        }
        await app(
          t,
          NotificationScreen(
            controller: NotificationsController(store: store),
            openRefund: open,
            openRide: (_) async => false,
            openHistory: (_) {},
          ),
        );
        await t.tap(find.text('Refund'));
        await settle(t);
        final opened = find.byType(RefundChoicePage).evaluate().length;
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        expect(opened, 1);
      });
    }
  });
}

class _Push implements PushService {
  final opened = StreamController<PushPayload>.broadcast();

  @override
  Stream<PushPayload> get openedMessages => opened.stream;

  @override
  Stream<PushPayload> get foregroundMessages => const Stream.empty();

  @override
  Future<PushPayload?> takeInitialMessage() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
