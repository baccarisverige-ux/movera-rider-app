// MOCKUP ONLY (owner 2026-12-12, build 116: "too much text" on Finding
// your driver): the live searching sheet as it is and in two shorter
// options (A, B), 402 x 874, the app's fonts, a plain map stand-in.
// Opt-in: POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//   --update-goldens test/finding_driver/finding_sheet_mockup_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

final String? _poppins = Platform.environment['POPPINS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', '400Regular'),
    ('Poppins_500', '500Medium'),
    ('Poppins_600', '600SemiBold'),
    ('Poppins_700', '700Bold'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins_$file.ttf')))).load();
  }
  // Texts with the platform's default font (the tab bar): the app's own
  // bundled Roboto stands in for the system font a test does not have.
  for (final family in [
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    'Roboto',
  ]) {
    await (FontLoader(family)
          ..addFont(
            Future.value(bytes('assets/google_fonts/Roboto-Regular.ttf')),
          )
          ..addFont(
            Future.value(bytes('assets/google_fonts/Roboto-Medium.ttf')),
          ))
        .load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

class _MapStandIn extends CustomPainter {
  const _MapStandIn();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEEF),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    canvas
      ..drawLine(Offset(-20, h * 0.18), Offset(w + 20, h * 0.30), road)
      ..drawLine(Offset(w * 0.30, -20), Offset(w * 0.42, h), road)
      ..drawLine(Offset(-20, h * 0.46), Offset(w + 20, h * 0.40), road);
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });
  tearDown(() {
    FindingDrivers.debugSheetLook = null;
    L10n.use('en');
  });

  const rideId = 'mockup-search';
  final shot = GlobalKey();

  for (final (name, look, code, up)
      in <(String, SearchingSheetLook?, String, bool)>[
        ('before', null, 'en', false),
        ('A', SearchingSheetLook.a, 'en', false),
        ('B', SearchingSheetLook.b, 'en', false),
        // Owner 2026-12-12: same design, only less text (en, sv, fr).
        for (final code in ['en', 'sv', 'fr']) ...[
          ('before_$code', null, code, false),
          ('short_$code', SearchingSheetLook.shortText, code, false),
        ],
        // Owner 2026-12-12: "Need faster pickup", big picture cards; the
        // sheet at today's height and fully up.
        ('before_up_en', null, 'en', true),
        ('short_up_en', SearchingSheetLook.shortText, 'en', true),
      ]) {
    testWidgets('finding sheet mockup: $name', skip: _poppins == null, (
      tester,
    ) async {
      debugDisableShadows = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      FindingDrivers.debugSheetLook = look;
      L10n.use(code);
      CustomGoogleMap.debugStandIn = (_) =>
          const CustomPaint(painter: _MapStandIn(), child: SizedBox.expand());
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
      addTearDown(tester.view.reset);
      RideRestoreCoordinator.instance.showing = RestoredSurface.home;
      final server = InProcessMockClient();
      final api = ApiClient(client: server);
      final realtime = MockRideRealtime(
        assignAfter: const Duration(days: 1),
        api: api,
        // Connected, so no "Connection lost" banner in the shots.
        connection: RealtimeConnection()..markConnected(),
      );
      server.rides[rideId] = {
        'id': rideId,
        'status': 'findingDriver',
        'version': 1,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'categoryId': 'movera',
        'paymentMethodId': 'cash',
      };
      AppScope.instance.ride
        ..rideId = rideId
        ..status = RideStatus.findingDriver
        ..suppressRestore = false
        ..authoritativeVersion = 1
        ..bookedCategoryId = 'movera'
        ..bookedPaymentMethodId = 'cash';
      final controller = FindingDriverController(realtime: realtime, api: api);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        RepaintBoundary(
          key: shot,
          child: ScreenUtilInit(
            designSize: const Size(375, 812),
            minTextAdapt: true,
            splitScreenMode: true,
            builder: (_, __) => MaterialApp(
              debugShowCheckedModeBanner: false,
              navigatorKey: nav,
              home: const Scaffold(body: SizedBox.expand()),
            ),
          ),
        ),
      );
      nav.currentState!.push(
        RideStageTransition(
          FindingDrivers(
            pickupAddress: 'Klockarvägen 37, 151 62 Södertälje',
            destinationAddress: 'Stockholm Central Station, Centralplan 15',
            pickupPosition: const LatLng(59.1962, 17.6279),
            destinationPosition: const LatLng(59.33, 18.0587),
            rideType: 'Movera',
            price: 1367,
            paymentMethod: 'Cash',
            realtime: realtime,
            // The raise shows after 45 s of searching.
            searchStartedAt: DateTime.now().subtract(
              const Duration(seconds: 50),
            ),
            controller: controller,
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      if (up) {
        // Drag the sheet to its top stop (one stop per drag: small ->
        // half -> full), without scrolling the content after it.
        for (var d = 0; d < 3; d++) {
          await tester.timedDragFrom(
            const Offset(201, 640),
            const Offset(0, -700),
            const Duration(milliseconds: 300),
          );
          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
      }
      if (up) {
        // Fully up shows the sheet's top: the content scrolled back to 0.
        for (final state in tester.stateList<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('finding-sheet-card')),
            matching: find.byType(Scrollable),
          ),
        )) {
          if (state.position.axis == Axis.vertical) state.position.jumpTo(0);
        }
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
      // The banner reads the app-wide link: connected, so no
      // "Connection lost" in the shots.
      AppScope.instance.realtime.markConnected();
      await precacheShownImages(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile('goldens/finding_sheet_${name}_402x874.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      realtime.dispose();
      CustomGoogleMap.debugStandIn = null;
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }
}
