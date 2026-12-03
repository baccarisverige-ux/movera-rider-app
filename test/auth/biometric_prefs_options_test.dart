import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';

/// Fable round 4 (R-B1): the Face ID prefs share the app's secure storage. flutter_secure_storage 10 defaults to
/// resetOnError: true, so a plugin error there could wipe the whole store (the session, the ride PIN). Never reset.
void main() {
  test('SecureBiometricPrefs never resets the secure storage on an error', () {
    final options = SecureBiometricPrefs().storage.aOptions.toMap();
    expect(options['resetOnError'], 'false');
    expect(options['migrateOnAlgorithmChange'], 'true');
  });
}
