import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/messages/presentation/chat.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/presentation/delete_account.dart';
import 'package:movera_rider/features/profile/presentation/personal_info.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/review_changes.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/reservations/presentation/scheduled_ride_terms.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/emergency_contacts_page.dart';
import 'package:movera_rider/features/safety/presentation/how_movera_protects_page.dart';
import 'package:movera_rider/features/safety/presentation/pin_verification_page.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_page.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/safety/presentation/safety_tips_page.dart';
import 'package:movera_rider/features/safety/presentation/trip_share_page.dart';
import 'package:movera_rider/features/saved_places/presentation/add_place.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 3B (ANSWERS 20:57, rider 2 and 3): every rider page that the older walk
/// (audit_fix_tap_targets_test.dart: Home, route picker, Choose a ride,
/// Menu, Account, Payments) does not have, and not one of the screens being
/// released (claude/testflight-designs-3): every tap target at least 44 x 44
/// (iOS) and every text with contrast at least 4.5 (Flutter's checks), at
/// 390 x 844 and 320 x 568, with the phone density and tap-target padding.
final String? _survey = Platform.environment['A11Y_SURVEY'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });

  final ride = SupportRide(
    id: 'rsv_l10n',
    title: 'Arlanda Express',
    when: DateTime(2026, 10, 3, 14, 5),
    price: 522,
    image: 'missing.png',
  );

  SafetyController safety() => SafetyController(
    session: SafetyStore(
      local: PreferencesSafetyLocalDataSource(memoryOnly: true),
    ),
  );

  ReservationDraft draft({double price = 522}) => ReservationDraft(
    scheduledPickupAt: DateTime(2030, 9, 23, 6, 55),
    estimatedDropoffAt: DateTime(2030, 9, 23, 7, 26),
    pickup: const ReservationPlace(
      label: 'Klockarvägen 37',
      subtitle: 'Södertälje',
    ),
    destination: const ReservationPlace(
      label: 'Arlanda Express',
      subtitle: 'Stockholm',
    ),
    categoryId: 'economy',
    categoryName: 'Movera',
    categoryImage: 'missing.png',
    price: price,
    paymentMethod: 'Cash',
    note: 'Bags · Pet',
  );

  Future<ReservationController> reservations() async {
    final c = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'rsv_l10n',
      ),
    );
    await c.create(draft());
    return c;
  }

  ProfileController profile() =>
      ProfileController(store: ProfileRepository(storageKey: 'a11y_pages'));

  final screens =
      <String, (Future<Widget> Function(), String Function(AppLocalizations))>{
        'Sign in': (() async => const SignIn(), (l) => l.close),
        'Personal info': (
          () async => PersonalInfoPage(controller: profile()),
          (l) => l.close,
        ),
        'Delete account': (
          () async => const DeleteAccountPage(),
          (l) => l.close,
        ),
        'Ride history': (() async => const RideHistory(), (l) => l.close),
        'Ride complete': (() async => const RideCompleted(), (l) => l.close),
        'Receipt': (
          () async => const Scaffold(
            body: SingleChildScrollView(child: RideCompletedTripDetail()),
          ),
          (l) => l.close,
        ),
        'Safety': (() async => const SafetyHub(), (l) => l.safetyPreferences),
        'Emergency contacts': (
          () async => EmergencyContactsPage(controller: safety()),
          (l) => l.contactsEmptyTitle,
        ),
        'PIN verification': (
          () async => PinVerificationPage(controller: safety()),
          (l) => l.pinToggle,
        ),
        'Share trip status': (
          () async => TripSharePage(controller: safety()),
          (l) => l.shareAuto,
        ),
        'RideCheck': (
          () async => RideCheckPage(controller: safety()),
          (l) => l.rcPageIntro,
        ),
        'Safety tips': (
          () async => const SafetyTipsPage(),
          (l) => l.tipWellLitTitle,
        ),
        'How Movera protects you': (
          () async => const HowMoveraProtectsPage(),
          (l) => l.protectMaskedTitle,
        ),
        'Help': (
          () async => SupportHome(loadRides: () async => [ride]),
          (l) => l.supportBrowseTopics,
        ),
        'Help articles': (
          () async => const HelpArticles(),
          (l) => l.helpAboutTitle,
        ),
        'Select an issue': (
          () async => SelectIssue(ride: ride),
          (l) => l.issueChargedTwice,
        ),
        'Support message': (
          () async => SupportChat(ride: ride),
          (l) => l.supportWelcomeRide,
        ),
        'Support cases': (
          () async => const SupportMessages(),
          (l) => l.supportCasesNotListed,
        ),
        'Saved places': (
          () async => const SavedPlaces(),
          (l) => l.spQuickTagline,
        ),
        'Add place': (() async => const AddPlace(), (l) => l.spSavePlace),
        'Chat': (() async => const Chat(), (l) => l.chatNoMessages),
        'Schedule a ride': (
          () async => const ScheduleRide(),
          (l) => l.schedWherePickup,
        ),
        'Upcoming ride': (
          () async => UpcomingReservationPage(
            reservationId: 'rsv_l10n',
            controller: await reservations(),
          ),
          (l) => l.resUpcomingRide,
        ),
        'Ride scheduled': (
          () async => RideScheduledPage(
            reservationId: 'rsv_l10n',
            controller: await reservations(),
          ),
          (l) => l.resScheduledTitle,
        ),
        'Review changes': (
          () async {
            final c = await reservations();
            return ReviewChangesPage(
              original: c.byId('rsv_l10n')!,
              draft: draft(price: 589),
              controller: c,
            );
          },
          (l) => l.resReviewChanges,
        ),
        'Scheduled ride terms': (
          () async => const ScheduledRideTermsPage(),
          (l) => l.resTermsTitle,
        ),
      };

  for (final entry in screens.entries) {
    for (final size in const [Size(390, 844), Size(320, 568)]) {
      final name =
          '${entry.key} @ ${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('$name: targets at least 44, text readable', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final screen = await tester.runAsync(entry.value.$1);
        try {
          await tester.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, __) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
                theme: moveraTheme().copyWith(
                  visualDensity: VisualDensity.standard,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
                home: screen,
              ),
            ),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (_survey != null) {
            final tap = await iOSTapTargetGuideline.evaluate(tester);
            final text = await textContrastGuideline.evaluate(tester);
            File(_survey!).writeAsStringSync(
              '## $name\nTAP ${tap.passed}: ${tap.reason ?? ''}\n'
              'CONTRAST ${text.passed}: ${text.reason ?? ''}\n\n',
              mode: FileMode.append,
            );
          } else {
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }
}
