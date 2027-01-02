// TestFlight 92: the real fonts in widget tests (not a test). Ahem draws
// every letter as a 1 em box, so cut names, a lone "min" and a squeezed
// price looked fine in the goldens. These load Inter, Poppins and
// Urbanist (test/fonts, OFL, from Google Fonts) under the family names
// google_fonts asks for ("Inter_700", "Inter_regular", ...), plus Roboto
// and the Material icons from the Flutter SDK.
import 'dart:io';

import 'package:flutter/services.dart';

bool _loaded = false;

Future<void> loadRealFonts() async {
  if (_loaded) return;
  _loaded = true;
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  for (final family in const ['Inter', 'Poppins', 'Urbanist']) {
    final lower = family.toLowerCase();
    for (final w in const [400, 500, 600, 700]) {
      final name = w == 400 ? '${family}_regular' : '${family}_$w';
      await load(name, ['test/fonts/${lower}_$w.ttf']);
    }
  }
  await load('Inter_800', ['test/fonts/inter_800.ttf']);
  await loadAppInter();
  // Owner 2026-12-10: the ride rows in Roboto, bundled with the app.
  await load('Roboto_regular', ['assets/google_fonts/Roboto-Regular.ttf']);
  await load('Roboto_500', ['assets/google_fonts/Roboto-Medium.ttf']);
  await load('Roboto_600', ['assets/google_fonts/Roboto-SemiBold.ttf']);
  final sdk = _flutterRoot();
  if (sdk != null) {
    final fonts = '$sdk/bin/cache/artifacts/material_fonts';
    await load('MaterialIcons', ['$fonts/MaterialIcons-Regular.otf']);
    // Wave 2 E: wallet_tab_header.dart headings are w700 (SDK Roboto-Bold,
    // test only; no font in app assets).
    await load('Roboto_700', ['$fonts/Roboto-Bold.ttf']);
    await load('Roboto', [
      '$fonts/Roboto-Regular.ttf',
      '$fonts/Roboto-Medium.ttf',
      '$fonts/Roboto-Bold.ttf',
    ]);
  }
}

String? _flutterRoot() {
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null && env.isNotEmpty) return env;
  // flutter_tester lives in <root>/bin/cache/artifacts/engine/<platform>/.
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}/bin/flutter').existsSync()) return dir.path;
    dir = dir.parent;
  }
  return null;
}

bool _interLoaded = false;

/// Owner 2026-12-21: the app's own "Inter" family (pubspec.yaml fonts, the
/// same files as test/fonts/inter_*.ttf). Flutter tests do not load the
/// app's pubspec fonts, so tests that measure real text load it here.
Future<void> loadAppInter() async {
  if (_interLoaded) return;
  _interLoaded = true;
  final loader = FontLoader('Inter');
  for (final w in const [400, 500, 600, 700, 800]) {
    final bytes = File('test/fonts/inter_$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
  // The titles of the new rider design (owner 2027-01-02).
  final display = FontLoader('Inter Display');
  for (final w in const ['Regular', 'Medium', 'SemiBold']) {
    final bytes = File(
      'assets/fonts/inter_display/InterDisplay-$w.ttf',
    ).readAsBytesSync();
    display.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await display.load();
}
