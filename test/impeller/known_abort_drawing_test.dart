import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// PROOF ONLY (plan: Impeller CI job). Vertices with no colours drawn with
/// BlendMode.dst and an image shader: Impeller aborts (bad_function_call,
/// SIGABRT), Skia draws it. The job must go red on this file.
void main() {
  testWidgets('a drawing only Impeller refuses', (tester) async {
    await tester.runAsync(() async {
      final source = ui.PictureRecorder();
      Canvas(source).drawRect(
        const Rect.fromLTWH(0, 0, 8, 8),
        Paint()..color = Colors.green,
      );
      final picture = await source.endRecording().toImage(8, 8);
      final shader = ImageShader(
        picture,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
      );
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawVertices(
        ui.Vertices(
          ui.VertexMode.triangles,
          const [Offset.zero, Offset(8, 0), Offset(0, 8)],
          textureCoordinates: const [Offset.zero, Offset(8, 0), Offset(0, 8)],
        ),
        BlendMode.dst,
        Paint()..shader = shader,
      );
      final image = await recorder.endRecording().toImage(8, 8);
      await image.toByteData();
    });
  });
}
