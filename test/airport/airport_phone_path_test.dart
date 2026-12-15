// Bug 1, still on the phone (owner, 2026-12-15): "On search screen, I
// tapped Arlanda Airport and the same thing. It goes directly to the
// category screen." The phone path, not the demo:
// - the owner had tapped Arlanda before, so "Arlanda Airport (ARN),
//   Stockholm-Arlanda, Sverige" is a Recent. Typing "Arlanda" shows it as a
//   typed Recent row, _sameAsRecent HIDES the same Google row, and the
//   Recent row went straight to _choose (no airport check);
// - the airport list loads once after the first frame; a failed first read
//   (a 401, the sleeping test server) left the page with no airports.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/location/place_search.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/destination_search/application/destination_search_controller.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The TEST server's rows for "Arlanda" (2026-12-14): no coordinates.
const _serverRows = [
  PlaceSuggestion(
    title: 'Arlanda Airport (ARN)',
    subtitle: 'Stockholm-Arlanda, Sverige',
    placeId: 'ChIJ_YMtw2OdX0YRM1xOfqKV-FI',
  ),
  PlaceSuggestion(
    title: 'Arlanda Express',
    subtitle: 'Vasaplan, Stockholm, Sverige',
  ),
  PlaceSuggestion(title: 'Arlanda', subtitle: 'Sverige'),
];

const _recent = 'Arlanda Airport (ARN), Stockholm-Arlanda, Sverige';

class _ServerSearch extends DestinationSearchController {
  _ServerSearch() : super(PlaceSearchService());
  @override
  Future<void> suggest(
    String query, {
    GeoPoint? near,
    required void Function(String query, List<PlaceSuggestion> results) onReady,
    void Function(String query)? onFailed,
  }) async => onReady(query, _serverRows);
}

/// `GET /api/v1/rider/airports` that answers 401 [failFirst] times (no
/// session yet / token refresh), then the fixture.
AirportRepository _airports({int failFirst = 0, List<String>? calls}) {
  final fx =
      jsonDecode(
            File('contracts/fixtures/airport_pickup.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final all = (fx['airports'] as List).cast<Map<String, dynamic>>();
  var failures = failFirst;
  return AirportRepository(
    get: (path) async {
      calls?.add(path);
      if (path == AirportRepository.path && failures-- > 0) {
        throw const ApiError(
          code: 'no_session',
          message: 'Not signed in',
          statusCode: 401,
        );
      }
      if (path == AirportRepository.path) {
        return {
          'items': [
            for (final a in all) {...a}..remove('points'),
          ],
        };
      }
      return all.firstWhere((a) => path.endsWith(a['airportId'] as String));
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> open(
    WidgetTester tester,
    AirportRepository airports, {
    List<String> recent = const [_recent],
  }) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Sveavägen 1, Stockholm',
          destinationAddress: '',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: recent,
          airports: airports,
          destinationSearch: _ServerSearch(),
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> typeArlanda(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const ValueKey('route-picker-field-destination')),
      'Arlanda',
    );
    await tester.pump(RoutePickerPage.suggestDebounce);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder row) async {
    await tester.tap(row);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a Recent "Arlanda Airport (ARN)" while typing hides the '
      'Google row and must open the airport screen', (tester) async {
    await open(tester, _airports());
    await typeArlanda(tester);
    // One Arlanda Airport row only: the Recent (the Google one is hidden).
    expect(
      find.textContaining('Arlanda Airport (ARN)', findRichText: true),
      findsOne,
    );
    expect(find.byKey(const ValueKey('route-picker-airport-plane')), findsOne);
    await tapAndSettle(
      tester,
      find.textContaining('Arlanda Airport (ARN)', findRichText: true),
    );
    expect(find.byType(AirportTerminalPage), findsOneWidget);
  });

  testWidgets('the Recent row before typing opens the airport screen', (
    tester,
  ) async {
    await open(tester, _airports());
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('route-picker-recent-0')),
    );
    expect(find.byType(AirportTerminalPage), findsOneWidget);
  });

  testWidgets('the list failed at the first frame (401): the tap reads it '
      'again and opens the airport screen', (tester) async {
    final calls = <String>[];
    await open(tester, _airports(failFirst: 1, calls: calls), recent: []);
    await typeArlanda(tester);
    // The first read failed: no plane yet.
    expect(calls, [AirportRepository.path]);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('route-picker-row-0')),
    );
    expect(calls.first, AirportRepository.path);
    expect(calls, contains('${AirportRepository.path}/ARN'));
    expect(find.byType(AirportTerminalPage), findsOneWidget);
  });

  test('a 401 is never kept as "no airports" for 5 minutes', () async {
    final repo = _airports(failFirst: 1);
    expect(await repo.enabled(), isEmpty);
    expect((await repo.enabled()).map((a) => a.code), contains('ARN'));
  });
}
