import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details/ride_details_style.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';

/// Row L-DETAILS-LABEL-BREAKS (2026-12-22): in Ride details at 320 wide and
/// text 2.0, "Payment" and "Faster pickup" broke inside the word (the label
/// has a third of the row). A label that does not fit takes its own line,
/// the value under it; no label breaks inside a word. At normal text the
/// rows stay as they are (label and value side by side).
const _rows = [
  'ride-details-price',
  'ride-details-payment',
  'ride-details-faster-pickup',
];

Future<void> _pump(WidgetTester t, double width, double text, String lang) {
  t.view
    ..physicalSize = Size(width, 844)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  L10n.use(lang);
  addTearDown(() => L10n.use('en'));
  return t.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: Size(width, 844),
        textScaler: TextScaler.linear(text),
      ),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: RideDetailsSheet(
              pickupAddress: 'Klockarvägen 37',
              destinationAddress: 'Klockarvägen 37',
              stops: const [],
              rideType: 'Movera',
              price: 108,
              paymentMethod: 'cash',
              notes: RideNotes.empty,
              allowCancel: true,
              onCancelTrip: () {},
              onChangePayment: () {},
              onFasterPickup: () {},
            ),
          ),
        ),
      ),
    ),
  );
}

/// The label of a row: its first text (the value comes after it).
RenderParagraph _label(WidgetTester t, String row) =>
    t
            .renderObjectList(
              find.descendant(
                of: find.byKey(ValueKey(row)),
                matching: find.byType(RichText),
              ),
            )
            .first
        as RenderParagraph;

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final width in const [320.0, 375.0]) {
    for (final lang in const ['en', 'sv', 'fr']) {
      for (final text in const [2.0, 3.12]) {
        testWidgets('$width $lang text $text: no label breaks inside a word', (
          t,
        ) async {
          await _pump(t, width, text, lang);
          await t.pump();
          expect(t.takeException(), isNull);
          for (final row in _rows) {
            final label = _label(t, row);
            final words = label.text.toPlainText();
            final rect = MatrixUtils.transformRect(
              label.getTransformTo(null),
              Offset.zero & label.size,
            );
            final faults = textFaults(t)
                .where((f) => f.text == words.trim())
                .where((f) => (f.rect.center - rect.center).distance < 1)
                .toList();
            expect(faults, isEmpty, reason: '$row "$words"');
            // The value never covers the label.
            final texts = t
                .renderObjectList(
                  find.descendant(
                    of: find.byKey(ValueKey(row)),
                    matching: find.byType(RichText),
                  ),
                )
                .cast<RenderParagraph>()
                .toList();
            if (texts.length > 1) {
              final value = MatrixUtils.transformRect(
                texts[1].getTransformTo(null),
                Offset.zero & texts[1].size,
              );
              final both = rect.intersect(value);
              expect(
                both.width <= 0 || both.height <= 0,
                isTrue,
                reason: '$row: the value covers the label',
              );
            }
          }
        });
      }
    }
  }

  for (final lang in const ['en', 'sv', 'fr']) {
    testWidgets(
      '375 $lang text 1.0: the rows as before, label and value side by side',
      (t) async {
        await _pump(t, 375, 1, lang);
        await t.pump();
        for (final row in _rows) {
          // (fr "Prise en charge plus rapide" already wraps between its
          // words here, 57 high: that stays.)
          final box = t.getRect(find.byKey(ValueKey(row)));
          expect(
            box.height,
            greaterThanOrEqualTo(RideDetailsStyle.rowHeight - 0.5),
            reason: row,
          );
          final texts = t
              .renderObjectList(
                find.descendant(
                  of: find.byKey(ValueKey(row)),
                  matching: find.byType(RichText),
                ),
              )
              .cast<RenderParagraph>()
              .toList();
          final tops = {
            for (final p in texts.take(2))
              MatrixUtils.transformRect(
                p.getTransformTo(null),
                Offset.zero & p.size,
              ).center.dy.round(),
          };
          expect(
            tops,
            hasLength(1),
            reason: '$row: label and value side by side',
          );
        }
      },
    );
  }
}
