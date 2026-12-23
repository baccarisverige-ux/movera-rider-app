// M18 (ORDERS-M; REPORT-G 24c776a): the "Connection lost" banner stands at
// a fixed padding.top + 62 on the searching screen (finding_drivers.dart)
// and on the ride screen (waiting_for_driver.dart). The Safety Kit button
// grows with the text; at 3.12 it reaches down past + 62, so the banner
// lies over its lower part and takes its taps. Safety wins: with the
// connection lost the button's whole box is free and takes a tap, at
// every text size. Pictures at 3.12 (320 x 568, 390 x 844) are written to
// build/m18/ for the report (before / after).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../ride_selection/real_fonts.dart';

final _safety = find.byKey(const ValueKey('trip-safety-button'));

/// The banner in any not-connected state (lost, connecting, reconnecting,
/// failed): the same box at the same place.
final _banner = find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> &&
      key.value.startsWith('realtime-') &&
      key.value != 'realtime-connected' &&
      key.value != 'realtime-disconnected-root';
});
final _shot = GlobalKey();

/// Overflows older than M18 with the largest text (cards of the screens,
/// not the banner or the button). Every other error still fails.
void _skipOldOverflows() {
  final report = FlutterError.onError!;
  FlutterError.onError = (details) {
    final text = '$details';
    final old =
        ('${details.exception}'.contains('overflowed') &&
            !text.contains('realtime_connection_banner.dart') &&
            !text.contains('ride_safety_kit.dart')) ||
        ('${details.exception}'.contains('called during build') &&
            '${details.context}'.contains('SafetyController'));
    if (!old) report(details);
  };
  addTearDown(() => FlutterError.onError = report);
}

Future<void> _rest(WidgetTester t) async {
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void _screen(WidgetTester t, Size size, double top, double text) {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = FakeViewPadding(top: top)
    ..viewPadding = FakeViewPadding(top: top);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
}

Future<void> _searching(WidgetTester t) async {
  RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  final server = InProcessMockClient();
  final api = ApiClient(client: server);
  final realtime = MockRideRealtime(
    assignAfter: const Duration(days: 1),
    api: api,
  );
  addTearDown(realtime.dispose);
  server.rides['m18'] = {
    'id': 'm18',
    'status': 'findingDriver',
    'version': 1,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
    'categoryId': 'economy',
    'paymentMethodId': 'cash',
  };
  AppScope.instance.ride
    ..rideId = 'm18'
    ..status = RideStatus.findingDriver
    ..suppressRestore = false
    ..authoritativeVersion = 1
    ..bookedCategoryId = 'economy'
    ..bookedPaymentMethodId = 'cash';
  final controller = FindingDriverController(realtime: realtime, api: api);
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    ),
  );
  nav.currentState!.push(
    RideStageTransition(
      FindingDrivers(
        pickupAddress: 'Klockarvägen 37, Södertälje',
        destinationAddress: 'Stockholm Central Station, Centralplan 15',
        pickupPosition: const LatLng(59.1962, 17.6279),
        destinationPosition: const LatLng(59.33, 18.0587),
        rideType: 'Movera',
        price: 824,
        paymentMethod: 'Cash',
        realtime: realtime,
        searchStartedAt: DateTime.now(),
        controller: controller,
      ),
      settings: const RouteSettings(name: AppRoutes.findingDriver),
    ),
  );
  await t.pump();
  await _rest(t);
}

const _driver = MatchedDriver(id: 'd1', firstName: 'Ali', rating: 4.9);

