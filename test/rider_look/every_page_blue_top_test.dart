// The owner's rule for every page (2026-12-24, "THE BLUE, FINAL RULE"): white,
// with the light blue only at the very top. This test opens every page of the
// app; a new page must be added here (or to [_others], with its reason).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/features/auth/presentation/start_error.dart';
import 'package:movera_rider/features/calls/domain/trip_call_session.dart';
import 'package:movera_rider/features/calls/presentation/call_screen.dart';
import 'package:movera_rider/features/content/presentation/content_gate.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/driver_arriving/presentation/driver_profile_page.dart';
import 'package:movera_rider/features/history/application/trip_details_model.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/history/presentation/trip_details_page.dart';
import 'package:movera_rider/features/history/presentation/ride_receipt_page.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/home/presentation/address_picker_layout.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_method_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/profile/presentation/account_checkup.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/features/profile/presentation/contact_change.dart';
import 'package:movera_rider/features/profile/presentation/personal_info.dart';
import 'package:movera_rider/features/profile/presentation/privacy.dart';
import 'package:movera_rider/features/profile/presentation/refer_and_earn.dart';
import 'package:movera_rider/features/profile/presentation/security.dart';
import 'package:movera_rider/features/reservations/presentation/plan_return_ride.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/ride_selection/presentation/checking_area_view.dart';
import 'package:movera_rider/features/ride_selection/presentation/not_here_view.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/saved_places/presentation/pickup_location.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_drivers_page.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../calls/in_app_call_test.dart' show FakeApi, FakeEngine;
import '../payments/add_card/add_card_fakes.dart';
import '../payments/add_card/add_card_stand_in.dart';
import '../payments/payment_screen_fakes.dart';
import '../responsive/responsive_harness.dart';
import '../trip_details/trip_details_test.dart'
    show FakeSource, receiptJson, testRide;
import 'look_harness.dart';
import 'ride_pages/booked_pages.dart';
import 'ride_pages/help_pages.dart' as help;
import 'safety/safety_look_pages.dart' show safetyPages;
import 'trips/page_pictures.dart' show frames, pushed;

const _words = {'en': 'Words'};

/// A server that does not answer.
final _api = ApiClient(
  env: const AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid'),
  client: MockClient((_) async => http.Response('', 500)),
);

RiderRefund _refund() => RiderRefund.fromWire({
  'refundId': 'rfd_1',
  'tripId': 'trp_1',
  'amount': {'amountMinor': 12550, 'currency': 'SEK'},
  'reason': '',
  'status': 'done',
  'createdAt': '2026-11-14T10:00:00Z',
  'choices': ['wallet', 'bank'],
})!;

TripDetailsModel _receipt() => TripDetailsModel(
  source: FakeSource(
    receipt: receiptJson('trip_arlanda'),
    tripJson: const {'tripId': 'trip_arlanda', 'status': 'completed'},
  ),
  tripId: 'trip_arlanda',
)..load();

