// v0.18.200 (contract.json#busyCategory): screenshots of the real Choose your
// ride sheet with one busy category (V1 grey pill). Opt-in:
// `BUSY_SHOTS=<dir> POPPINS=<dir> flutter test <this>`.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';

final String? _dir = Platform.environment['BUSY_SHOTS'];
final String _poppins = Platform.environment['POPPINS'] ?? '';

class _Quotes implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) {
    final busy = rideType == 'comfort';
    return Future<RideQuote>.value(
      RideQuote(
        id: 'q-$rideType',
        rideType: rideType,
        totalMinor: 25900,
        currency: 'SEK',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        signedPayload: 'sig',
        tripSeconds: 540,
        pickupEtaSeconds: busy ? null : 60,
        availability: busy
            ? QuoteAvailability.busy
            : QuoteAvailability.available,
      ),
    );
  }
}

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
  for (final lang in ['sv', 'en']) {
    testWidgets('shot $lang', skip: _dir == null, (tester) async {
      await tester.runAsync(_fonts);
      tester.view.physicalSize = const Size(393 * 3, 1000 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final selection = RideSelectionController(quotes: _Quotes());
      addTearDown(selection.dispose);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SelectRide(
              pickupAddress: 'Stockholm Central',
              destinationAddress: 'Odenplan',
              pickupPosition: const LatLng(59.3293, 18.0686),
              destinationPosition: const LatLng(59.3429, 18.0496),
              pickupAlreadyConfirmed: true,
              selection: selection,
            ),
          ),
        ),
      );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$_dir/built-one-busy-$lang.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
      });
    });
  }
}
