import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
// Comes with flutter_svg, which paints from it.
// ignore: depend_on_referenced_packages
import 'package:vector_graphics_codec/vector_graphics_codec.dart';

import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

Widget _app(Widget child, {double text = 1}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(text)),
      child: Scaffold(backgroundColor: Colors.white, body: child),
    ),
  ),
);

Widget _kit() => RiderBlueTop(
  child: SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 80),
        const RiderPageTitle(
          title: 'Account',
          subtitle: 'Your profile and account settings.',
          sticker: RiderSticker.person,
        ),
        const SizedBox(height: 16),
        RiderRowCard(
          children: [
            RiderRow(
              sticker: RiderSticker.lock,
              title: 'Privacy',
              onTap: () {},
            ),
            RiderRow(
              sticker: RiderSticker.globe,
              title: 'Language',
              value: 'English',
              onTap: () {},
            ),
            const RiderRow(
              sticker: RiderSticker.mail,
              title: 'Email',
              subtitle: 'Not added',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: RiderSegments(
            labels: const ['Upcoming', 'Past'],
            selected: 0,
            onSelected: (_) {},
          ),
        ),
        RiderThinRow(
          icon: const RiderSearchMark(),
          title: 'Terms',
          onTap: () {},
        ),
        const SizedBox(height: 12),
        for (final kind in RiderButtonKind.values)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: RiderRoundButton(
              label: 'Confirm',
              kind: kind,
              onPressed: () {},
            ),
          ),
        const Center(child: RiderBluePill('Previously used')),
        const SizedBox(height: 8),
        Wrap(
          children: [
            for (final s in RiderSticker.values) RiderStickerIcon(s, size: 36),
          ],
        ),
      ],
    ),
  ),
);

/// Everything a drawing asks the painter to do, by name.
class _Asked implements VectorGraphicsCodecListener {
  final _calls = <Symbol>[];
  Iterable<Symbol> of(Symbol name) => _calls.where((c) => c == name);

  @override
  void noSuchMethod(Invocation call) => _calls.add(call.memberName);
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('every drawing is painted, and never with words flutter_svg may '
      'draw badly', (tester) async {
    phone(tester, width: 100, height: 100);
    const behind = Color(0xFFFF00FF);
    for (final asset in [
      for (final s in RiderSticker.values) s.asset,
      for (final p in RiderPicture.values) p.asset,
    ]) {
      final loader = SvgAssetLoader(asset);
      // What the app itself gives the painter for this drawing.
      final drawing = await tester.runAsync(
        () => svg.cache.putIfAbsent(
          loader.cacheKey(null),
          () => loader.loadBytes(null),
        ),
      );
      final asked = _Asked();
      const codec = VectorGraphicsCodec();
      var read = codec.decode(drawing!, asked);
      while (!read.complete) {
        read = codec.decode(drawing, asked, response: read);
      }
      expect(asked.of(#onDrawPath), isNotEmpty, reason: asset);
      expect(asked.of(#onTextConfig), isEmpty, reason: asset);
      expect(asked.of(#onDrawText), isEmpty, reason: asset);

      await tester.pumpWidget(
        ColoredBox(
          color: behind,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SvgPicture.asset(asset, key: ValueKey(asset)),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: asset);
      final at = await paintedPixels(tester);
      expect(
        [
          for (var x = 0.0; x < 100; x += 2)
            for (var y = 0.0; y < 100; y += 2) at(x, y),
        ].where((c) => c != behind),
        isNotEmpty,
        reason: '$asset paints nothing',
      );
    }
  });

  testWidgets('a row and a segment say what they are and take the tap', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    phone(tester);
    var taps = 0, chosen = 0;
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            RiderRowCard(
              children: [
                RiderRow(
                  sticker: RiderSticker.globe,
                  title: 'Language',
                  value: 'English',
                  onTap: () => taps++,
                ),
              ],
            ),
            RiderSegments(
              labels: const ['Upcoming', 'Past'],
              selected: chosen,
              onSelected: (i) => chosen = i,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Language'));
    await tester.tap(find.text('Past'));
    expect((taps, chosen), (1, 1));
    expect(
      tester.getSemantics(find.text('Language')),
      isSemantics(
        label: 'Language\nEnglish',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(tester.getSize(find.byType(RiderSegments)).height, 48);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('a button that is off or busy takes no tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            const RiderRoundButton(label: 'Off', onPressed: null),
            RiderRoundButton(
              label: 'Busy',
              busy: true,
              onPressed: () => taps++,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(RiderRoundButton).last, warnIfMissed: false);
    expect(taps, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  for (final (name, width, text) in [
    ('normal', 402.0, 1.0),
    ('large_text', 402.0, 1.6),
    ('320', 320.0, 1.0),
  ]) {
    testWidgets('the kit, $name', (tester) async {
      phone(tester, width: width, height: 1100);
      await tester.pumpWidget(_app(_kit(), text: text));
      await precacheDrawings(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/kit_$name.png'),
      );
    });
  }
}
