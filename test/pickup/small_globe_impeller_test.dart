import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';

/// TestFlight 161 closed by itself as soon as Set pickup opened: the globe's
/// land aborted Impeller, the iPhone's drawing engine. The other tests draw
/// with Skia and stayed green, so CI runs this file once more with
/// `flutter test --enable-impeller`.
void main() {
  testWidgets('the picture globe is drawn at every turn', (tester) async {
    await tester.runAsync(() async {
      final pictures = await GlobePictures.load();
      for (final turn in [0.0, 0.7, 90.0, 180.0, 359.3]) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..scale(3);
        final angle = ValueNotifier<double>(turn);
        GlobePainter(
          angle,
          pictures,
        ).paint(canvas, const Size.square(SmallGlobe.pictureSize));
        angle.dispose();
        final image = await recorder.endRecording().toImage(97, 97);
        final bytes = await image.toByteData();
        final middle = 4 * (48 * 97 + 48);
        expect(bytes!.getUint8(middle + 3), 255, reason: 'turn $turn');
        image.dispose();
      }
    });
  });

  test('no drawing in the app uses vertices with BlendMode.dst', () {
    final bad = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (RegExp(
            r'drawVertices\([^;]*?BlendMode\.dst\b',
          ).hasMatch(file.readAsStringSync()))
            file.path,
    ];
    expect(bad, isEmpty);
  });
}
