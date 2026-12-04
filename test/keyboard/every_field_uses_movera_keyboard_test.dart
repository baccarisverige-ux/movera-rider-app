import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Owner 2026-12-04: every rider text field uses the one shared keyboard
// config (lib/shared/widgets/movera_keyboard.dart), and the app asks iOS
// for the solid classic keyboard (Info.plist UIDesignRequiresCompatibility).
void main() {
  test('every TextField / TextFormField / CupertinoTextField uses '
      'MoveraKeyboard.appearance', () {
    final ctor = RegExp(
      r'(?<![A-Za-z_])(TextField|TextFormField|CupertinoTextField)\(',
    );
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final m in ctor.allMatches(src)) {
        final next = src.substring(m.end).split('\n').take(3).join('\n');
        if (!next.contains('keyboardAppearance: MoveraKeyboard.appearance')) {
          final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
          missing.add('${f.path}:$line');
        }
      }
    }
    expect(missing, isEmpty, reason: 'fields without the shared keyboard');
  });

  test('iOS asks for the solid classic keyboard', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(
      RegExp(
        r'<key>UIDesignRequiresCompatibility</key>\s*<true/>',
      ).hasMatch(plist),
      isTrue,
    );
  });
}
