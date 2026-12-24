@TestOn('browser')
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';

/// On the web, disposing an ImageShader also disposes the picture it was
/// made from: Set pickup's globe drew one frame, then threw on every frame
/// and stood there blue, without its land. CI runs this file in Chrome.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('in a browser the globe keeps its land, frame after frame', () async {
    // The browser test tool cannot read the app's assets: a small picture
    // stands in for each of the three.
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAQAAAACCAYAAAB/qH1jAAAAE0lEQVR4nGMMWBD1nwEJMDGgAQBHfgJNajFUkwAAAABJRU5ErkJggg==',
    );
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => ByteData.sublistView(png),
    );
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    final pictures = await GlobePictures.load();
    for (final turn in [0.0, 0.7, 90.0, 180.0, 359.3]) {
      final recorder = ui.PictureRecorder();
      GlobePainter(
        AlwaysStoppedAnimation(turn),
        pictures,
      ).paint(Canvas(recorder), const Size.square(SmallGlobe.pictureSize));
      recorder.endRecording().dispose();
      expect(pictures.land.debugDisposed, isFalse, reason: 'turn $turn');
    }
  });
}
