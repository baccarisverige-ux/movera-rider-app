import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';

/// Plan job 17 (owner 2026-12-22): the game card on the search screen has
/// the new picture, the name "Movera Race" and the new text. Nothing else
/// about the cards changes.
const _texts = {
  'sv': 'Väj för bilarna och ta M-mynten.',
  'fr': 'Évitez les voitures et attrapez les pièces M.',
  'en': 'Dodge the cars and take the M coins.',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final MapEntry(key: lang, value: text) in _texts.entries) {
    testWidgets('$lang: Movera Race and the new text on the card', (
      tester,
    ) async {
      // The game card in front, the others behind it.
      final all = const SearchingSheetSettings().shown;
      final cards = [
        ...all.where((c) => c.id == 'game'),
        ...all.where((c) => c.id != 'game'),
      ];
      String? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: SearchingCardStack(
                  cards: cards,
                  lang: lang,
                  onAction: (id) => tapped = id,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Movera Race'), findsOneWidget);
      expect(find.text(text), findsOneWidget);
      expect(find.textContaining('Movera Park'), findsNothing);
      // As before: the same button does the same.
      const button = {'sv': 'Spela', 'fr': 'Jouer', 'en': 'Play'};
      await tester.tap(find.text(button[lang]!));
      expect(tapped, 'game');
    });
  }

  // Owner 2026-12-25 (SPEC-DRIVER-HERE.md point 16): the four approved
  // drawings, all 1104 x 530; the race on its night-blue road.
  testWidgets('the new picture: a night-blue road, the size of the others', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final id in ['game', 'safety', 'payment', 'places']) {
        final drawing = await vg.loadPicture(
          SvgAssetLoader(SearchingCardStack.builtInImages[id]!),
          null,
        );
        expect(drawing.size, const Size(1104, 530), reason: id);
        if (id != 'game') continue;
        final image = await drawing.picture.toImage(1104, 530);
        final pixels = (await image.toByteData())!;
        // Beside the car, low in the middle: the road.
        final at = (350 * 1104 + 455) * 4;
        final rgb = [for (var i = 0; i < 3; i++) pixels.getUint8(at + i)];
        for (final part in rgb) {
          expect(part, inInclusiveRange(40, 130), reason: '$rgb');
        }
      }
    });
  });

  test('the other cards and the order stay', () {
    const s = SearchingSheetSettings();
    expect(s.shown.map((c) => c.id), ['safety', 'payment', 'places', 'game']);
    expect(s.shown.first.titleIn('en'), 'Your safety');
    expect(s.gameOn, isTrue);
  });
}
