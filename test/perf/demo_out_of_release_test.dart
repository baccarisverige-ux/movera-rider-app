// A release build must not carry the demo's pretend ride feed. The compiler
// leaves it out only when every call to it stands behind a constant.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/config/env.dart';

void main() {
  test('every "is MockRideRealtime" in the app asks demoBinary first', () {
    final open = <String>[];
    var asked = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      // Looks at it only to refuse to start; it calls nothing on it.
      if (file.path.endsWith('transport_composition.dart')) continue;
      final code = file.readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
      for (final hit in 'is MockRideRealtime'.allMatches(code)) {
        asked++;
        final before = code.substring(0, hit.start);
        if (!before.endsWith('AppEnv.demoBinary && realtime ')) {
          open.add(file.path);
        }
      }
    }
    expect(open, isEmpty);
    expect(asked, 7);
  });

  test('a test and the demo keep the mocks', () {
    expect(AppEnv.demoBinary, isTrue);
    expect(AppEnv.current.isReleaseLike, isFalse);
  });
}
