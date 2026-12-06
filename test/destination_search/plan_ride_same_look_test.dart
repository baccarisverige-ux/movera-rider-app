// #759 round 2 (Fable plan 2026-12-06, owner A "Same chips on all 3"):
// (b) the chips row starts at the route box's left edge (14 pt), never
// centred; (a) Plan your ride, Change route and Adjust pickup show the same
// chips row; a chip fills the ACTIVE field; an unsaved Home/Work only
// where its tap works (onSetFavourite); no saved-place list rows.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = 'Klockarvägen 37, 151 62 Södertälje';
const _work = 'Sveavägen 10, 111 57 Stockholm';
const _gym = SavedPlaceData(title: 'Gym', type: 'gym', address: 'Gymvägen 1');

Finder _key(String k) => find.byKey(ValueKey(k));

enum _Screen { plan, changeRoute, adjustPickup }

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<List<RoutePickerSelection>> pump(
    WidgetTester tester,
    _Screen screen, {
    String? home,
    String? work,
    List<SavedPlaceData> places = const [],
    List<String> stops = const [],
    double width = 390,
  }) async {
    final finished = <RoutePickerSelection>[];
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = Size(width * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RoutePickerPage(
          pageTitle: switch (screen) {
            _Screen.plan => null,
            _Screen.changeRoute => 'Change route',
            _Screen.adjustPickup => 'Adjust pickup',
          },
          pickupAddress: 'Sergels torg 1',
          destinationAddress: screen == _Screen.plan ? '' : 'Slussen 1',
          stops: stops,
          stopsSupported: true,
          initialField: screen == _Screen.adjustPickup
              ? 'pickup'
              : 'destination',
          finishLabel: screen == _Screen.plan ? null : 'Done',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: home,
          workAddress: work,
          savedPlaces: places,
          recent: const [],
          // Only the new booking can set an address (rider-u40).
          onSetFavourite: screen == _Screen.plan ? (_) async => null : null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (s) async {
            finished.add(s);
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return finished;
  }

  group('(b) left-aligned chips', () {
    for (final width in [390.0, 320.0]) {
      for (final saved in [false, true]) {
        testWidgets('${width.round()} pt, ${saved ? 'several' : 'nothing'} '
            'saved: Home starts at the box edge (14 pt)', (tester) async {
          await pump(
            tester,
            _Screen.plan,
            width: width,
            home: saved ? _home : null,
            work: saved ? _work : null,
            places: saved ? const [_gym] : const [],
          );
          final box = tester.getTopLeft(_key('route-picker-box')).dx;
          expect(box, 14);
          expect(tester.getTopLeft(_key('route-picker-chip-home')).dx, box);
          expect(tester.getSize(_key('route-picker-chips')).width, width);
        });
      }
    }

    testWidgets('8 places still scroll sideways', (tester) async {
      await pump(
        tester,
        _Screen.plan,
        places: [
          for (var i = 0; i < 8; i++)
            SavedPlaceData(title: 'P$i', type: 'p$i', address: 'Väg $i'),
        ],
      );
      final before = tester.getTopLeft(_key('route-picker-chip-home')).dx;
      await tester.drag(_key('route-picker-chips'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(_key('route-picker-chip-home')).dx,
        lessThan(before),
      );
    });
  });

  group('(a) same look on all 3 screens', () {
    for (final screen in [_Screen.changeRoute, _Screen.adjustPickup]) {
      testWidgets('${screen.name}: saved places are chips, no list rows', (
        tester,
      ) async {
        await pump(tester, screen, home: _home, work: _work, places: [_gym]);
        expect(_key('route-picker-chips'), findsOneWidget);
        expect(_key('route-picker-chip-home'), findsOneWidget);
        expect(_key('route-picker-chip-work'), findsOneWidget);
        expect(_key('route-picker-chip-place-0'), findsOneWidget);
        expect(_key('route-picker-saved-home'), findsNothing);
        expect(_key('route-picker-saved-work'), findsNothing);
        expect(find.text('Gymvägen 1'), findsNothing);
      });

      testWidgets('${screen.name}: no dead chip (unsaved Work hidden)', (
        tester,
      ) async {
        await pump(tester, screen, home: _home);
        expect(_key('route-picker-chip-home'), findsOneWidget);
        expect(_key('route-picker-chip-work'), findsNothing);
      });

      testWidgets('${screen.name}: nothing saved = no chips row, no gap', (
        tester,
      ) async {
        await pump(tester, screen);
        expect(_key('route-picker-chips'), findsNothing);
        expect(_key('route-picker-chips-gap'), findsNothing);
      });
    }

    testWidgets('plan: unsaved Home and Work still show (tap sets them)', (
      tester,
    ) async {
      await pump(tester, _Screen.plan);
      expect(_key('route-picker-chip-home'), findsOneWidget);
      expect(_key('route-picker-chip-work'), findsOneWidget);
      expect(_key('route-picker-saved-home'), findsNothing);
    });

    testWidgets('adjust pickup: a chip fills the pickup', (tester) async {
      final done = await pump(tester, _Screen.adjustPickup, home: _home);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(done.single.pickup, _home);
      expect(done.single.destination, 'Slussen 1');
    });

    testWidgets('change route: a chip fills the drop-off', (tester) async {
      final done = await pump(tester, _Screen.changeRoute, home: _home);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(done.single.destination, _home);
      expect(done.single.pickup, 'Sergels torg 1');
    });

    testWidgets('change route: a chip fills the active stop', (tester) async {
      final done = await pump(
        tester,
        _Screen.changeRoute,
        home: _home,
        stops: const [''],
      );
      await tester.tap(_key('route-picker-field-stop-0'));
      await tester.pumpAndSettle();
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(done, isEmpty);
      expect(
        tester
            .widget<TextField>(_key('route-picker-field-stop-0'))
            .controller!
            .text,
        isNotEmpty,
      );
      expect(
        tester
            .widget<TextField>(_key('route-picker-field-destination'))
            .controller!
            .text,
        'Slussen 1',
      );
    });
  });
}
