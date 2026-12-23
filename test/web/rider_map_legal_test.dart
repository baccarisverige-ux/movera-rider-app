import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Point 18 (owner 2026-12-23): in the browser Google's logo and legal text
/// stand on the sheet over the map. Maps JavaScript has no map padding, so
/// the page moves Google's own boxes. Google's page
/// (developers.google.com/maps/documentation/javascript/policies): always
/// visible, never changed, 10 free beside and over the logo, 5 under it.
void main() {
  late Map<String, dynamic> out;
  setUpAll(() async {
    final run = await Process.run('node', [
      'test/web/rider_map_legal_harness.js',
      'web/rider_map_camera.js',
    ]);
    expect(run.exitCode, 0, reason: '\${run.stderr}');
    out = jsonDecode(run.stdout as String) as Map<String, dynamic>;
  });

  test('the layer is there before the first map is made', () {
    expect(out['readyAtOnce'], isTrue);
  });

  test('only the place of the two boxes changes; link, picture and words '
      'are not touched', () {
    // 5 more to the right: Google's own 5 become the free 10.
    expect(out['up'], {
      'logo': {'translate': '5px -217px'},
      'text': {'translate': '0px -217px'},
    });
    expect(out['untouched'], isTrue);
  });

  test('beside the promotion tab; on a narrow map over the line of text, '
      'never on it', () {
    expect(out['beside'], {'translate': '57px -236px'});
    expect(out['narrow'], {
      'logo': {'translate': '57px -236px'},
      'text': {'translate': '0px -217px'},
    });
    expect(out['short'], '57px -217px');
    expect(out['grown'], '57px -236px', reason: 'the line got longer');
  });

  test('both stay inside the map under the highest sheet', () {
    expect(out['high'], {
      'logo': {'translate': '5px -808px'},
      'text': {'translate': '0px -808px'},
    });
  });

  test('switched off: back where Google put them', () {
    const none = {'logo': <String, dynamic>{}, 'text': <String, dynamic>{}};
    expect(out['off'], none);
    expect(out['afterRelease'], none, reason: 'a map for the next screen');
    expect(out['pooled'], 1);
  });

  test('boxes that are not as Google makes them are left alone; boxes that '
      'come late are placed once', () {
    expect(out['other'], {
      'logo': <String, dynamic>{},
      'text': <String, dynamic>{},
    });
    expect(out['late'], out['up']);
    expect(out['watchEnds'], isTrue);
  });
}
