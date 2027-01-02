import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A sign-in while the sign-out before it has not ended: the new rider is
/// set up, and the end of the old sign-out leaves that alone.
const _phoneA = '+46701234567';
const _phoneB = '+46701740650';
const _home = 'movera_home_address';

String _token(String phone) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 'rider-$phone'})))
      .replaceAll('=', '');
  return 'h.$payload.s';
}

/// Who was signed in at each push registration.
class _Push extends NoopPushService {
  _Push(this.tokens);
  final TokenStore tokens;
  final registeredFor = <String?>[];

  @override
  Future<void> register() async => registeredFor.add(await tokens.readAccess());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (order, overtaken) in [
    ('before it ends', true),
    ('after it', false),
  ]) {
    test('a slow sign-out and another rider signs in $order: push is '
        'registered for him, nothing of the last rider is left, and he stays '
        'signed in with what is his', () async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      RideSnapshotStore.epoch = 0;
      final tokens = MemoryTokenStore();
      final push = _Push(tokens);
      final answer = Completer<void>();
      final asked = Completer<void>();
      final auth = AuthController(
        auth: AuthRepository(
          tokens: tokens,
          api: ApiClient(
            tokens: tokens,
            client: MockClient((request) async {
              http.Response json(Object body) => http.Response(
                jsonEncode(body),
                200,
                headers: {'content-type': 'application/json'},
              );
              if (request.url.path.endsWith('/auth/sign-out')) {
                asked.complete();
                await answer.future;
                return json({});
              }
              if (request.url.path.endsWith('/auth/otp/verify')) {
                final phone = (jsonDecode(request.body) as Map)['phone'];
                return json({
                  'accessToken': _token('$phone'),
                  'refreshToken': 'refresh-$phone',
                  'isNewRider': false,
                });
              }
              return http.Response('{}', 404);
            }),
          ),
        ),
        pushPermission: PushPermissionGate(push: push, enabled: false),
      );
      Future<void> signIn(String phone) async {
        await auth.verifyOtp(
          challenge: OtpChallenge(
            phone: phone,
            requestId: 'q',
            sessionId: 's',
            expiresAt: DateTime.now().add(const Duration(minutes: 5)),
            retryAfter: Duration.zero,
          ),
          code: '1234',
        );
        await pumpEventQueue();
      }

      final profile = AppScope.instance.profile;
      addTearDown(profile.clearLocal);
      await signIn(_phoneA);
      await profile.update(
        RiderProfileData.defaults().copyWith(name: 'Rider A'),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_home, 'Home of A');

      final leaving = auth.signOut();
      await asked.future;
      if (!overtaken) {
        answer.complete();
        await leaving;
      }
      await signIn(_phoneB);
      expect(push.registeredFor.last, _token(_phoneB));
      expect(profile.profile.name, isEmpty);
      expect(prefs.getString(_home), isNull);

      // What the new rider does from now on is his.
      await profile.update(
        RiderProfileData.defaults().copyWith(name: 'Rider B'),
      );
      await prefs.setString(_home, 'Home of B');
      if (overtaken) {
        answer.complete();
        await leaving;
      }
      await prefs.reload();
      expect(
        {
          'signed in as': await tokens.readAccess(),
          'name': profile.profile.name,
          'home': prefs.getString(_home),
        },
        {
          'signed in as': _token(_phoneB),
          'name': 'Rider B',
          'home': 'Home of B',
        },
      );
    });
  }
}
