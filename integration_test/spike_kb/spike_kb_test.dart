// SPIKE (never merge): keyboard accessory spike. Opens Plan your ride with
// the destination focused and the software keyboard up, then takes one shot.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';

import '../applebar/applebar_base_shots_test.dart';

const variant = String.fromEnvironment('SPIKE_KB', defaultValue: 'D');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('SPIKE_KB $variant', (t) async {
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RoutePickerPage(
            pickupAddress: 'Genetaleden 9',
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
        ),
      ),
    );
    // Keyboard animation and the accessory reload settle.
    await applebarWait(t, 5000);
    final media = MediaQuery.of(t.element(find.byType(RoutePickerPage)));
    // ignore: avoid_print
    print('SPIKE_KB_NUMBERS $variant screen ${media.size} insetBottom ${media.viewInsets.bottom}');
    await applebarMark('kb-$variant');
    // ignore: avoid_print
    print('SPIKE_KB_DONE');
  });
}
