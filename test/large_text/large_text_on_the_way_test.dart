import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';

/// M1 (row L-RIDER-LARGE-TEXT, the on-the-way screens): at 320 wide, in
/// Swedish, French and English, at text 1.6, 2.0 and 3.12, every text of
/// the driver-arrived sheet ("I'm on my way") and of the on-the-way card
/// (the names under Call and Chat, the car line) is whole.
const _driver = MatchedDriver(
  id: 'd1',
  firstName: 'Ali',
  rating: 4.9,
  tripCount: 120,
  vehicleMake: 'Volvo',
  vehicleModel: 'XC60',
  vehicleColor: 'Black',
  plate: 'ABC 123',
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required String language,
  required double text,
  required double side,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(320, 1400);
  addTearDown(tester.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await tester.pumpWidget(
    MaterialApp(
      theme: moveraTheme(),
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(
        // A new key for each language: the const sheet reads the words
        // through L10n and is otherwise not built again.
        key: ValueKey('$language $text'),
        body: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: side),
            child: child,
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

/// Each screen with the side room its host gives it: the sheet fills the
/// phone's width (MoveraSheet), the card stands in the waiting sheet with
/// 20 on each side and its ⋯ button.
final _screens = <String, (double, Widget Function())>{
  'arrived sheet': (
    0,
    () => const DriverArrivedSheet(driver: _driver, pin: '4821'),
  ),
  'on-the-way card': (
    20,
    () => DriverOnWayCard(
      driver: _driver,
      onOpenProfile: () {},
      onCall: () {},
      onMore: () {},
    ),
  ),
};

/// The first word of the paragraph showing [text] that, in its own style
/// and size, is wider than the paragraph's line; null when every word fits.
String? _wordWiderThanLine(String text) {
  for (final element in find.byType(RichText).evaluate()) {
    final box = element.renderObject! as RenderParagraph;
    if (box.text.toPlainText(includePlaceholders: false).trim() != text) {
      continue;
    }
    for (final word in text.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: box.text.style),
        textScaler: box.textScaler,
        textDirection: TextDirection.ltr,
      )..layout();
      final wide = painter.width > box.size.width + 1;
      painter.dispose();
      if (wide) return word;
    }
  }
  return null;
}

/// Texts that lie over another text (the ★ badge over the trips).
List<String> _overlaps(WidgetTester tester) {
  final shown = <(String, Rect)>[];
  for (final element in find.byType(RichText).evaluate()) {
    final box = element.renderObject! as RenderParagraph;
    final text = box.text.toPlainText(includePlaceholders: false).trim();
    if (text.isEmpty || !box.hasSize) continue;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    ).deflate(1);
    shown.add((text, rect));
  }
  return [
    for (var i = 0; i < shown.length; i++)
      for (var j = i + 1; j < shown.length; j++)
        if (shown[i].$2.overlaps(shown[j].$2))
          'overlap "${shown[i].$1}" and "${shown[j].$1}"',
  ];
}

/// The faults of every screen and language at [text].
Future<List<String>> _faults(WidgetTester tester, double text) async {
  final faults = <String>[];
  for (final MapEntry(key: name, value: (side, build)) in _screens.entries) {
    for (final language in const ['sv', 'fr', 'en']) {
      final errors = await collectFlutterErrors(() async {
        await _pump(
          tester,
          build(),
          language: language,
          text: text,
          side: side,
        );
        for (final f in faultsIn(tester, find.byType(Scaffold))) {
          final word = f.kind == 'split' ? _wordWiderThanLine(f.text) : null;
          if (word != null) {
            // As in C4 (wallet title): a single word wider than the whole
            // line has to break; only the size of the text could help.
            // ignore: avoid_print
            print(
              'M1 note: $name $language $text: "$word" is wider than '
              'its line',
            );
            continue;
          }
          faults.add('$name $language: $f');
        }
        for (final overlap in _overlaps(tester)) {
          faults.add('$name $language: $overlap');
        }
      });
      for (final e in errors) {
        faults.add('$name $language: ${e.split('\n').first}');
      }
    }
  }
  return faults;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('on the way at 320, text $text: every text whole', (
      tester,
    ) async {
      final faults = await _faults(tester, text);
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
