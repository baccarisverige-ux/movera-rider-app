import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../large_text/large_text_audit.dart';
import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';

/// 3B (ANSWERS 21:59, item 5): very long names, addresses, car names and
/// amounts (10 000,00 kr) at 320 wide, in sv, en and fr: no overflow, no
/// word cut ("…"), broken in two or covered. LONG_SHOTS set to a folder
/// writes a picture of every page (none in CI).
final String? _dir = Platform.environment['LONG_SHOTS'];

const _pickup = ReservationPlace(
  label: 'Drottning Kristinas väg 114, uppgång B',
  subtitle: 'Kungliga Tekniska högskolan, Stockholm',
);
const _destination = ReservationPlace(
  label: 'Stockholm Arlanda Airport, Terminal 5, avgångshallen',
  subtitle: 'Arlanda, Sigtuna kommun',
);
const _driver = ReservationDriver(
  firstName: 'Maximiliano-Alexandros',
  rating: 4.97,
  vehicle: 'Mercedes-Benz EQS 580 4MATIC SUV',
  vehicleColor: 'Obsidiansvart metallic',
  plate: 'ABC 123',
);

/// The list cards (Ride history, Help) end a two-line summary with "…" by
/// design, the full text one tap away: their dots are written down for L
/// (LONG_SHOTS / REPORT-B), not counted.
const _listSummaries = {'ride-history', 'help'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => L10n.use('en'));

  Future<ReservationController> reservations({bool driver = true}) async {
    final c = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'rsv_long',
      ),
    );
    await c.create(
      ReservationDraft(
        scheduledPickupAt: DateTime(2030, 9, 23, 6, 55),
        estimatedDropoffAt: DateTime(2030, 9, 23, 7, 46),
        pickup: _pickup,
        destination: _destination,
        categoryId: 'economy',
        categoryName: 'Movera Comfort Plus',
        categoryImage: 'missing.png',
        price: 10000,
        paymentMethod: 'Mastercard •••• 4444',
        note: 'Bags · Pet',
      ),
    );
    if (driver) {
      await c.applyDriverAssignment('rsv_long', driver: _driver);
    }
    return c;
  }

  final ride = SupportRide(
    id: 'ondemand-trp_long',
    title: 'Stockholm Arlanda Airport, Terminal 5, avgångshallen',
    when: DateTime(2026, 12, 20, 22, 32),
    price: 10000,
    image: 'missing.png',
  );

  final pages = <String, Future<Widget> Function()>{
    'upcoming-ride': () async => UpcomingReservationPage(
      reservationId: 'rsv_long',
      controller: await reservations(),
    ),
    'ride-scheduled': () async => RideScheduledPage(
      reservationId: 'rsv_long',
      controller: await reservations(driver: false),
    ),
    'ride-history': () async => RideHistory(reservations: await reservations()),
    'help': () async => SupportHome(loadRides: () async => [ride]),
  };

  for (final entry in pages.entries) {
    testWidgets('${entry.key}: long texts whole at 320 in sv, en, fr', (
      t,
    ) async {
      final faults = <String>[];
      for (final lang in const ['sv', 'en', 'fr']) {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        L10n.use(lang);
        final page = await t.runAsync(entry.value);
        final shot = GlobalKey();
        final errors = await collectFlutterErrors(() async {
          try {
            await pumpMoveraScreen(
              t,
              RepaintBoundary(key: shot, child: page!),
              viewport: const Size(320, 568),
              useAppNavigatorKey: true,
              locale: Locale(lang),
            );
            for (var i = 0; i < 15; i++) {
              await t.pump(const Duration(milliseconds: 100));
            }
            for (final f in textFaults(t)) {
              final atFold = f.kind == 'clipped' && f.rect.bottom > 566;
              final listDots =
                  f.kind == 'dots' && _listSummaries.contains(entry.key);
              if (!atFold && !listDots) faults.add('$lang: $f');
            }
            if (_dir != null) {
              final render =
                  shot.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              await t.runAsync(() async {
                final image = await render.toImage();
                final png = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                File('$_dir/${entry.key}-$lang.png')
                  ..createSync(recursive: true)
                  ..writeAsBytesSync(png!.buffer.asUint8List());
              });
            }
          } finally {
            await t.pumpWidget(const SizedBox.shrink());
            await t.pump(const Duration(seconds: 2));
            debugDefaultTargetPlatformOverride = null;
          }
        });
        for (final e in errors) {
          faults.add('$lang: ${e.split('\n').first}');
        }
      }
      expect(faults.toSet(), isEmpty, reason: faults.toSet().join('\n'));
    });
  }
}
