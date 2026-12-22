import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

/// Plan job 8 (B19): the lookup failed, the rider left Plan your ride, and
/// the message bar (it belongs to the app, not to the page) is still there.
/// "Try again" then runs `_finish` on a page that is gone.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<int Function()> openAndFail(WidgetTester tester) async {
    var calls = 0;
    await pumpMoveraScreen(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => RoutePickerPage(
                    pickupAddress: 'Pickup 1',
                    destinationAddress: '',
                    stops: const [],
                    stopsSupported: true,
                    initialField: 'destination',
                    capture: EarlyInputCapture(),
                    here: const GeoPoint(59.33, 18.06),
                    homeAddress: null,
                    workAddress: null,
                    recent: const ['Drottninggatan 50, Stockholm'],
                    onSetFavourite: (_) async => null,
                    onPickOnMap: ({required pickup, required address}) async =>
                        null,
                    onFinish: (_) async {
                      calls++;
                      throw TimeoutException('lookup timed out');
                    },
                  ),
                ),
              ),
              child: const Text('open picker'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('open picker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(
      find.textContaining('Drottninggatan', findRichText: true).first,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(calls, 1);
    expect(find.text('Try again'), findsOneWidget);
    return () => calls;
  }

  testWidgets('control: Try again on the open page asks again', (tester) async {
    final calls = await openAndFail(tester);
    await tester.tap(find.text('Try again'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(calls(), 2);
  });

  testWidgets('Try again after leaving the page does not crash', (
    tester,
  ) async {
    final calls = await openAndFail(tester);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RoutePickerPage), findsNothing);
    final again = find.text('Try again');
    expect(again, findsOneWidget, reason: 'set-up: the bar outlives the page');
    await tester.tap(again);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(calls(), 1, reason: 'a page that is gone asks for nothing');
  });
}
