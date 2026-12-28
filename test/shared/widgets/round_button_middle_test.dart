// The round button (searching screen, pickup screen): the sign in the exact
// middle of the white circle. The owner saw one point of difference in a
// drawing (2026-12-23, decision 224), so it is counted in pixels.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';

import '../../ride_selection/real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final (name, size) in [('48', 48.0), ('44.67', 134 / 3)]) {
    for (final pixels in [2.0, 2.625, 3.0]) {
      testWidgets('circle $name at ${pixels}x: the same white on all four '
          'sides', (tester) async {
        tester.view.devicePixelRatio = pixels;
        tester.view.physicalSize = const Size(100, 100) * pixels;
        addTearDown(tester.view.reset);
        final edge = GlobalKey();
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: edge,
                child: ColoredBox(
                  color: const Color(0xFF0000FF),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: MoveraIconButton.round(
                      icon: Icons.my_location_rounded,
                      onPressed: () {},
                      label: 'here',
                      size: size,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final circle = tester.getRect(find.byType(MoveraIconButton));
        if (size == 48) {
          expect(circle.size, const Size(48, 48));
        } else {
          expect(circle.width, closeTo(size, .5));
          if (pixels == 3) expect((circle.width * 3).round(), 134);
        }
        final boundary =
            edge.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final (width, data) = (await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: pixels);
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return (image.width, bytes!.buffer.asUint8List());
        }))!;
        final middle = circle.center * pixels;
        final reach = circle.width / 2 * pixels;

        /// How much white there is on the way from the circle's edge to the
        /// sign, light parts of a pixel counted, over the lines of the sign.
        double white(int dx, int dy) {
          var least = double.infinity;
          for (var side = -3; side <= 3; side++) {
            var sum = 0.0;
            for (var far = reach.floor() - 2; far > 0; far--) {
              // The middle of a pixel, the same way out on every side.
              final x = (middle.dx + dx * (far - .5) + dy.abs() * side).floor();
              final y = (middle.dy + dy * (far - .5) + dx.abs() * side).floor();
              final light = data[(y * width + x) * 4] / 255;
              sum += light;
              if (light < .3) break;
            }
            if (sum < least) least = sum;
          }
          return least;
        }

        final sides = [white(1, 0), white(-1, 0), white(0, 1), white(0, -1)];
        debugPrint('$name at $pixels: $sides');
        sides.sort();
        expect(sides.first, greaterThan(5));
        expect(sides.last - sides.first, lessThan(.5), reason: '$sides');
      });
    }
  }
}
