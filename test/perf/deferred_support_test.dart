import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A3-4 (27 Dec 2026): the support pages, with the AI's part of the chat, are
/// loaded the first time they open, through lib/app/deferred_screens.dart,
/// in the same way as Wallet, Ride history and Chat (LT-4). Outside
/// lib/features/support/presentation/ no file of lib/ may import one of those
/// pages directly, or the whole of Support is back in the first download and
/// the rider web build goes over its unchanged size limit.
void main() {
  const pages = 'lib/features/support/presentation/';
  // Small rows shown inside other pages, not a support page: they stay.
  const allowed = {'support_contact_lines.dart'};

  test('no file outside the support pages imports one directly', () {
    final direct = <String>[];
    final import = RegExp(
      r"^import\s+'package:movera_rider/features/support/presentation/([a-z_]+\.dart)'([^;]*);",
      multiLine: true,
    );
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      if (path.startsWith(pages)) continue;
      for (final m in import.allMatches(file.readAsStringSync())) {
        if (allowed.contains(m.group(1))) continue;
        if (m.group(2)!.contains('deferred as')) continue;
        direct.add('$path -> ${m.group(1)}');
      }
    }
    expect(direct, isEmpty);
  });

  test(
    'the support pages are deferred only in lib/app/deferred_screens.dart',
    () {
      final deferred = <String>[];
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        final path = file.path.replaceAll(r'\', '/');
        if (path == 'lib/app/deferred_screens.dart') continue;
        final text = file.readAsStringSync();
        if (RegExp(
          r"features/support/presentation/[a-z_]+\.dart'\s+deferred as",
        ).hasMatch(text)) {
          deferred.add(path);
        }
      }
      expect(deferred, isEmpty);
    },
  );
}
