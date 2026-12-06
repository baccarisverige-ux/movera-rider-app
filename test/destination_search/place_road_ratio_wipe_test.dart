import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan your ride step 5d (MUST): the priced road km per place is the
/// rider's own trips; sign-out (and account deletion, same wipe) removes
/// it from the device and from memory.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
    await PlaceRoadRatioStore.shared.record(
      address: 'Odenplan 1',
      from: const GeoPoint(59.3326, 18.0649),
      to: const GeoPoint(59.343, 18.0496),
      roadMeters: 2100,
    );
  });

  test('the key is listed as a per-user key of the wipe', () {
    expect(UserDataWipe.riderStoreKeys, contains('movera_place_road_ratio_v1'));
    expect(
      UserDataWipe.deviceKeys,
      isNot(contains('movera_place_road_ratio_v1')),
    );
  });

  test('sign-out removes it from prefs and memory', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('movera_place_road_ratio_v1'), isTrue);
    await AppScope.instance.tokens.save(access: 'a', refresh: 'b');
    await AppScope.instance.auth.signOut();
    await prefs.reload();
    expect(prefs.containsKey('movera_place_road_ratio_v1'), isFalse);
    expect(PlaceRoadRatioStore.shared.entryFor('Odenplan 1'), isNull);
  });
}
