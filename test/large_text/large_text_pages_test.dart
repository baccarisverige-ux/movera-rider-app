import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/messages/presentation/chat.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/profile/presentation/personal_info.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/review_changes.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/reservations/presentation/scheduled_ride_terms.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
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
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

/// Pictures for the report: `LARGE_PAGES_SHOTS=<dir> flutter test <this>`
/// writes one per page and language, with the app's real font; without it
/// nothing is written (CI).
final String? _dir = Platform.environment['LARGE_PAGES_SHOTS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final family in ['Inter', 'Roboto']) {
    final loader = FontLoader(family);
    for (final w in ['400', '500', '600', '700', '800']) {
      loader.addFont(bytes('test/fonts/inter_$w.ttf'));
    }
    await loader.load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        bytes(
          '$flutterRoot/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        ),
      ))
      .load();
}

/// 3B job 3 (ANSWERS 19:25): every rider page that is not on the main path
/// (large_text_screens.dart has those) and not a screen the owner designs
/// now (search, cancel, pickup, Choose a ride, Home), at the smallest phone
/// (320 x 568) and the largest text (3.12), in en, sv and fr: no cut word
/// (no overflow), no thrown error.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_dir != null) await _fonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => L10n.use('en'));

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
      ProfileController(store: ProfileRepository(storageKey: 'large_pages'));

  final screens =
      <String, (Future<Widget> Function(), String Function(AppLocalizations))>{
        'Menu': (() async => const RiderMenuPage(), (l) => l.menuRideHistory),
        'Account': (
          () async => AccountHomePage(controller: profile()),
          (l) => l.language,
        ),
        'Personal info': (
          () async => PersonalInfoPage(controller: profile()),
          (l) => l.accountPersonalInfo,
        ),
        'Receipt': (
          () async => const Scaffold(
            body: SingleChildScrollView(child: RideCompletedTripDetail()),
          ),
          (l) => l.tripDetails,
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

  for (final code in ['en', 'sv', 'fr']) {
    for (final entry in screens.entries) {
      final label = '${entry.key} in $code @ 320x568 text x3.12';
      testWidgets('$label: no cut word', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        L10n.use(code);
        Object? thrown;
        final screen = await tester.runAsync(entry.value.$1);
        final shot = GlobalKey();
        final errors = await collectFlutterErrors(() async {
          try {
            await pumpMoveraScreen(
              tester,
              RepaintBoundary(key: shot, child: screen!),
              viewport: const Size(320, 568),
              textScale: 3.12,
              useAppNavigatorKey: true,
              locale: Locale(code),
            );
            for (var i = 0; i < 10; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            thrown = tester.takeException();
            if (_dir != null) {
              final render =
                  shot.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final name = '${entry.key.replaceAll(' ', '-')}-$code';
              await tester.runAsync(() async {
                final image = await render.toImage();
                final png = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                File('$_dir/$name.png')
                  ..createSync(recursive: true)
                  ..writeAsBytesSync(png!.buffer.asUint8List());
              });
            }
            expect(find.byType(ErrorWidget), findsNothing);
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump(const Duration(seconds: 2));
            debugDefaultTargetPlatformOverride = null;
          }
        });
        expect(thrown, isNull, reason: '$label threw');
        expect(errors, isEmpty, reason: '$label: ${errors.join('\n')}');
      });
    }
  }
}
