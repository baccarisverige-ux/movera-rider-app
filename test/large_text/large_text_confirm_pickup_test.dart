import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../responsive/responsive_harness.dart';
import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';
import 'large_text_screens.dart';

/// Large text, job C2 (2026-12-22): on "Confirm pickup" the "Confirm and
/// pay" button is whole and free to tap, and a new price on it keeps its
/// amount on one line, at text 1.0, 2.0 and 3.12, on 320x568, 375x667 and
/// 390x844, in English, Swedish and French. The button check is
/// `2-confirm-pickup` of large_text_main_path_test.dart (f90ec472); that
/// file's other screens belong to other jobs and are not in this branch.
Finder _key(String value) => find.byWidgetPredicate(
  (w) => w.key is ValueKey && (w.key! as ValueKey).value == value,
);

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

const _start = LatLng(59.3293, 18.0686);

/// Confirm pickup at [text], then the pin moves and the price changes, so
/// the new price shows on Confirm.
Future<void> _newPrice(
  WidgetTester t,
  Phone phone,
  double text,
  String language,
) async {
  final (size, top, bottom) = phone;
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = FakeViewPadding(top: top, bottom: bottom)
    ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
  addTearDown(t.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: SetPickupPage(
          initialPosition: _start,
          initialAddress: 'Sergels torg 1, 111 57 Stockholm',
          destinationAddress: 'Odenplan 2, 113 22 Stockholm',
          destinationPosition: const LatLng(59.3429, 18.0496),
          ride: const SetPickupRide(
            name: 'Movera',
            image: 'missing.png',
            seats: 4,
            etaMin: 5,
            tripMinutes: 12,
            pickupMinutes: 5,
          ),
          fare: const SetPickupFare(totalKr: 259),
          payment: const SetPickupPayment(
            brand: 'cash',
            name: 'Cash',
            detail: '',
          ),
          brandMark: (_) => const SizedBox(),
          onRequote: (_) async => const SetPickupFare(totalKr: 312.5),
          geocoding: _SilentGeocoder(),
        ),
      ),
    ),
  );
  await v38Frames(t, 20);
  final map = t.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
  map.onCameraMoveStarted!();
  map.onCameraMove!(
    CameraPosition(target: LatLng(_start.latitude + 0.004, 18.0686), zoom: 16),
  );
  map.onCameraIdle!();
  await t.pump();
  await t.pump();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => CustomGoogleMap.debugWaitForMaps = true);

  Future<void> check(
    WidgetTester tester,
    double text,
    Future<void> Function(Phone phone, String language) open, {
    bool price = false,
  }) async {
    final faults = <String>[];
    try {
      for (final language in const ['en', 'sv', 'fr']) {
        for (final phone in phones) {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          final where = '$language ${phone.$1.width.round()}';
          final errors = await collectFlutterErrors(() async {
            await open(phone, language);
            final confirm = _key('set-pickup-confirm');
            final fault = controlFault(tester, confirm);
            if (fault != null) faults.add('$where button: $fault');
            for (final f in faultsIn(tester, confirm)) {
              faults.add('$where button: $f');
            }
            if (price) {
              final amount = _key('set-pickup-confirm-price');
              if (amount.evaluate().isEmpty) {
                faults.add('$where: no price on Confirm');
              } else {
                final shown = tester.widget<Text>(amount).data!;
                if (!shown.contains('312,50')) {
                  faults.add('$where: price "$shown"');
                }
                final line = tester.getRect(amount);
                final box = tester.getRect(confirm);
                // Split or cut amounts are caught by [faultsIn] above.
                if (line.left < box.left - 1 || line.right > box.right + 1) {
                  faults.add('$where: price not whole $line in $box');
                }
              }
            }
          });
          for (final e in errors) {
            faults.add('$where: ${e.split('\n').first}');
          }
          await collectFlutterErrors(() => leaveScreen(tester));
          tester.takeException();
        }
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    expect(faults, isEmpty, reason: faults.join('\n'));
  }

  // At 1.0 a long address ends in "…" by design (nothing changes there).
  // Owner 2026-12-23: the ride's name is only on the look an airport keeps;
  // the new look has the street and the town.
  for (final (text, look) in [
    for (final t in textScales.where((t) => t > 1))
      for (final look in [false, true]) (t, look),
  ]) {
    testWidgets('2-confirm-pickup${look ? ', new look' : ''}: '
        '${look ? '' : 'ride name and '}pickup address reachable '
        'at text $text', (t) async {
      SetPickupPage.spotLook = look;
      addTearDown(() => SetPickupPage.spotLook = true);
      final faults = <String>[];
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final phone in phones) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${phone.$1.width.round()}';
            final errors = await collectFlutterErrors(() async {
              await largeTextScreens['2-confirm-pickup']!(
                t,
                phone,
                text,
                language,
              );
              // Session A (15:05): they may scroll, never be cut away.
              for (final shown in [
                if (!look) ...['Movera', 'Sergels torg 1, 111 57 Stockholm'],
                if (look) ...[
                  L10n.current.pickupNearPlace('Sergels torg 1'),
                  'Stockholm',
                ],
              ]) {
                final finder = find.text(shown).first;
                final seen = await swipeUntil(
                  t,
                  () =>
                      find.text(shown).evaluate().isNotEmpty &&
                      faultsIn(t, finder).isEmpty &&
                      controlFault(t, finder) == null,
                );
                if (!seen) faults.add('$where "$shown": never whole');
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
            await collectFlutterErrors(() => leaveScreen(t));
            t.takeException();
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  for (final text in textScales) {
    testWidgets('2-confirm-pickup: Confirm whole at text $text', (t) async {
      await check(
        t,
        text,
        (phone, language) =>
            largeTextScreens['2-confirm-pickup']!(t, phone, text, language),
      );
    });
    testWidgets('2-confirm-pickup: new price whole on one line at text '
        '$text', (t) async {
      await check(
        t,
        text,
        (phone, language) => _newPrice(t, phone, text, language),
        price: true,
      );
    });
  }
}
