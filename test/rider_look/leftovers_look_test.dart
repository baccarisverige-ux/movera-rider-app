import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/features/ride_selection/presentation/checking_area_view.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/destination_search/presentation/address_suggestion_list.dart';
import 'package:movera_rider/features/destination_search/domain/place_suggestion.dart';
import 'package:movera_rider/core/config/rider_zones_controller.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/location_access_notice.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/calls/presentation/call_window_gate.dart';
import 'package:movera_rider/features/content/presentation/content_banners.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/reservations/domain/scheduled_ride_rules.dart';
import 'package:movera_rider/features/reservations/presentation/card_renewal_note.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_booked_popup.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_edit_sheets.dart';
import 'package:movera_rider/features/ride_complete/presentation/driver_info.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/ride_selection/presentation/not_here_view.dart';
import 'package:movera_rider/features/saved_places/presentation/pickup_location.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_contact_lines.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/shared/design_system/movera_confirm_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_loader.dart';
import 'package:movera_rider/shared/widgets/push_permission_primer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'look_page.dart';

class _Found extends AddressSuggester {
  @override
  String get query => 'Example';
  @override
  List<PlaceSuggestion> get results => const [
    PlaceSuggestion(title: 'Example Street 1', subtitle: 'Town'),
    PlaceSuggestion(title: 'Example Street 12', subtitle: 'Town'),
  ];
}

class _NoZones extends RiderZonesController {
  @override
  bool get failed => true;
}