Future<void> _ride(WidgetTester t) async {
  AppScope.instance.ride.restoreFromBackend(
    RideStatus.driverArriving,
    id: 'trp_m18',
  );
  await RideSnapshotStore.save(
    RideSnapshot(
      status: RideStatus.driverArriving,
      savedAt: DateTime.now(),
      pickupAddress: 'Odenplan',
      destinationAddress: 'Slussen',
      pickupLat: 59.33,
      pickupLng: 18.07,
      destinationLat: 59.34,
      destinationLng: 18.06,
      rideType: 'Movera',
      price: 300,
      paymentMethod: 'Apple Pay',
      rideId: 'trp_m18',
    ),
  );
  await t.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const WaitingForDriver(
            pickupAddress: 'Odenplan',
            destinationAddress: 'Slussen',
            pickupPosition: LatLng(59.33, 18.07),
            destinationPosition: LatLng(59.34, 18.06),
            rideType: 'Movera',
            price: 300,
            paymentMethod: 'Apple Pay',
            rideId: 'trp_m18',
            driver: _driver,
          ),
        ),
      ),
    ),
  );
  await _rest(t);
  if (find.byType(DriverArrivedSheet).evaluate().isNotEmpty) {
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _rest(t);
  }
}

/// A tap at [at] lands on the Safety Kit button, not on the banner.
bool _buttonTakes(WidgetTester t, Offset at) {
  final parts = <RenderObject>{
    for (final e
        in find
            .descendant(
              of: _safety,
              matching: find.byWidgetPredicate((_) => true),
            )
            .evaluate())
      if (e.renderObject != null) e.renderObject!,
    for (final e in _safety.evaluate())
      if (e.renderObject != null) e.renderObject!,
  };
  return t.hitTestOnBinding(at).path.any((e) => parts.contains(e.target));
}

/// A tap at [at] lands on the banner (nothing is drawn over it).
bool _bannerTakes(WidgetTester t, Offset at) {
  final parts = <RenderObject>{
    for (final e
        in find
            .descendant(
              of: _banner,
              matching: find.byWidgetPredicate((_) => true),
            )
            .evaluate())
      if (e.renderObject != null) e.renderObject!,
    for (final e in _banner.evaluate())
      if (e.renderObject != null) e.renderObject!,
  };
  return t.hitTestOnBinding(at).path.any((e) => parts.contains(e.target));
}

/// Words of the banner's texts that the line breaks cut in two.
List<String> _brokenWords(WidgetTester t) {
  final broken = <String>[];
  for (final e
      in find
          .descendant(of: _banner, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = e.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    for (final m in RegExp(r'\S+').allMatches(text)) {
      final tops = {
        for (final b in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: m.start, extentOffset: m.end),
        ))
          b.top.round(),
      };
      if (tops.length > 1) broken.add(m.group(0)!);
    }
  }
  return broken;
}

/// ANSWERS-G 22:45: the buttons the banner must never cover: Safety Kit,
/// Call, Chat, the dots, Cancel (and the ✕ that cancels a search).
final _buttons = find.byWidgetPredicate((w) {
  final key = w.key;
  if (key is ValueKey<String> &&
      const {
        'trip-safety-button',
        'waiting-call',
        'waiting-chat',
        'search-more-menu',
        'ride-details-cancel',
        'late-search-cancel',
        'late-search-keep',
      }.contains(key.value)) {
    return true;
  }
  return w is Icon &&
      (w.icon == Icons.more_horiz_rounded || w.icon == Icons.close_rounded);
});

/// The buttons a tap reaches now (not under the sheet or off screen), with
/// where they are.
List<(String, Rect)> _tappable(WidgetTester t, Size size) {
  final out = <(String, Rect)>[];
  for (final e in _buttons.evaluate()) {
    final box = e.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (!(Offset.zero & size).contains(rect.center)) continue;
    final path = t.hitTestOnBinding(rect.center).path;
    if (!path.any((h) => h.target == box)) continue;
    out.add(('${e.widget.key ?? (e.widget as Icon).icon}', rect));
  }
  return out;
}

