import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/features/safety/data/secure_ride_pin_store.dart';

/// Fable round 3 (rider item 33), written before the fix: flutter_secure_storage 9 -> 10 must keep a signed-in rider's
/// session token and ride PIN. Version 10 migrates version 9 data (written with encryptedSharedPreferences) on the
/// first read when migrateOnAlgorithmChange is on; resetOnError must be OFF so a failed migration never wipes the
/// session or the PIN (the read fails, the rider signs in again, nothing is deleted). The keys stay the v9 ones.
/// The real upgrade on a phone is in the PR's real-phone checks.
void main() {
  test('the session keys are the version 9 ones', () {
    expect(SecureTokenStore.sessionKey, 'movera_session');
    expect(SecureTokenStore.accessKey, 'movera_access_token');
    expect(SecureTokenStore.refreshKey, 'movera_refresh_token');
    expect(SecureRidePinStore.storageKey, 'movera_ride_pin');
  });

  for (final entry in {
    'session token': SecureTokenStore.androidOptions,
    'ride PIN': SecureRidePinStore.androidOptions,
  }.entries) {
    test('${entry.key}: version 9 data is migrated, never reset', () {
      final options = entry.value.toMap();
      expect(options['migrateOnAlgorithmChange'], 'true');
      expect(options['resetOnError'], 'false');
      expect(options['storageNamespace'], anyOf(isNull, isEmpty));
    });
  }
}
