// Owner 2027-01-02, "New rider design" section 10 (04-menu.png, the films
// menu-scroll, robot-close and robot-screen): the menu. With PAIR_OUT=<folder>
// the pictures and the pictures of the films are written there too.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';

import 'package:movera_rider/features/home/presentation/widgets/menu_robot.dart';

import '../../ride_selection/real_fonts.dart';
import '../pages/menu_look_test.dart' show menuRider;
import '../pages/page_look.dart';
import 'design_phone.dart';

final _page = LookPage('menu', () => const RiderMenuPage(), before: menuRider);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  ScrollPosition scroll(WidgetTester t) =>
      t.state<ScrollableState>(find.byType(Scrollable).first).position;

  testWidgets('pictures of the page and of the scroll film', (t) async {
    // Real soft shadows in the pictures.
    debugDisableShadows = false;
    await pumpDesign(t, _page);
    await designPicture(t, 'menu');
    for (final y in [60.0, 107.0, 165.0, scroll(t).maxScrollExtent]) {
      scroll(t).jumpTo(y);
      await t.pump();
      await designPicture(t, 'menu_${y.round()}');
    }
    debugDisableShadows = true;
    expect(t.takeException(), isNull);
  });

  testWidgets('pictures of the robot film', (t) async {
    final out = Platform.environment['PAIR_OUT'];
    if (out == null) return;
    await t.runAsync(() async {
      Future<ui.Image> read(String name) async {
        final data = await rootBundle.load(name);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        return (await codec.getNextFrame()).image;
      }

      final seconds = ValueNotifier<double>(0);
      final painter = MenuRobotPainter(
        seconds: seconds,
        parts: await read(MenuRobot.parts),
        turn: await read(MenuRobot.turn),
        hey: await read(MenuRobot.hey),
      );
      final only = Platform.environment['ROBOT_AT'];
      for (final at
          in only?.split(',').map(double.parse) ??
              [for (var i = 0; i < 15 * 30; i++) i / 30]) {
        seconds.value = at;
        // The film robot-close: 590 pixels of the picture on 1080.
        const k = 1080 / 590;
        final picture = () {
          final r = ui.PictureRecorder();
          final c = Canvas(r)
            ..drawColor(Colors.white, BlendMode.src)
            ..translate(540 + (941 - 905) * k, 540 + (1310 - 1398) * k)
            ..scale(3 * k);
          painter.paint(c, const Size.square(MenuRobot.size));
          return r.endRecording();
        }();
        final image = await picture.toImage(1080, 1080);
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('$out/robot/${at.toStringAsFixed(3)}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png.buffer.asUint8List());
      }
    });
  });
}