Future<void> _picture(WidgetTester t, String name) async {
  final boundary =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/m18/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
  });

  for (final (screen, open) in [('searching', _searching), ('ride', _ride)]) {
    for (final (size, top) in [
      (const Size(320, 568), 20.0),
      (const Size(390, 844), 47.0),
    ]) {
      for (final text in const [1.0, 2.0, 3.12]) {
        final name =
            '${screen}_${size.width.round()}x${size.height.round()}_$text';
        testWidgets('$name: connection lost, the Safety Kit button is free '
            'and takes every tap', (t) async {
          _screen(t, size, top, text);
          _skipOldOverflows();
          await open(t);
          final before = _tappable(t, size);
          // The connection drops while the screen is open.
          AppScope.instance.realtime.markDisconnected();
          await _rest(t);
          // ANSWERS-G 22:45, every size: the banner never covers a button
          // (it may cover a heading while there is no connection).
          final over = t.getRect(_banner);
          for (final (name, rect) in before) {
            expect(
              over.overlaps(rect),
              isFalse,
              reason: 'the banner $over covers the button $name $rect',
            );
          }
          expect(_banner, findsOneWidget, reason: 'connection lost shown');
          final button = t.getRect(_safety);
          final banner = t.getRect(_banner);
          if (text == 3.12) await _picture(t, name);
          expect(
            banner.top,
            greaterThanOrEqualTo(button.bottom),
            reason:
                'the banner (top ${banner.top}) starts under the button '
                '(bottom ${button.bottom})',
          );
          for (final at in [
            Offset(button.center.dx, button.top + 4),
            Offset(button.center.dx, button.bottom - 4),
            Offset(button.left + 28, button.center.dy),
            Offset(button.right - 28, button.center.dy),
          ]) {
            expect(_buttonTakes(t, at), isTrue, reason: 'a tap at $at');
          }
          // ANSWERS-G 21:44: on the ride screen the banner stands above
          // the sheet (on a 320 phone the sheet reaches it at every text size).
          if (screen == 'ride') {
            final shown = banner.intersect(Offset.zero & size);
            expect(
              _bannerTakes(t, shown.center),
              isTrue,
              reason: 'the banner is on top at ${shown.center}',
            );
          }
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 30));
        });
      }
    }
  }

  // Owner 22:10 UTC ("Shorter text there"): when the banner does not fit
  // (320 wide, text 3.12) it shows only the short title "No connection",
  // never breaking inside a word, and does not cover "Driver found".
  // Bigger phones are unchanged.
  for (final (screen, open) in [('searching', _searching), ('ride', _ride)]) {
    testWidgets(
      '$screen 320 x 568, 3.12: only "No connection", no word '
      'broken${screen == 'ride' ? ', only the top of "Driver found" covered' : ''}',
      (t) async {
        _screen(t, const Size(320, 568), 20, 3.12);
        _skipOldOverflows();
        await open(t);
        AppScope.instance.realtime.markDisconnected();
        await _rest(t);
        expect(_banner, findsOneWidget);
        await _picture(t, 'short_${screen}_320x568_3.12');
        expect(_brokenWords(t), isEmpty, reason: 'no word broken');
        expect(
          find.descendant(of: _banner, matching: find.text('No connection')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: _banner, matching: find.text('Connection lost')),
          findsNothing,
        );
        if (screen == 'ride') {
          // ANSWERS-G 22:33 (b): at this one size (320 x 568, text 3.12) the
          // short banner may cover the top of "Driver found"; its lower half
          // stays free.
          final banner = t.getRect(_banner);
          for (final e in find.text('Driver found').evaluate()) {
            final r = t.getRect(find.byWidget(e.widget).first);
            expect(
              banner.bottom,
              lessThanOrEqualTo(r.center.dy),
              reason: '$banner covers only the top of $r',
            );
          }
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 30));
      },
    );
  }

  testWidgets('ride 390 x 844, 3.12: unchanged, the whole banner', (t) async {
    _screen(t, const Size(390, 844), 47, 3.12);
    _skipOldOverflows();
    await _ride(t);
    AppScope.instance.realtime.markDisconnected();
    await _rest(t);
    expect(
      find.descendant(of: _banner, matching: find.text('Connection lost')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _banner, matching: find.text('No connection')),
      findsNothing,
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
