import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../../responsive/responsive_harness.dart';
import '../../ride_selection/real_fonts.dart';
import '../look_harness.dart';

/// One page (or one state of it) to take a picture of.
class PicturePage {
  const PicturePage(
    this.build, {
    this.act,
    this.height = 874,
    this.enOnly = false,
    this.blueTop = false,
    this.narrow = false,
  });

  final Widget Function() build;

  /// Taps and typing before the picture.
  final Future<void> Function(WidgetTester tester)? act;

  /// Higher than a phone when the whole page should be on the picture.
  final double height;

  /// A state of a page that has its five pictures already.
  final bool enOnly;

  /// The page's own top is blue: up to the very edge, with a dark clock.
  final bool blueTop;

  /// Also 320 wide in Swedish and French.
  final bool narrow;
}

const _variants = <String, (Locale, double, double)>{
  'en': (Locale('en'), 402, 1),
  'sv': (Locale('sv'), 402, 1),
  'fr': (Locale('fr'), 402, 1),
  'large_text': (Locale('en'), 402, 2),
  '320': (Locale('en'), 320, 1),
};

const _narrow = <String, (Locale, double, double)>{
  'sv_320': (Locale('sv'), 320, 1),
  'fr_320': (Locale('fr'), 320, 1),
};

/// With `LOOK_SHOTS=<dir>` the pictures are written there (real shadows,
/// twice the size) and not compared: the before and after pictures.
final String? _shots = Platform.environment['LOOK_SHOTS'];

Future<void> frames(WidgetTester tester, [int count = 15]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [page] on top of another one, so it has its back arrow.
Widget pushed(Widget Function() page) => _Pushed(page);

class _Pushed extends StatefulWidget {
  const _Pushed(this.page);

  final Widget Function() page;

  @override
  State<_Pushed> createState() => _PushedState();
}

class _PushedState extends State<_Pushed> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => widget.page())),
    );
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}

/// The page slides up under its fixed top, which stays with its way back.
Future<void> slideUnderTop(WidgetTester tester) async {
  final back = find.byTooltip(L10n.current.back);
  final place = tester.getRect(back);
  await tester.drag(
    find.byType(Scrollable).hitTestable().first,
    const Offset(0, -130),
  );
  await tester.pump();
  expect(tester.getRect(back), place);
  expect(back.hitTestable(), findsOneWidget);
}

/// A sheet over a grey page, opened by [open].
class SheetHost extends StatefulWidget {
  const SheetHost(this.open, {super.key});

  final void Function(BuildContext context) open;

  @override
  State<SheetHost> createState() => _SheetHostState();
}

class _SheetHostState extends State<SheetHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: Color(0xFFE8EDF3));
}

void lookPictures(String folder, Map<String, PicturePage> pages) {
  setUpAll(() async {
    WidgetsApp.debugAllowBannerOverride = false;
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  tearDownAll(() => WidgetsApp.debugAllowBannerOverride = true);
  tearDown(() => L10n.use('en'));

  for (final MapEntry(key: page, value: spec) in pages.entries) {
    for (final MapEntry(key: name, value: (locale, width, text)) in {
      ..._variants,
      if (spec.narrow) ..._narrow,
    }.entries) {
      if (spec.enOnly && name != 'en') continue;
      testWidgets('$page, $name', (tester) async {
        L10n.use(locale.languageCode);
        const padding = FakeViewPadding(top: 59, bottom: 34);
        tester.view.padding = padding;
        tester.view.viewPadding = padding;
        addTearDown(tester.view.reset);
        await precacheDrawings(tester);
        await precacheAllDrawings(tester);
        if (_shots != null) debugDisableShadows = false;
        await pumpMoveraScreen(
          tester,
          spec.build(),
          viewport: Size(
            width,
            text > 1 && spec.height > 874 ? spec.height * 1.45 : spec.height,
          ),
          textScale: text,
          locale: locale,
        );
        await frames(tester);
        await spec.act?.call(tester);
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await frames(tester, 4);
        final error = tester.takeException();
        if (Platform.environment['LOOK_BEFORE'] == null) {
          expect(error, isNull);
        }
        if (spec.blueTop && _shots == null) await _expectBlueTop(tester);
        if (_shots == null) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/$folder/${page}_$name.png'),
          );
        } else {
          await _write(tester, '$_shots/${page}_$name.png');
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 2));
        debugDisableShadows = true;
      });
    }
  }
}

/// Every drawing of the folder, also those outside the kit's own list.
Future<void> precacheAllDrawings(WidgetTester tester) =>
    tester.runAsync(() async {
      for (final file in Directory('assets/images/rider_look').listSync()) {
        if (!file.path.endsWith('.svg')) continue;
        final loader = SvgAssetLoader(file.path);
        await svg.cache.putIfAbsent(
          loader.cacheKey(null),
          () => loader.loadBytes(null),
        );
      }
    });

Future<void> _expectBlueTop(WidgetTester tester) async {
  final view = tester.binding.renderViews.first;
  late ByteData pixels;
  await tester.runAsync(() async {
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      Offset.zero & view.size,
    );
    pixels = (await image.toByteData())!;
  });
  const top = RiderLook.sky;
  for (final x in [0, view.size.width ~/ 2, view.size.width.toInt() - 1]) {
    final color = Color((pixels.getUint32(x * 4) >> 8) | 0xFF000000);
    expect((color.r - top.r).abs(), lessThan(.01), reason: 'x $x: $color');
    expect((color.g - top.g).abs(), lessThan(.01), reason: 'x $x: $color');
    expect((color.b - top.b).abs(), lessThan(.01), reason: 'x $x: $color');
  }
  expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
}

Future<void> _write(WidgetTester tester, String path) async {
  final view = tester.binding.renderViews.first;
  await tester.runAsync(() async {
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      Offset.zero & view.size,
      pixelRatio: 2,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}