/// Every page by the name of its class.
final _pages = <String, Widget Function()>{
  // Account and what is inside it.
  'RiderMenuPage': () => const RiderMenuPage(),
  'AccountHomePage': () => const AccountHomePage(),
  'PersonalInfoPage': () => const PersonalInfoPage(),
  'ContactChangePage': () =>
      ContactChangePage(kind: ContactKind.email, post: (_, _) async => {}),
  'PrivacyPage': () => const PrivacyPage(),
  'AccountLegalPage': () => const AccountLegalPage(kind: 'terms'),
  'SecurityPage': () => const SecurityPage(),
  'AccountCheckupPage': () => const AccountCheckupPage(),
  'ReferAndEarn': () => const ReferAndEarn(),
  'SavedPlaces': () => const SavedPlaces(),
  'RiderSearchPickupLocation': () => const RiderSearchPickupLocation(),
  'NotificationScreen': () => const NotificationScreen(),
  // Rides and their pages.
  'RideHistory': () => const RideHistory(),
  'TripDetailsPage': () => TripDetailsPage(
    ride: testRide(),
    source: FakeSource(
      receipt: receiptJson('trip_arlanda'),
      tripJson: const {'tripId': 'trip_arlanda', 'status': 'completed'},
    ),
  ),
  'RideReceiptPage': () => RideReceiptPage(
    tripId: 'trip_arlanda',
    ride: testRide(),
    source: FakeSource(
      receipt: receiptJson('trip_arlanda'),
      tripJson: const {'tripId': 'trip_arlanda', 'status': 'completed'},
    ),
  ),
  'TripReceiptScreen': () =>
      TripReceiptScreen(ride: testRide(), model: _receipt()),
  'RideCompleted': () => RideCompleted(
    rideId: 'trp_1',
    persistOnDemandState: false,
    showConnectionBanner: false,
    receiptLoader: (_) async => null,
  ),
  'RideScheduledPage': bookedPages['ride_scheduled']!,
  'UpcomingReservationPage': bookedPages['upcoming']!,
  'ReviewChangesPage': bookedPages['review_changes']!,
  'ScheduledRideTermsPage': bookedPages['terms']!,
  'PlanReturnRidePage': () => PlanReturnRidePage(origin: bookedRide),
  // Before and during a ride.
  'RoutePickerPage': () => RoutePickerPage(
    pickupAddress: 'Example Street 1',
    destinationAddress: '',
    stops: const [],
    stopsSupported: true,
    pickupLocked: false,
    initialField: 'destination',
    capture: EarlyInputCapture(),
    here: const GeoPoint(59.33, 18.06),
    homeAddress: null,
    workAddress: null,
    savedPlaces: const [],
    recent: const [],
    recentPoints: const {},
    onSetFavourite: (_) async => null,
    onPickOnMap: ({required pickup, required address}) async => null,
    onFinish: (_) async => null,
  ),
  'AddressPickerPage': () => AddressPickerPage(
    title: 'Home',
    onClose: () {},
    closeTooltip: 'Close',
    // The real page's list stands here (home_address_pickers.dart).
    children: const [
      Expanded(child: SingleChildScrollView(child: Text('Storgatan 1'))),
    ],
  ),
  'ScheduleRide': () => const ScheduleRide(),
  'ScheduleDateTimeSelector': () => Scaffold(
    body: ScheduleDateTimeSelector(
      body: const SizedBox(),
      onConfirm: () {},
      tripMinutes: 25,
      now: () => DateTime.utc(2026, 12, 24, 12),
    ),
  ),
  'TopRatedDriversPage': TopRatedDriversPage.new,
  'NotHereView': () => const NotHereView(),
  'CheckingAreaView': () => CheckingAreaView(zones: AppScope.instance.zones),
  'DriverProfilePage': () => const DriverProfilePage(driver: help.driver),
  'Chat': help.helpPages['chat']!,
  'TripCallScreen': () => TripCallScreen(
    name: 'Anders',
    session: TripCallSession.outgoing(
      api: FakeApi(),
      engine: FakeEngine(),
      tripId: 't1',
      side: 'rider',
    ),
  ),
  // Payment.
  'WalletAndPaymentsScreen': () => const WalletAndPaymentsScreen(),
  'WalletAndPaymentsScreen, the tab': () =>
      RiderTabScope(goHome: () {}, child: const WalletAndPaymentsScreen()),
  'PaymentScreenPage': () => PaymentScreenPage(
    controller: Harness(
      offer: const {'cash': 'available'},
      balance: const Money(0),
    ).controller,
    walletFirst: false,
    onWalletFirstChanged: (_) {},
    onAddPaymentMethod: () async => false,
    onAddVoucher: () async => false,
  ),
  'AddPaymentMethodPage': () => AddPaymentMethodPage(
    cards: SavedCardsController(store: MemorySavedCardsStore(const [])),
    openAddCard: (_) async => false,
    openLegal: (_, _) {},
    clock: () => paymentNow,
  ),
  'CardSetupPage': () => CardSetupPage(
    controller: AddFlow().controller(),
    cardInput: standInCardInput,
  ),
  'RefundChoicePage': () => RefundChoicePage(
    refund: _refund(),
    repository: RiderRefundsRepository(api: _api),
  ),
  // Safety and Help.
  'SafetyHub': () => const SafetyHub(),
  'PinVerificationPage': safetyPages['pin']!,
  'EmergencyContactsPage': safetyPages['contacts']!,
  'TripSharePage': safetyPages['share']!,
  'RideCheckPage': safetyPages['trip_check']!,
  'SafetyTipsPage': safetyPages['tips']!,
  'HowMoveraProtectsPage': safetyPages['protects']!,
  'AddPlace': help.helpPages['new_place']!,
  'DeleteAccountPage': help.helpPages['delete_account']!,
  'SupportHome': () => SupportHome(loadRides: () async => const []),
  'HowCanWeHelp': () => const HowCanWeHelp(),
  'SelectSupportRide': () => SelectSupportRide(loadRides: () async => const []),
  'SelectIssue': help.helpPages['select_issue']!,
  'HelpArticles': help.helpPages['help_articles']!,
  'HelpArticle': () => const HelpArticle(title: 'A', body: 'B'),
  'HelpArticle, _LookArticle': () =>
      const HelpArticle(title: 'A', body: 'B', sticker: RiderSticker.leaf),
  'SupportMessages': help.helpPages['support_messages']!,
  'SupportChat': help.helpPages['help_message']!,
  'SupportTicketThread': () => SupportTicketThread(
    ticketId: 'tkt_1',
    repository: SupportTicketRepository(api: _api),
  ),
  'RideHelpScreen': () => RideHelpScreen(
    ride: testRide(),
    topics: () async => ['payment'],
    send:
        ({tripId, required category, required subject, required text}) async {},
  ),
  // The start of the app.
  'TermsAcceptScreen': () => TermsAcceptScreen(
    item: const ContentItem(
      slot: 'terms',
      version: 2,
      title: 'Terms',
      text: _words,
    ),
    onAccept: () async => true,
    onCallSos: () {},
  ),
  'LegalAcceptScreen': () => LegalAcceptScreen(
    texts: const LegalTexts(
      country: 'SE',
      version: 2,
      reaccept: true,
      terms: LegalDocument(title: _words, text: _words),
      privacy: LegalDocument(title: _words, text: _words),
    ),
    onAccept: () async => true,
    onCallSos: () {},
  ),
  'UpdateRequiredScreen': () =>
      UpdateRequiredScreen(onOpenStore: () {}, onCallSos: () {}),
  'AccountStatusScreen': () => AccountStatusScreen(
    moderation: RiderModeration.fromJson(const {'level': 'banned'}),
    onContactSupport: () {},
    onSignOut: () {},
  ),
  'BiometricChoiceScreen': () =>
      const BiometricChoiceScreen(method: BiometricMethod.faceId),
  'StartError': () => StartError(onRetry: () {}, onSignedOut: () {}),
  'DeferredScreen': () => DeferredScreen(
    load: () async => throw StateError('offline'),
    builder: (_) => const SizedBox(),
  ),
};

