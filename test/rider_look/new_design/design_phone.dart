// The new rider design (owner 2027-01-02): a page on the phone of his
// pictures, 402 x 874 at 3 pixels a point with a bar of 59. Not a test.
//
// With PAIR_OUT=<folder> in the environment every picture is also written
// there at full size, to lie beside the design picture.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../pages/page_look.dart';

Future<void> pumpDesign(
  WidgetTester tester,
  LookPage page, {
  String language = 'sv',
  double width = 402,
  double height = 874,
  double text = 1,
}) async {
  await pumpLook(
    tester,
    page,
    language: language,
    width: width,
    text: text,
    height: height,
  );
  tester.view
    ..devicePixelRatio = 3
    ..physicalSize = Size(width, height) * 3
    ..padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3)
    ..viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> designPicture(WidgetTester tester, String name) async {
  final out = Platform.environment['PAIR_OUT'];
  if (out == null) return;
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// The pictures of a film, [frames] of them; only with
/// PAIR_OUT.
Future<void> designFilm(
  WidgetTester tester,
  String name,
  int frames,
  Future<void> Function(double at) set, {
  Duration step = const Duration(milliseconds: 16),
}) async {
  if (Platform.environment['PAIR_OUT'] == null) return;
  for (var i = 0; i <= frames; i++) {
    await set(i / frames);
    await tester.pump(step);
    await designPicture(tester, '$name/${'$i'.padLeft(4, '0')}');
  }
}
