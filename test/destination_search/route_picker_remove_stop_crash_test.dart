import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';

/// Sentry MOVERA-RIDER-4 (fatal, build 1.0.0+97, iOS, 2026-12-10): an
/// ArgumentError thrown at _RoutePickerPageState._removeStop, called from
/// a stop row's remove (x) button.
///
/// The steps: Plan your ride opens with a stop already in it (the route
/// comes back with its stops, e.g. Back from Choose your ride, or Change
/// route), and the rider taps the x of the last stop without having
/// typed in or chosen a stop first. The per-stop points list was built
/// lazily, on its first read, which came inside _removeStop after the
/// stop was already taken off the stops list: it was then one short and
/// `removeAt` threw a RangeError (an ArgumentError). Removing the first of
/// two stops did not throw but dropped the wrong stop's point.
/// Two quick taps on an x (the second before the rows are built again)
/// also reached _removeStop with an old index.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> pump(WidgetTester tester, List<String> stops) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Home',
          destinationAddress: 'Work',
          stops: stops,
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          onSetFavourite: (_) async => null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> route(WidgetTester tester) => [
    for (final field in tester.widgetList<TextField>(find.byType(TextField)))
      field.controller!.text,
  ];

  final removeButtons = find.byTooltip('Remove stop');

  testWidgets('MOVERA-RIDER-4: two quick taps on the only stop\'s x remove '
      'it once, no crash', (tester) async {
    await pump(tester, const ['Shop']);
    expect(route(tester), ['Home', 'Shop', 'Work']);
    final x = tester.getCenter(removeButtons);
    // Both taps land before the next frame rebuilds the rows.
    await tester.tapAt(x);
    await tester.tapAt(x);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(route(tester), ['Home', 'Work']);
  });

  testWidgets('MOVERA-RIDER-4: two quick taps on the last of two stops '
      'remove only that one', (tester) async {
    await pump(tester, const ['Shop', 'Gym']);
    final x = tester.getCenter(removeButtons.last);
    await tester.tapAt(x);
    await tester.tapAt(x);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(route(tester), ['Home', 'Shop', 'Work']);
  });

  testWidgets('MOVERA-RIDER-4: two quick taps on the first of two stops '
      'remove only the first (the second tap must not take the next stop)', (
    tester,
  ) async {
    await pump(tester, const ['Shop', 'Gym']);
    final x = tester.getCenter(removeButtons.first);
    await tester.tapAt(x);
    await tester.tapAt(x);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(route(tester), ['Home', 'Gym', 'Work']);
  });

  testWidgets('MOVERA-RIDER-4: one tap on the only stop\'s x removes it, '
      'no crash', (tester) async {
    await pump(tester, const ['Shop']);
    await tester.tap(removeButtons);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(route(tester), ['Home', 'Work']);
  });

  testWidgets('MOVERA-RIDER-4: one tap on the last of two stops removes it, '
      'no crash', (tester) async {
    await pump(tester, const ['Shop', 'Gym']);
    await tester.tap(removeButtons.last);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(route(tester), ['Home', 'Shop', 'Work']);
  });

  testWidgets('one tap still removes the stop it is on', (tester) async {
    await pump(tester, const ['Shop', 'Gym']);
    await tester.tap(removeButtons.first);
    await tester.pumpAndSettle();
    expect(route(tester), ['Home', 'Gym', 'Work']);
  });
}