/// The frames the pages are built on, and what is no page with a white top.
const _others = <String, String>{
  'BookedPage': 'frame',
  'TripPageFrame': 'frame',
  'AccountCheckFrame': 'frame',
  'SafetyLookScaffold': 'frame',
  '_RideHelpPage': 'frame',
  '_LookArticle': 'HelpArticle with a drawing',
  '_BiometricPage': 'frame',
  'ConfirmingRideSheet': 'sheet',
  'WalletAgreementSheet': 'sheet',
  'DeclinedSheet': 'sheet',
  'BiometricUnlockGate':
      'opened in test/auth/sign_in_rider_look_pictures_test.dart, top too',
  'AuthScaffold': 'the login: the approved white city',
  'SignIn': 'the login',
  'PhoneVerification': 'the login',
  'AddPhoneNumber': 'the login',
  'RiderNameScreen': 'the login',
  'Home': 'map',
  'SelectRide': 'map',
  'SetPickupPage': 'map',
  'ConfirmPickupSpot': 'map',
  'AirportTerminalPage': 'map',
  'FindingDrivers': 'map',
  'WaitingForDriver': 'map',
  'WalletHome': 'inside WalletAndPaymentsScreen',
  'WalletScreen': 'inside WalletAndPaymentsScreen',
  'OldPaymentsTab': 'not opened anywhere',
  'PayWithPage': 'not opened anywhere',
  'AccountScaffold': 'not opened anywhere',
  'SafetyScaffold': 'not opened anywhere',
  '_SupportScaffold': 'not opened anywhere',
  'SupportChatPage': 'frame',
  'SupportStory': 'inside SupportChat and RideHelpScreen',
};

