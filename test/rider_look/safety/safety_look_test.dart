// The seven safety pages in the look the owner approved on 2026-12-24: a
// picture of each in en, sv and fr, with large text and 320 wide.
//
// `SAFETY_LOOK_SHOTS=<dir>` also writes them there, for before and after.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../responsive/responsive_harness.dart';
import '../../ride_selection/real_fonts.dart';
import 'safety_look_pages.dart';

final String? _dir = Platform.environment['SAFETY_LOOK_SHOTS'];

/// An SVG is read outside the test's own clock.
Future<void> _drawings(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final file in Directory(
      'assets/images/rider_look',
    ).listSync().whereType<File>()) {
      final loader = SvgAssetLoader(file.path);
      await svg.cache.putIfAbsent(
        loader.cacheKey(null),
        () => loader.loadBytes(null),
      );
    }
  });
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
    // The plate is written in the phone's own font.
    for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
      final loader = FontLoader(family);
      for (final w in [400, 500, 600, 700, 800]) {
        final bytes = File('test/fonts/inter_$w.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }
    WidgetsApp.debugAllowBannerOverride = false;
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    L10n.use('en');
    ServerFeatures.clear();
  });

  final screens = <String, Widget Function()>{
    'arrived': () => const ArrivedOverMap(),
    ...safetyPages,
    ...filledPages,
  };
  const looks = [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('large_text', 'en', Size(402, 874), 1.6),
    ('320', 'en', Size(320, 568), 1.0),
  ];

  for (final screen in screens.entries) {
    for (final (look, code, size, text) in looks) {
      final name = '${screen.key}_$look';
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        L10n.use(code);
        final tall = size.width > 320;
        tester.view.padding = tester.view.viewPadding = FakeViewPadding(
          top: tall ? 59 : 20,
          bottom: tall ? 34 : 0,
        );
        addTearDown(tester.view.reset);
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await _drawings(tester);
        final errors = await collectFlutterErrors(() async {
          await pumpMoveraScreen(
            tester,
            screen.value(),
            viewport: size,
            textScale: text,
            locale: Locale(code),
          );
          if (screen.key == 'contact_editor') {
            await tester.pumpAndSettle();
            await tester.tap(find.text('Anna'));
          }
          if (screen.key == 'pin') {
            // The PIN is still being fetched: the wheel never rests.
            await tester.pump(const Duration(milliseconds: 400));
          } else {
            await tester.pumpAndSettle();
          }
        });
        expect(errors, isEmpty);
        if (_dir case final dir?) {
          // A photo or PNG is also read outside the test's clock.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 150)),
          );
          await tester.pump();
          final layer =
              tester.binding.renderViews.first.debugLayer! as OffsetLayer;
          await tester.runAsync(() async {
            final image = await layer.toImage(
              Offset.zero & size,
              pixelRatio: 2,
            );
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$dir/$name.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png!.buffer.asUint8List());
          });
        } else {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/$name.png'),
          );
        }
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
