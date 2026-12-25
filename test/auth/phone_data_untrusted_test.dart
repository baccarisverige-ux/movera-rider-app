// L-RIDER-SESSION-GUARD-OPEN (boss 09:15, case a): the start check could
// not read the token or the owner note. The rider stays signed in, but in
// this run nothing kept on the phone about a rider is read, shown, sent or
// acted on: only the server's. Here the profile: a leftover name and a
// leftover unsent change of the previous rider.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ProfileServer extends InProcessMockClient {
  int patches = 0;
  bool down = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.path == SyncedProfileRepository.path) {
      if (request.method == 'PATCH') patches++;
      if (down) failNext = true;
    }
    return super.send(request);
  }
}

const _env = AppEnv(
  flavor: AppFlavor.demo,
  apiBaseUrl: 'https://api.demo.movera.invalid',
);

ProfileController _controller(_ProfileServer server) => ProfileController(
  store: SyncedProfileRepository(
    api: ApiClient(client: server, env: _env),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserDataWipe.debugResetSessionTrust();
  });
  tearDown(UserDataWipe.debugResetSessionTrust);

  /// The previous rider, offline: a name and a change kept on the phone,
  /// not yet sent. Then a new run whose start check could not read the
  /// owner note, against a server that knows the signed-in rider.
  Future<(ProfileController, _ProfileServer)> leftoverRun() async {
    final before = _ProfileServer()
      ..riderProfile = {'name': 'Ada Lovelace'}
      ..down = true;
    final previous = _controller(before);
    await previous.hydrate();
    await previous.update(
      previous.profile.copyWith(name: 'Ada Leftover', rideUpdates: false),
    );

    UserDataWipe.debugDistrustPhoneData();
    final server = _ProfileServer()
      ..riderProfile = {
        'name': 'Bea Server',
        'consents': {
          'rideUpdates': true,
          'emailUpdates': false,
          'promotions': false,
        },
      };
    return (_controller(server), server);
  }

  test('phone data not trusted: the previous rider\'s kept profile is not '
      'shown', () async {
    final (controller, _) = await leftoverRun();
    await controller.hydrateLocalThenServer();
    expect(controller.profile.name, isNot('Ada Leftover'));
    await pumpEventQueue();
    expect(controller.profile.name, 'Bea Server');
  });

  test('phone data not trusted: the previous rider\'s unsent profile change '
      'is not sent', () async {
    final (controller, server) = await leftoverRun();
    await controller.hydrateLocalThenServer();
    await pumpEventQueue();
    expect(server.patches, 0, reason: 'the leftover change is not sent');
    expect(server.riderProfile?['name'], 'Bea Server');
  });
}
