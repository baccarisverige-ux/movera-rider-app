import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';

/// Row L-WHERE-TO-LARGE-TEXT (2026-12-22): the "Where to?" box on Home had
/// a fixed height, so at large text its words were cut. From text 1.6 the
/// box grows with its words and "Later" goes under them when it does not
/// fit beside them; from 1.0 to 1.5 the box is the design's (60 of 402 high,
/// at least 48, "Later" on the right; new rider design 2027-01-02). On 320x568, 375x667 and 390x844, in English,
/// Swedish and French, with "Where to?" and with an address.
const _phones = [Size(320, 568), Size(375, 667), Size(390, 844)];
const _address = 'Drottninggatan 108, 113 60 Stockholm';

/// The box at normal text.
double _high(Size phone) => math.max(48, 60 * phone.width / 402);

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _pump(
  WidgetTester t,
  Size phone,
  double text,
  String language,
  String? address,
) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = phone;
  addTearDown(t.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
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
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              // A parent with a height (as Home's sheet): the box takes
              // the height its words need, not the parent's.
              child: Align(
                alignment: Alignment.topCenter,
                child: WhereToCard(
                  destinationAddress: address,
                  onDestinationTap: () {},
                  onOpenSchedule: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

Rect _rect(WidgetTester t, Finder f) => t.getRect(f);

/// The box's drawn shape (its white with its round ends), on the screen.
RRect _shape(WidgetTester t) {
  final box0 = find
      .descendant(
        of: find.byType(WhereToCard),
        matching: find.byType(DecoratedBox),
      )
      .first;
  final box = t.getRect(box0);
  final decoration = t.widget<DecoratedBox>(box0).decoration as BoxDecoration;
  return decoration.borderRadius!.resolve(TextDirection.ltr).toRRect(box);
}

/// The corners of [rect] the round ends of [shape] cut off (1 pt allowed).
List<Offset> _cutCorners(RRect shape, Rect rect) => [
  for (final p in [
    rect.topLeft + const Offset(1, 1),
    rect.topRight + const Offset(-1, 1),
    rect.bottomLeft + const Offset(1, -1),
    rect.bottomRight + const Offset(-1, -1),
  ])
    if (!shape.contains(p)) p,
];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final phone in _phones) {
    for (final language in const ['en', 'sv', 'fr']) {
      for (final address in const [null, _address]) {
        final what = address == null ? 'Where to' : 'an address';
        final at = '${phone.width.round()}x${phone.height.round()} $language';

        for (final text in const [2.0, 3.12]) {
          testWidgets('$at text $text, $what: every word whole, Later usable', (
            t,
          ) async {
            await _pump(t, phone, text, language, address);
            expect(t.takeException(), isNull);
            // At 3.12 one street name ("Drottninggatan", 14 letters) is
            // wider than the whole line on these phones: it can only break.
            // That is the one fault allowed there; at 2.0 none is.
            final faults = textFaults(
              t,
            ).where((f) => !(text > 3 && f.kind == 'split' && address != null));
            expect(faults, isEmpty);
            expect(controlFault(t, _key('home-where-to')), isNull);
            expect(controlFault(t, _key('home-schedule-later')), isNull);
            final words = _rect(t, _key('home-where-to'));
            final later = _rect(t, _key('home-schedule-later'));
            final card = _rect(t, find.byType(WhereToCard));
            final content = words.expandToInclude(later);
            expect(
              card.height,
              lessThanOrEqualTo(
                math.max(_high(phone), content.height + ResSize.h * 8 + 2),
              ),
              reason: 'as high as its words, no more',
            );
            // Nothing is cut by the round ends: the "Later" pill and the
            // words stand inside the box.
            final shape = _shape(t);
            final pill = t.getRect(
              find.descendant(
                of: _key('home-schedule-later'),
                matching: find.byType(HomeCalendar),
              ),
            );
            final wordsText = t.getRect(
              find
                  .descendant(
                    of: _key('home-where-to'),
                    matching: find.byType(RichText),
                  )
                  .last,
            );
            expect(_cutCorners(shape, pill), isEmpty, reason: 'Later pill');
            expect(_cutCorners(shape, wordsText), isEmpty, reason: 'words');
            expect(
              words.intersect(later).isEmpty ||
                  words.intersect(later).width <= 0 ||
                  words.intersect(later).height <= 0,
              isTrue,
              reason: 'the two tap areas do not cover each other',
            );
          });
        }

        for (final text in const [1.0, 1.3, 1.5]) {
          testWidgets('$at text $text, $what: the box of the design', (
            t,
          ) async {
            await _pump(t, phone, text, language, address);
            expect(t.takeException(), isNull);
            final card = _rect(t, find.byType(WhereToCard));
            expect(card.height, closeTo(_high(phone), 0.01));
            final words = _rect(t, _key('home-where-to'));
            final later = _rect(t, _key('home-schedule-later'));
            expect(later.left, greaterThanOrEqualTo(words.right - 0.01));
            expect(later.top, closeTo(card.top, 1));
            expect(words.height, closeTo(card.height, 2));
          });
        }
      }
    }
  }
}
