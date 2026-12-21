import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/price_shimmer.dart';

import 'real_fonts.dart';

/// Payment screens D-4a beside the owner's pictures D15-a (dimmed map,
/// spinner), D15-b (loading line), D15-d (Confirming your ride) and
/// D15-e1 / e2 / e3 (declined Visa / Mastercard / Amex), on iPhone and
/// Android. The map is a stand-in (Google Maps does not draw in tests):
/// a plain grey surface with the pickup pin where Set pickup draws it.
const _pinY = 380.0;

class _StandInMap extends StatelessWidget {
  const _StandInMap();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE9E7E2),
    child: Stack(
      children: [
        Positioned(
          top: _pinY - 36,
          left: 0,
          right: 0,
          child: Icon(Icons.location_on, size: 40, color: Colors.black),
        ),
      ],
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  TargetPlatform platform,
  HeldBookingStage stage,
  Duration after,
  String golden,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notifier = ValueNotifier<HeldBookingStage?>(null);
    addTearDown(notifier.dispose);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Stack(
            children: [
              const Positioned.fill(child: _StandInMap()),
              Positioned.fill(
                child: SetPickupBookingOverlay(
                  stage: notifier,
                  pinY: _pinY,
                  onZoomOut: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    notifier.value = stage;
    var left = after;
    const step = Duration(milliseconds: 50);
    while (left > Duration.zero) {
      await tester.pump(step);
      left -= step;
    }
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/$golden'),
    );
    // The spinner and the line run for ever: end them before the test does.
    await tester.pumpWidget(const SizedBox());
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final (platform, device) in [
    (TargetPlatform.iOS, 'iphone'),
    (TargetPlatform.android, 'android'),
  ]) {
    testWidgets('golden D15-a: dimmed map, spinner ($device)', (tester) async {
      await _pump(
        tester,
        platform,
        const HeldConfirming(),
        const Duration(milliseconds: 600),
        'd15_a_spinner_$device.png',
      );
    });

    testWidgets('golden D15-b: loading line ($device)', (tester) async {
      await _pump(
        tester,
        platform,
        const HeldConfirming(),
        const Duration(milliseconds: 1700),
        'd15_b_line_$device.png',
      );
    });

    testWidgets('golden D15-d: Confirming your ride ($device)', (tester) async {
      await _pump(
        tester,
        platform,
        const HeldConfirming(),
        const Duration(milliseconds: 4000),
        'd15_d_confirming_$device.png',
      );
    });

    // Owner 2026-12-20: the payment starts on the Searching look.
    testWidgets('golden Searching: pay at search ($device)', (tester) async {
      await _pump(
        tester,
        platform,
        const HeldSearching(),
        const Duration(milliseconds: 1000),
        'searching_pay_$device.png',
      );
    });

    testWidgets('golden Searching: declined over Searching ($device)', (
      tester,
    ) async {
      await _pump(
        tester,
        platform,
        HeldDeclined('Visa •••• 9890', overSearching: true),
        const Duration(milliseconds: 1000),
        'searching_declined_$device.png',
      );
    });

    for (final (picture, card) in [
      ('e1', 'Visa •••• 9890'),
      ('e2', 'Mastercard •••• 5555'),
      ('e3', 'Amex •••• 1005'),
    ]) {
      testWidgets('golden D15-$picture: declined $card ($device)', (
        tester,
      ) async {
        await _pump(
          tester,
          platform,
          HeldDeclined(card),
          const Duration(milliseconds: 1000),
          'd15_${picture}_declined_$device.png',
        );
      });
    }
  }

  group('D15 video v2: the Confirming row shimmers', () {
    Future<void> sheet(WidgetTester tester, {bool reduce = false}) =>
        tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: const Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConfirmingRideSheet(),
                ),
              ),
            ),
          ),
        );

    testWidgets('it runs, and stops (no ticker) when the sheet closes', (
      tester,
    ) async {
      await sheet(tester);
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(PriceShimmer), findsNWidgets(3));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('reduce motion on: the bars stand still', (tester) async {
      await sheet(tester, reduce: true);
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(PriceShimmer), findsNWidgets(3));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
