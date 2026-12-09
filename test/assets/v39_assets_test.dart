import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

// NEW-CATEGORIES ASSETS-1 (plan/NEWCAT-STEPS-S1.md section D(a)1 + E + I.5):
// the small BLACK cartoon signs drawn top-right of the v38 car photo
// (mockup-categories-v36-full-new-rows): seat = booster seat (child_seat),
// paw = pet, bolt = premium electric. New folder v39, sign overlays only,
// no new car photos. Each sign has a spoken label in en/fr/sv (screen reader).

const _signs = ['sign_seat', 'sign_paw', 'sign_bolt'];
const _size = 72; // 24 logical px at 3x.
const _labelKeys = [
  'rideSignSeatLabel',
  'rideSignPawLabel',
  'rideSignBoltLabel',
];

void main() {
  for (final name in _signs) {
    group('assets/images/rides/v39/$name.png', () {
      final file = File('assets/images/rides/v39/$name.png');

      test('exists', () => expect(file.existsSync(), isTrue));

      testWidgets('3x size ($_size x $_size), transparent corners, black ink', (
        tester,
      ) async {
        final (width, height, rgba) = (await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
          final image = (await codec.getNextFrame()).image;
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawStraightRgba,
          );
          return (image.width, image.height, data!.buffer.asUint8List());
        }))!;
        expect(width, _size);
        expect(height, _size);
        int alpha(int x, int y) => rgba[(y * width + x) * 4 + 3];
        for (final (x, y) in [
          (0, 0),
          (_size - 1, 0),
          (0, _size - 1),
          (_size - 1, _size - 1),
        ]) {
          expect(alpha(x, y), 0, reason: 'corner $x,$y');
        }
        var ink = 0;
        for (var i = 0; i < rgba.length; i += 4) {
          if (rgba[i + 3] > 200) {
            ink++;
            expect(
              rgba[i] + rgba[i + 1] + rgba[i + 2],
              lessThan(90),
              reason: 'signs are black',
            );
          }
        }
        expect(ink, greaterThan(_size * _size ~/ 10), reason: 'not empty');
      });
    });
  }

  test('spoken labels for every sign in en, fr and sv', () {
    for (final lang in ['en', 'fr', 'sv']) {
      final file = File('lib/l10n/parts/ride_signs.$lang.arb');
      expect(file.existsSync(), isTrue, reason: file.path);
      final arb = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final key in _labelKeys) {
        expect((arb[key] as String?)?.trim(), isNotEmpty, reason: '$lang $key');
      }
    }
  });
}
