import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../harness/iphone_interceptor.dart';

/// L-KIT-DEBUG-NOTICE: the trip screen listens to the same safety controller
/// as the kit. Opening the kit read the settings while the screen was being
/// built ("setState() called during build" in a debug build).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the kit opens over a screen that listens: no notice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final safety = SafetyController(
      session: SafetyStore(
        local: PreferencesSafetyLocalDataSource(memoryOnly: true),
        remote: const UnservedSafetyRemoteDataSource(),
      ),
      emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
    );
    var open = false;
    late StateSetter set;
    // This page forces a height on the sheet, which the app never does.
    PointerInterceptorPlatform.instance = AndroidPointerInterceptor();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return Column(
                children: [
                  ListenableBuilder(
                    listenable: safety,
                    builder: (_, _) => Text('loaded ${safety.hasLoaded}'),
                  ),
                  if (open)
                    Expanded(
                      child: RideSafetyKitSheet(
                        rideId: 't1',
                        controller: safety,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
    set(() => open = true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(find.byType(RideSafetyKitSheet), findsOneWidget);
    expect(find.text('loaded true'), findsOneWidget);
  });
}
