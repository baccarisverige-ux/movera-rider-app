import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Job 19 (reader's proof, D11): a rider blocked while the app is open must
/// see the app again once the block has ended, without a restart. The block
/// screen's reads (back in the app, and every 60 s) use
/// [ProfileController.readLevel], with the REAL [SyncedProfileRepository].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> sent;
  late Object? level;
  late bool fails;
  late Completer<void>? hold;
  late ProfileController profile;

  Map<String, Object?> rider() => {
    'riderId': 'r1',
    'firstName': 'Ada',
    'language': 'en',
    'version': 2,
    'consents': {'rideUpdates': true},
    'moderation': ?level,
  };

  setUp(() async {
    // An unsaved change of the name from an earlier launch.
    SharedPreferences.setMockInitialValues({
      'movera_profile_v1.pending': ['name'],
    });
    sent = [];
    level = {'level': 'paused'};
    fails = false;
    hold = null;
    final tokens = MemoryTokenStore();
    await tokens.save(access: 'a1', refresh: 'r1');
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.staging.movera.example',
      ),
      tokens: tokens,
      client: MockClient((request) async {
        sent.add('${request.method} ${request.url.path}');
        await hold?.future;
        if (fails) return http.Response(jsonEncode({'code': 'internal'}), 500);
        if (request.method != 'GET') {
          return http.Response(
            jsonEncode({
              'code': 'forbidden',
              'message': 'x',
              'reason': 'account_suspended',
              'requestId': 'q',
              'retryable': false,
            }),
            403,
          );
        }
        return http.Response(jsonEncode(rider()), 200);
      }),
    );
    profile = ProfileController(store: SyncedProfileRepository(api: api));
    // The block arrives while the app is open (a 403 on any call).
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.paused,
    );
  });
  tearDown(() => RiderModeration.current.value = RiderModeration.none);

  int reads() => sent.where((s) => s == 'GET /api/v1/rider/profile').length;

  test('the block ends: the next read opens the app by itself', () async {
    await profile.readLevel();
    expect(RiderModeration.current.value.blocksRiding, isTrue);
    level = null;
    await profile.readLevel();
    expect(RiderModeration.current.value.blocksRiding, isFalse);
    expect(reads(), 2);
  });

  test('the block is still on: the screen stays', () async {
    await profile.readLevel();
    await profile.readLevel();
    expect(RiderModeration.current.value.blocksRiding, isTrue);
    expect(reads(), 2);
  });

  test(
    'the read fails: the screen stays, and the next read tries again',
    () async {
      fails = true;
      await profile.readLevel();
      expect(RiderModeration.current.value.blocksRiding, isTrue);
      fails = false;
      level = null;
      await profile.readLevel();
      expect(RiderModeration.current.value.blocksRiding, isFalse);
      expect(reads(), 2);
    },
  );

  test('while blocked, an unsaved change is not sent again', () async {
    for (var i = 0; i < 3; i++) {
      await profile.readLevel();
    }
    expect(sent.where((s) => !s.startsWith('GET')), isEmpty);
  });

  test('at most one read at a time', () async {
    hold = Completer<void>();
    final both = [profile.readLevel(), profile.readLevel()];
    await Future<void>.delayed(Duration.zero);
    hold!.complete();
    await Future.wait(both);
    expect(reads(), 1);
  });

  test(
    'the fault: hydrate() reads only once, so it never ends the block',
    () async {
      await profile.hydrate();
      level = null;
      await profile.hydrate();
      expect(reads(), 1);
    },
  );
}
