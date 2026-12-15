// Bug (owner, TestFlight 125 on the TEST server, 2026-12-14): the search
// had no Airport row and Set pickup never offered the terminal at Arlanda.
// The repository asked `GET /rider/airports`, but the app's base URL is the
// host only (every route carries /api/v1), so the phone got 404 and the
// repository read it as "no airports". The test fakes matched the short
// path too, which hid it; this test goes through the real ApiClient.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('the airports are read at /api/v1/rider/airports', () async {
    final paths = <String>[];
    final api = ApiClient(client: InProcessMockClient());
    final repo = AirportRepository(
      get: (path) {
        paths.add(path);
        return api.get(path);
      },
    );
    final list = await repo.enabled();
    expect(list.map((a) => a.code), contains('ARN'));
    final arn = list.firstWhere((a) => a.code == 'ARN');
    final at = await repo.at(arn.center.latitude, arn.center.longitude);
    expect(at?.code, 'ARN');
    expect(at?.points, isNotEmpty);
    expect(paths, ['/api/v1/rider/airports', '/api/v1/rider/airports/ARN']);
  });
}
