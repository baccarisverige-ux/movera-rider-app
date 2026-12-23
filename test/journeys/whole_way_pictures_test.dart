import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/profile/presentation/delete_account.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../large_text/large_text_audit.dart';
import '../large_text/large_text_screens.dart';
import '../fixtures/fake_maps_platform.dart';
import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';

/// 3B job 5 (ANSWERS 19:28): the rider's whole way, page by page, in sv,
/// en and fr, at 320, 390 and 430 wide, normal text: no cut, covered or
/// empty text, no overflow. With WHOLE_WAY_SHOTS set to a folder a picture of every
/// page is written (and looked at by a person); without it none is.
final String? _dir = Platform.environment['WHOLE_WAY_SHOTS'];

const _phones = <Phone>[
  (Size(320, 568), 20.0, 0.0),
  (Size(390, 844), 47.0, 34.0),
  (Size(430, 932), 59.0, 34.0),
];

/// The screens the owner designs now (search, pickup, Choose a ride): their
/// dots ("…") are written down for him, not counted here.
const _ownerScreens = {
  '0b-address',
  '1-choose-ride',
  '1b-later-booking',
  '2-confirm-pickup',
};

ProfileController _profile() =>
    ProfileController(store: ProfileRepository(storageKey: 'whole_way'));

/// The pages the main path harness does not have.
final Map<String, Open> _more = {
  '0-sign-in': (t, phone, text, l) => _plain(t, const SignIn(), phone, l),
  '0b-address': (t, phone, text, l) => _plain(
    t,
    RoutePickerPage(
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: '',
      stops: const [],
      stopsSupported: true,
      initialField: 'destination',
      capture: EarlyInputCapture(),
      here: const GeoPoint(59.33, 18.06),
      homeAddress: 'Kungsgatan 12, Stockholm',
      workAddress: null,
      recent: const ['Drottninggatan 50, Stockholm'],
      onSetFavourite: (_) async => null,
      onPickOnMap: ({required pickup, required address}) async => null,
      onFinish: (_) async => null,
    ),
    phone,
    l,
  ),
  '1b-later-booking': (t, phone, text, l) =>
      _plain(t, const ScheduleRide(), phone, l),
  '7b-receipt': (t, phone, text, l) => _plain(
    t,
    const Scaffold(
      body: SingleChildScrollView(child: RideCompletedTripDetail()),
    ),
    phone,
    l,
  ),
  '8b-support': (t, phone, text, l) => _plain(t, const SupportHome(), phone, l),
  '8c-account': (t, phone, text, l) =>
      _plain(t, AccountHomePage(controller: _profile()), phone, l),
  '8d-delete-account': (t, phone, text, l) =>
      _plain(t, const DeleteAccountPage(), phone, l),
};

Future<void> _plain(WidgetTester t, Widget page, Phone phone, String l) async {
  L10n.use(l);
  await pumpMoveraScreen(
    t,
    page,
    viewport: phone.$1,
    useAppNavigatorKey: true,
    locale: Locale(l),
  );
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  final view = t.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  final size = view.size;
  await t.runAsync(() async {
    final image = await layer.toImage(Offset.zero & size, pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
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
  tearDown(() {
    CustomGoogleMap.debugWaitForMaps = true;
    L10n.use('en');
  });

  final pages = {...largeTextScreens, ..._more};
  final names = pages.keys.toList()..sort();
  for (final name in names) {
    testWidgets('$name: whole in sv, en, fr at 320, 390, 430', (t) async {
      final faults = <String>[];
      final dots = <String>[];
      for (final language in const ['sv', 'en', 'fr']) {
        for (final phone in _phones) {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          final where = '$language ${phone.$1.width.round()}';
          Object? thrown;
          final errors = await collectFlutterErrors(() async {
            try {
              await pages[name]!(t, phone, 1.0, language);
              thrown = t.takeException();
              final screen = Offset.zero & phone.$1;
              for (final f in textFaults(t)) {
                // A text the fold of a sheet or list cuts scrolls into view:
                // not a fault.
                final atFold =
                    f.kind == 'clipped' && f.rect.bottom > screen.bottom - 2;
                if (atFold) continue;
                final ownerDots =
                    f.kind == 'dots' && _ownerScreens.contains(name);
                (ownerDots ? dots : faults).add('$where: $f');
              }
              if (_dir != null) {
                await _shot(t, '$name-$language-${phone.$1.width.round()}');
              }
            } finally {
              await leaveScreen(t);
            }
          });
          if (thrown != null) faults.add('$where threw $thrown');
          for (final e in errors) {
            faults.add('$where: ${e.split('\n').first}');
          }
        }
      }
      if (_dir != null && dots.isNotEmpty) {
        File('$_dir/dots.txt').writeAsStringSync(
          '$name\n${dots.toSet().join('\n')}\n\n',
          mode: FileMode.append,
        );
      }
      expect(faults.toSet(), isEmpty, reason: faults.toSet().join('\n'));
    });
  }
}
