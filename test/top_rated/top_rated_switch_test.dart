// Contract v0.18.257 `topRatedRow` { on } (owner decision 180): the zone's
// switch for the row under the last car of Choose a ride. Off: no row, and so
// no way to its page. Not sent (an older server): as before, the row shows.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';
import '../zone_config/zone_config_fakes.dart';

const _ids = ['a', 'b', 'c', 'd', 'e'];
final _row = find.byKey(const ValueKey('top-rated-row'), skipOffstage: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  late RiderConfigRepository saved;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
    saved = AppScope.instance.riderConfig;
  });
  tearDown(() {
    AppScope.instance.riderConfig = saved;
    v38UnpinClock();
  });

  Future<void> open(WidgetTester t, Map<String, Object?> document) async {
    AppScope.instance.riderConfig = EditedZoneConfigs({'Z001': document});
    await pumpV38(
      t,
      ids: _ids,
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    await v38JumpTo(t, 'full');
    final position = t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!
        .position;
    position.jumpTo(position.maxScrollExtent);
    await v38Frames(t, 3);
  }

  testWidgets('off: no row, the last car ends the list on the payment part, '
      'every car can still be chosen', (t) async {
    await open(t, {
      'topRatedRow': {'on': false},
    });
    expect(_row, findsNothing);
    expect(find.text('Top-rated drivers only'), findsNothing);
    expect(
      v38ListTileRect(t, 'e').bottom,
      lessThanOrEqualTo(v38FrameLine(t) + 1.5),
    );
    await t.tap(find.byKey(const ValueKey('select-ride-tile-e')).first);
    await v38Frames(t, 30);
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['e']);
    expect(t.takeException(), isNull);
    await v38Close(t);
  });

  for (final (name, document) in <(String, Map<String, Object?>)>[
    (
      'on',
      {
        'topRatedRow': {'on': true},
      },
    ),
    ('not sent', {}),
    ('no value in it', {'topRatedRow': <String, Object?>{}}),
    (
      'not a yes or no',
      {
        'topRatedRow': {'on': 'no'},
      },
    ),
  ]) {
    testWidgets('$name: the row shows as before', (t) async {
      await open(t, document);
      expect(_row, findsOneWidget);
      await v38Close(t);
    });
  }
}
