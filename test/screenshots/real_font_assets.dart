// Real-font screenshots: google_fonts finds the test/fonts TTFs as app
// assets (not a test).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// google_fonts looks for its TTFs among the app's assets (runtime fetching
/// is off in tests): hand it the real files from test/fonts under the names
/// it asks for; every other asset as the test bundle has it.
void serveTestFontAssets() {
  const weights = {
    400: 'Regular',
    500: 'Medium',
    600: 'SemiBold',
    700: 'Bold',
    800: 'ExtraBold',
  };
  final fonts = <String, String>{};
  for (final family in const ['Inter', 'Poppins', 'Urbanist']) {
    for (final w in weights.keys) {
      final file = 'test/fonts/${family.toLowerCase()}_$w.ttf';
      if (!File(file).existsSync()) continue;
      fonts['google_fonts/$family-${weights[w]}.ttf'] = file;
    }
  }
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final key = Uri.decodeFull(utf8.decode(message!.buffer.asUint8List()));
        if (key == 'AssetManifest.bin') {
          final bytes = File(
            'build/unit_test_assets/AssetManifest.bin',
          ).readAsBytesSync();
          final manifest =
              const StandardMessageCodec().decodeMessage(
                    ByteData.sublistView(bytes),
                  )
                  as Map<Object?, Object?>;
          final all = {
            ...manifest,
            for (final f in fonts.keys)
              f: [
                {'asset': f},
              ],
          };
          return const StandardMessageCodec().encodeMessage(all);
        }
        final path = fonts[key] ?? 'build/unit_test_assets/$key';
        final file = File(path);
        if (!file.existsSync()) return null;
        return ByteData.sublistView(file.readAsBytesSync());
      });
}
