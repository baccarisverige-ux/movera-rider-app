import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';

/// Job C5 (row L-ADD-MONEY-KR-WRAP, 2026-12-22): "Add money for faster
/// pickup · 154,00 kr": the amount and its "kr" never part, at 320 and 390
/// wide, text 1.0, 2.0 and 3.12, in English, Swedish and French. Before
/// this job, French at 390 and 1.0 put "kr" on a line of its own.
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final width in const [320.0, 390.0]) {
    for (final text in const [1.0, 2.0, 3.12]) {
      testWidgets('$width wide, text $text: "154,00 kr" on one line', (
        tester,
      ) async {
        final faults = <String>[];
        for (final language in const ['en', 'sv', 'fr']) {
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = Size(width, 900);
          addTearDown(tester.view.reset);
          L10n.use(language);
          addTearDown(() => L10n.use('en'));
          await tester.pumpWidget(
            MaterialApp(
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
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: RaiseBidRow(
                    priceText: '154,00 kr',
                    steps: const [20, 40, 60],
                    stepLabel: (step) => '+$step kr',
                    onRaise: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final line = find
              .byType(RichText)
              .evaluate()
              .map((e) => e.renderObject! as RenderParagraph)
              .firstWhere((p) => p.text.toPlainText().contains('154'));
          final shown = line.text.toPlainText();
          final start = shown.indexOf('154');
          final tops = line
              .getBoxesForSelection(
                TextSelection(baseOffset: start, extentOffset: shown.length),
              )
              .map((b) => b.top.round())
              .toSet();
          if (tops.length > 1) faults.add('$language: "$shown" parts');
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }
}
