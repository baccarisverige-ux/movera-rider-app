import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

import '../applebar/applebar_base_shots_test.dart'
    show applebarMark, applebarWait;

/// PLANRIDE-CHOOSE-MAP-BAR (Fable method, parts 2 and 3): measurement page
/// only, no app code. The light keyboard opens over one candidate grey at a
/// time: a 40 pt bar of that grey sits on the keyboard and the same grey
/// fills everything behind it down to the screen bottom (one surface). The
/// workflow screenshots each state and samples the bar against the
/// keyboard sheet, so the colour and the sheet dimensions are read, not
/// guessed.
const candidates = <int>[
  0xFFE2E4E6, // today
  0xFFDADCE0, // owner phone sample (keyboard body)
  0xFFD5D7DB,
  0xFFD1D3D9,
  0xFFDEE0E3,
  0xFFCED1D6,
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('MAPBAR keyboard measurement', (t) async {
    final grey = ValueNotifier<int>(candidates.first);
    final radius = ValueNotifier<double>(0);
    final rim = ValueNotifier<bool>(false);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ValueListenableBuilder<int>(
          valueListenable: grey,
          builder: (context, g, _) => Scaffold(
            backgroundColor: Color(g),
            body: Column(
              children: [
                Expanded(
                  child: ColoredBox(
                    color: Colors.white,
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: TextField(
                          autofocus: true,
                          keyboardAppearance: MoveraKeyboard.appearance,
                          autocorrect: MoveraKeyboard.autocorrect,
                          enableSuggestions: MoveraKeyboard.enableSuggestions,
                          textInputAction: MoveraKeyboard.action,
                        ),
                      ),
                    ),
                  ),
                ),
                // White behind the bar's top corners so shape (b) shows.
                ColoredBox(
                  color: Colors.white,
                  child: SizedBox(
                    key: const ValueKey('mapbar-measure-bar'),
                    height: 40,
                    width: double.infinity,
                    child: ValueListenableBuilder<double>(
                      valueListenable: radius,
                      builder: (context, r, _) => DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(g),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(r),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await applebarWait(t, 4000);
    for (final c in candidates) {
      grey.value = c;
      await applebarWait(t, 1500);
      final ctx = t.element(find.byType(Scaffold));
      final m = MediaQuery.of(ctx);
      final bar = t.getRect(find.byKey(const ValueKey('mapbar-measure-bar')));
      final hex = c.toRadixString(16).substring(2).toUpperCase();
      // ignore: avoid_print
      print(
        'MAPBAR_NUMBERS $hex screen ${m.size.width}x${m.size.height} '
        'dpr ${m.devicePixelRatio} inset ${m.viewInsets.bottom} '
        'barTop ${bar.top} barBottom ${bar.bottom}',
      );
      await applebarMark('grey-$hex');
    }
    // Owner options with a measured grey and radius (--dart-define):
    // (a) flat bar, (b) bar with the keyboard's top shape, full width.
    const g = String.fromEnvironment('MAPBAR_GREY');
    const r = String.fromEnvironment('MAPBAR_RADIUS');
    if (g.isNotEmpty) {
      grey.value = int.parse('FF$g', radix: 16);
      final rr = double.tryParse(r) ?? 0;
      for (final (name, rad, withRim) in [
        ('a-flat', 0.0, false),
        ('b-shape', rr, false),
        ('c-rim', rr, true),
      ]) {
        radius.value = rad;
        rim.value = withRim;
        await applebarWait(t, 1500);
        // ignore: avoid_print
        print('MAPBAR_NUMBERS option-$name grey $g radius $rad');
        await applebarMark('option-$name');
      }
    }
  });
}
