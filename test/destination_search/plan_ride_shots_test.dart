// Plan your ride steps 3-5: screenshots of the real page vs mockup v5.
// Opt-in: `PLAN_SHOTS=<dir> POPPINS=<dir> flutter test <this>`.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

final String? _dir = Platform.environment['PLAN_SHOTS'];
final String _poppins = Platform.environment['POPPINS'] ?? '';
const _here = GeoPoint(59.3326, 18.0649);

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
    ('Roboto', 'Regular'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins-$file.ttf')))).load();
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const recents = [
    'Odenplan 1, 113 22 Stockholm',
    'Arlanda Terminal 5, 190 45 Stockholm-Arlanda',
    'Gamla stan 3, 111 29 Stockholm',
  ];
  const points = {
    'Odenplan 1, 113 22 Stockholm': GeoPoint(59.3430, 18.0496),
    'Arlanda Terminal 5, 190 45 Stockholm-Arlanda': GeoPoint(59.6498, 17.9238),
  };

  for (final (name, title, field, saved, typing) in [
    ('new-nothing-saved', null, 'destination', false, false),
    ('new-several-saved', null, 'destination', true, false),
    ('new-typing', null, 'destination', true, true),
    ('change-route', 'Change route', 'destination', true, false),
    ('adjust-pickup', 'Adjust pickup', 'pickup', true, false),
  ]) {
    for (final width in [390.0, 320.0]) {
      for (final scale in [1.0, 1.3]) {
        final file = 'step45-$name-${width.round()}-x$scale.png';
        testWidgets(file, skip: _dir == null, (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          PlaceRoadRatioStore.shared.clearMemory();
          if (saved) {
            await tester.runAsync(
              () => PlaceRoadRatioStore.shared.record(
                address: recents.first,
                from: _here,
                to: points[recents.first]!,
                roadMeters: 2100,
              ),
            );
          }
          await tester.runAsync(_fonts);
          tester.view.physicalSize = Size(width * 2, 844 * 2);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: const Locale('en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: RoutePickerPage(
                  pageTitle: title,
                  pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
                  destinationAddress: title == null ? '' : 'Slussen 1',
                  stops: const [],
                  stopsSupported: true,
                  pickupLocked: title == 'Change route',
                  initialField: field,
                  capture: EarlyInputCapture(),
                  here: _here,
                  homeAddress: saved
                      ? 'Klockarvägen 37, 151 62 Södertälje'
                      : null,
                  workAddress: saved ? 'Sveavägen 10, 111 57 Stockholm' : null,
                  savedPlaces: saved
                      ? const [
                          SavedPlaceData(
                            title: 'Gym',
                            type: 'gym',
                            address: 'Gymvägen 1',
                          ),
                          SavedPlaceData(
                            title: 'Mamma',
                            type: 'mamma',
                            address: 'Mor 2',
                          ),
                        ]
                      : const [],
                  recent: saved ? recents : const [],
                  recentPoints: saved ? points : const {},
                  onSetFavourite: (_) async => null,
                  onPickOnMap: ({required pickup, required address}) async =>
                      null,
                  onFinish: (_) async => null,
                ),
              ),
            ),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (typing) {
            await tester.enterText(
              find.byKey(const ValueKey('route-picker-field-destination')),
              'Oden',
            );
            await tester.pump(RoutePickerPage.suggestDebounce);
            for (var i = 0; i < 20; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 50)),
              );
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(tester.takeException(), isNull);
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$_dir/$file').writeAsBytesSync(png!.buffer.asUint8List());
          });
        });
      }
    }
  }
}