/// The classes in lib/features that draw a whole page.
Set<String> _pagesInTheCode() {
  final draws = RegExp(
    r'\b(Scaffold|RiderPageFrame|RiderFixedTopPage|RiderInsidePage|RiderBlueTop'
    r'|SupportChatPage|SupportStory'
    r'|TripPageFrame|AccountCheckFrame|AuthScaffold|_RideHelpPage|BookedPage'
    r'|SafetyLookScaffold|_BiometricPage)\('
    // A page without a frame: the whole screen in one Material.
    r'|return (Material)\([^;]{0,160}SafeArea\(',
  );
  final head = RegExp(r'^(?:abstract |final )*(?:class|extension) (\w+)[^{]*');
  final found = <String>{};
  for (final file in Directory('lib/features').listSync(recursive: true)) {
    if (file is! File || !file.path.endsWith('.dart')) continue;
    final code = file.readAsStringSync().replaceAll(RegExp('//.*'), '');
    for (final part in code.split(RegExp(r'\n(?=\S)'))) {
      final name = head.firstMatch(part);
      if (name == null) continue;
      final body = part.substring(name.end);
      if (!draws.allMatches(body).any((m) => m.group(1) != name.group(1))) {
        continue;
      }
      final page = RegExp(r'extends State<(\w+)>').firstMatch(name[0]!);
      final on = RegExp(r' on _(\w+)State').firstMatch(name[0]!);
      found.add(page?.group(1) ?? on?.group(1) ?? name.group(1)!);
    }
  }
  return found;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    WidgetsApp.debugAllowBannerOverride = false;
  });
  tearDownAll(() => WidgetsApp.debugAllowBannerOverride = true);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DemoFeatures.debugOverride = false;
    await bookRide();
  });
  tearDown(() => DemoFeatures.debugOverride = null);

  test('every page of the app is opened here', () {
    final code = _pagesInTheCode();
    expect(code.length, greaterThan(60));
    final known = {
      for (final name in _pages.keys) ...name.split(', '),
      ..._others.keys,
    };
    expect(code.difference(known), isEmpty);
  });

  for (final MapEntry(key: name, value: build) in _pages.entries) {
    // The menu's top is the owner's banner (APPROVED-menu-page-2), read by
    // menu_fixed_search_test.
    if (name == 'RiderMenuPage') continue;
    testWidgets('$name: light blue at the very top, white under it', (
      tester,
    ) async {
      const inset = 59.0;
      tester.view.padding = tester.view.viewPadding = const FakeViewPadding(
        top: inset,
        bottom: 34,
      );
      addTearDown(tester.view.reset);
      await pumpMoveraScreen(
        tester,
        pushed(build),
        viewport: const Size(402, 874),
        locale: const Locale('en'),
      );
      await frames(tester);
      expect(tester.takeException(), isNull);
      final at = await paintedPixels(tester);
      final fixed = find.byType(RiderFixedTopPage).evaluate().isNotEmpty;
      // Account is plain white (owner 2026-12-27, APPROVED-account).
      final RiderSky sky = name == 'AccountHomePage'
          ? const RiderSky.white(inset)
          : fixed
          ? const RiderSky.fixed(inset + RiderFixedTopPage.height)
          : name == 'RiderMenuPage'
          ? RiderSky.menuPage
          // Plain white (owner 2026-12-27, APPROVED-wallet-payments).
          : const {
              'WalletAndPaymentsScreen, the tab',
              'RideHistory',
              // The calm top (owner 2027-01-02).
              'WalletAndPaymentsScreen',
              'PaymentScreenPage',
              'CardSetupPage',
            }.contains(name)
          ? const RiderSky.white(inset)
          : RiderSky.top(inset);
      // chat-2 (owner 2026-12-25): the blue behind the clock only, then the
      // white top bar.
      final chat = find.byType(SupportChatPage).evaluate().isNotEmpty;
      final end = sky.height * (sky.stops?.last ?? 1);
      for (final x in [2.0, 399.0]) {
        for (final y in [0.0, 20.0, 50.0, 70.0]) {
          final want = chat
              ? (y < inset ? RiderLook.sky : Colors.white)
              : Color.lerp(
                  sky.colors.first,
                  sky.colors.last,
                  ((y + .5 - sky.full) / (end - sky.full)).clamp(0.0, 1.0),
                )!;
          expect(at(x, y), isPaint(want), reason: '$x x $y');
        }
        if (name == 'RiderMenuPage') continue;
        // Under the top (and the shadow of a fixed one): white.
        // The grey chips of the Notification page stand right under it.
        final under = name == 'NotificationScreen' ? 176.0 : 160.0;
        expect(
          at(x, fixed || chat ? under : 130),
          Colors.white,
          reason: 'under it',
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 2));
    });
  }

  // Owner 2026-12-25: at the end of every page a further pull up answers with
  // the ring and the spring, also where the page does not fill the screen.
  for (final MapEntry(key: name, value: build) in _pages.entries) {
    testWidgets('$name: pull up at the end', (tester) async {
      tester.view.padding = tester.view.viewPadding = const FakeViewPadding(
        top: 59,
        bottom: 34,
      );
      addTearDown(tester.view.reset);
      await pumpMoveraScreen(
        tester,
        pushed(
          () => ScrollConfiguration(
            behavior: const MoveraScrollBehavior(),
            child: build(),
          ),
        ),
        viewport: const Size(402, 874),
        locale: const Locale('en'),
      );
      await frames(tester);
      final ends = find.byType(PullEnd).evaluate().toList();
      expect(ends, isNotEmpty);
      for (final end in ends) {
        final position = (end.widget as PullEnd).scrollable.position;
        // A list built row by row knows its end only when it is there.
        while (position.pixels < position.maxScrollExtent) {
          position.jumpTo(position.maxScrollExtent);
          await tester.pump();
        }
      }
      await frames(tester);
      final box = ends.first.renderObject! as RenderBox;
      final place = box.localToGlobal(Offset.zero) & box.size;
      final finger = await tester.startGesture(
        Offset(place.center.dx, place.top + place.height * .7),
      );
      for (var i = 0; i < 16; i++) {
        await finger.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final looks = tester.allRenderObjects.whereType<RenderPullEnd>();
      expect(looks.where((r) => r.look.pull > 60), hasLength(1));
      await finger.up();
      await tester.pump();
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(looks.where((r) => r.look.pull != 0), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