/// The states no picture showed before: notices, empty and error cards,
/// boxes and small sheets (owner 2026-12-25, after TestFlight 165: "Why this
/// doesn't follow new design").
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  PushPermissionGate gate() =>
      PushPermissionGate(push: AppScope.instance.push, enabled: true);

  Widget column(List<Widget> parts) => MoveraScreenUtilInit(
    builder: (_, _) => Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final part in parts)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: part,
                ),
            ],
          ),
        ),
      ),
    ),
  );

  /// A page that opens [open] over itself.
  Widget opens(void Function(BuildContext context) open) => Builder(
    builder: (context) => Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: TextButton(
          key: const ValueKey('open'),
          onPressed: () => open(context),
          child: const Text('.'),
        ),
      ),
    ),
  );

  final refunds = RiderRefundsRepository(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.movera.invalid',
      ),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'items': [
              for (final (id, to) in [('rfd_1', null), ('rfd_2', 'card')])
                {
                  'refundId': id,
                  'tripId': 'trp_1',
                  'amount': {'amountMinor': 9900, 'currency': 'SEK'},
                  'reason': 'Driver took a long way',
                  'status': 'done',
                  'destination': to,
                  'payoutStatus': null,
                  'createdAt': '2026-12-15T10:00:00Z',
                  if (to == null) 'choices': ['wallet', 'bank'],
                },
            ],
            'nextCursor': null,
          }),
          200,
        ),
      ),
    ),
  );

  ReservationCancelTerms terms({required bool free}) => ReservationCancelTerms(
    at: free ? DateTime(2027, 1, 4, 8) : DateTime(2027, 1, 4, 11, 30),
    freeUntil: DateTime(2027, 1, 4, 11),
    window: const Duration(hours: 1),
    lateFee: const Money(5000, 'SEK'),
    fee: free ? null : const Money(5000, 'SEK'),
  );

  final pages = <String, (Widget Function(), bool)>{
    'notices': (
      () => column([
        LocationAccessNotice(
          issue: LocationAccessIssue.deniedForever,
          onRetry: () {},
          onDismiss: () {},
        ),
        LocationAccessNotice(
          issue: LocationAccessIssue.approximate,
          onPrecise: () {},
          onDismiss: () {},
        ),
        PushStatusBanner(gate: gate()),
        const ContentBanner(
          wide: true,
          item: ContentItem(
            slot: 'rider-banner-1',
            version: 1,
            title: 'News from Movera',
            text: {'en': 'A line from the Content page of the admin.'},
          ),
        ),
        ModerationWarningBanner(
          moderation: const RiderModeration(
            level: ModerationLevel.warning,
            reason: 'Late cancellations',
          ),
          onClose: () {},
        ),
        RefundsWaitingCard(repository: refunds),
      ]),
      false,
    ),
    'ride_notes': (
      () => column([
        ReservationCancelTermsNote(terms: terms(free: true)),
        ReservationCancelTermsNote(terms: terms(free: false)),
        CardRenewalNote(
          renewal: CardRenewal(
            state: CardRenewal.refused,
            // A Monday 4 January that is never today or tomorrow (the note
            // reads the real clock): the picture says "Mon, 4 Jan, 11:00"
            // on every day the tests run.
            payInCarAt: DateTime(2021, 1, 4, 11),
          ),
          onChange: () {},
        ),
        const CallDriverAfterTrip(rideId: 'trp_1'),
        SupportRating(
          stars: 4,
          onStars: (_) {},
          comment: TextEditingController(),
          sending: false,
          onSend: () {},
        ),
        const SupportContactLines(
          fallback: SupportContact(email: 'help@movera.example'),
        ),
      ]),
      false,
    ),
    'empty_cards': (
      () => column(const [
        RideCompletedDriverInfo(),
        RideCompletedTripDetail(),
        MoveraLoader(),
      ]),
      false,
    ),
    'suggestions': (
      () => column([
        AddressSuggestionList(
          suggester: _Found(),
          onPick: (_) {},
          style: AddressSuggestionStyle.plain,
          onUseCurrentLocation: () {},
          currentLocationLabel: 'My location',
        ),
        const SizedBox(height: 24),
        AddressSuggestionList(suggester: _Found(), onPick: (_) {}),
        const SizedBox(height: 24),
        const Row(
          spacing: 12,
          children: [
            ReservationPaymentMark(method: 'Pay in car', brand: 'cash'),
            ReservationPaymentMark(method: 'Card', brand: 'card:pm_1'),
            ReservationPaymentMark(method: 'Google Pay', brand: 'google_pay'),
          ],
        ),
      ]),
      false,
    ),
    'area_failed': (() => CheckingAreaView(zones: _NoZones()), false),
    'not_here': (() => const NotHereView(), false),
    'address_search': (
      () => MoveraScreenUtilInit(
        builder: (_, _) => const RiderSearchPickupLocation(),
      ),
      false,
    ),
    'help_no_rides': (
      () => SupportHome(loadRides: () async => const []),
      false,
    ),
    'help_rides_failed': (
      () => SupportHome(loadRides: () async => throw StateError('offline')),
      false,
    ),
    'push_primer': (
      () => opens((c) => maybeShowPushPrimer(c, gate: gate())),
      true,
    ),
    'confirm': (
      () => opens(
        (c) => confirmMoveraAction(
          c,
          title: 'Remove Gym?',
          message: 'Example Street 1, Town',
          confirmLabel: 'Remove',
        ),
      ),
      true,
    ),
    'box': (
      () => opens(
        (c) => showDialog<void>(
          context: c,
          builder: (_) => AlertDialog(
            title: const Text('Leave without sending?'),
            content: const Text('Your rating and tip are not sent.'),
            actions: [
              TextButton(onPressed: () {}, child: const Text('Stay')),
              TextButton(onPressed: () {}, child: const Text('Leave')),
            ],
          ),
        ),
      ),
      true,
    ),
    'vouchers': (() => opens(showVoucherUnavailableSheet), true),
  };

  for (final c in lookCases.where((c) => c.name == 'en' || c.name == '320')) {
    for (final MapEntry(key: name, value: (page, tap)) in pages.entries) {
      testWidgets('$name, ${c.name}', (tester) async {
        CallDriverAfterTrip.readTrip = (_) async => {
          'tripId': 'trp_1',
          'status': 'completed',
          'callOpenUntil': DateTime.now()
              .add(const Duration(minutes: 30))
              .toUtc()
              .toIso8601String(),
        };
        await pumpLook(tester, c, page());
        if (tap) {
          await tester.tap(find.byKey(const ValueKey('open')));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(lookShot),
          matchesGoldenFile('goldens/left_${name}_${c.name}.png'),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      });
    }

    testWidgets('booked, ${c.name}', (tester) async {
      await pumpLook(
        tester,
        c,
        const Scaffold(
          backgroundColor: Color(0xFF8A8C90),
          body: ReservationBookedPopup(),
        ),
      );
      await expectLater(
        find.byKey(lookShot),
        matchesGoldenFile('goldens/left_booked_${c.name}.png'),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });
  }
}
