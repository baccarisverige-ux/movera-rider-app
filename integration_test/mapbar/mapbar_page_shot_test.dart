import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';

import '../applebar/applebar_base_shots_test.dart'
    show applebarMark, applebarWait;

/// PLANRIDE-CHOOSE-MAP-BAR proof: the REAL Plan your ride page with the
/// keyboard open on the iOS 26 simulator (device detection, no test seam),
/// for the crop of the bar / keyboard join. Simulator = layout, not colour.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('MAPBAR real page join', (t) async {
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RoutePickerPage(
          pickupAddress: 'Klockarvägen 47, 151 62 Södertälje',
          destinationAddress: '',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.20, 17.63),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await applebarWait(t, 5000);
    final m = MediaQuery.of(t.element(find.byType(RoutePickerPage)));
    final bar = t.getRect(find.byKey(const ValueKey('route-picker-map-bar')));
    final layer = find.byKey(const ValueKey('route-picker-keyboard-layer'));
    // ignore: avoid_print
    print(
      'MAPBAR_NUMBERS page-join screen ${m.size.width}x${m.size.height} '
      'inset ${m.viewInsets.bottom} bar $bar layer '
      '${layer.evaluate().isEmpty ? 'none' : t.getRect(layer)}',
    );
    await applebarMark('page-join');
  });
}
