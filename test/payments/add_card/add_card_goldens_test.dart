import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_method_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../../ride_selection/real_fonts.dart';
import '../payment_screen_fakes.dart';
import 'add_card_fakes.dart';
import 'add_card_stand_in.dart';

/// Payment screens D-3 beside the owner's pictures: 1n (Your cards), 1c /
/// 1d / 1j (no saved cards: the same page, card only, Fable Q2), 2c
/// (Android), Cc (Add card pop-up), Aa / Ab (card sheet, remove dialog, from
/// 1n), and Add card v2 on iPhone and Android, keyboard closed and open. The
/// card field is the test stand-in (Fable Q4): Stripe's native form does not
/// draw in tests.
Future<void> _pump(WidgetTester tester, Widget page, {Size? size}) async {
  tester.view.physicalSize = size ?? const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

AddPaymentMethodPage _method(List<SavedCard> saved) => AddPaymentMethodPage(
  cards: SavedCardsController(store: MemorySavedCardsStore(saved)),
  openAddCard: (_) async => false,
  openLegal: (_, _) {},
  clock: () => paymentNow,
);

Future<void> _withPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  const expiredMc = SavedCard(
    id: 'pm_mc',
    brand: 'mastercard',
    last4: '5555',
    expMonth: 11,
    expYear: 2026,
    holder: '',
  );

  testWidgets('golden 1n: Your cards (expired Mastercard) + Add new', (
    tester,
  ) async {
    await _withPlatform(TargetPlatform.iOS, () async {
      await _pump(tester, _method(const [expiredMc]));
      await expectLater(
        find.byType(AddPaymentMethodPage),
        matchesGoldenFile('../goldens/add_1n_your_cards_iphone.png'),
      );
    });
  });

  for (final (name, platform) in [
    ('1c_iphone', TargetPlatform.iOS),
    ('2c_android', TargetPlatform.android),
  ]) {
    testWidgets('golden $name: no saved cards (also 1d / 1j: card only)', (
      tester,
    ) async {
      await _withPlatform(platform, () async {
        await _pump(tester, _method(const []));
        await expectLater(
          find.byType(AddPaymentMethodPage),
          matchesGoldenFile('../goldens/add_$name.png'),
        );
      });
    });
  }

  testWidgets('golden Cc: the Add card pop-up', (tester) async {
    await _withPlatform(TargetPlatform.iOS, () async {
      await _pump(tester, _method(const []));
      await tester.tap(find.byKey(const ValueKey('add-method-card')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/add_Cc_iphone.png'),
      );
    });
  });

  testWidgets('golden Aa / Ab: card sheet and remove dialog (from 1n)', (
    tester,
  ) async {
    await _withPlatform(TargetPlatform.iOS, () async {
      await _pump(tester, _method(const [visa]));
      await tester.tap(find.byKey(const ValueKey('your-card-pm_visa')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/add_Aa_iphone.png'),
      );
      await tester.tap(find.byKey(const ValueKey('card-detail-remove')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/add_Ab_iphone.png'),
      );
    });
  });

  for (final (name, platform, keyboard) in [
    ('v2_iphone', TargetPlatform.iOS, 0.0),
    ('v2_android', TargetPlatform.android, 0.0),
    ('v2_iphone_keyboard', TargetPlatform.iOS, 336.0),
    ('v2_android_keyboard', TargetPlatform.android, 336.0),
  ]) {
    testWidgets('golden Add card $name', (tester) async {
      await _withPlatform(platform, () async {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        final f = AddFlow();
        await _pump(
          tester,
          CardSetupPage(
            controller: f.controller(),
            cardInput: standInCardInput,
          ),
        );
        await expectLater(
          find.byType(CardSetupPage),
          matchesGoldenFile('../goldens/add_$name.png'),
        );
      });
    });
  }

  keyboardRule();
  noPartlyCoveredText();
}

/// D-3 keyboard rule (owner, 320 wide, text ×1.3, keyboard open): the button
/// sits above the keyboard and the card field is on screen; the 0 kr line
/// and the consent text are on screen or one scroll away (Stripe's own form
/// is 192 / 292 tall: see the D-3 report). The badge may be covered.
void keyboardRule() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('keyboard open at 320×568, text ×1.3 (${platform.name})', (
      tester,
    ) async {
      await _withPlatform(platform, () async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = const FakeViewPadding(bottom: 216);
        addTearDown(tester.view.reset);
        final f = AddFlow();
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.3,
              maxScaleFactor: 1.3,
              child: CardSetupPage(
                controller: f.controller(),
                cardInput: standInCardInput,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        const visible = Rect.fromLTWH(0, 0, 320, 568 - 216);
        bool inside(Finder f) {
          final r = tester.getRect(f);
          return r.top >= visible.top - 0.5 && r.bottom <= visible.bottom + 0.5;
        }

        expect(tester.takeException(), isNull, reason: 'no overflow');
        expect(inside(find.byKey(const ValueKey('add-card-submit'))), isTrue);
        expect(
          tester.getRect(find.byKey(const ValueKey('add-card-field'))).top <
              visible.bottom,
          isTrue,
        );
        for (final key in ['add-card-zero', 'add-card-consent']) {
          final line = find.byKey(ValueKey(key));
          await tester.ensureVisible(line);
          await tester.pumpAndSettle();
          final r = tester.getRect(line);
          final button = tester.getRect(
            find.byKey(const ValueKey('add-card-submit')),
          );
          expect(r.bottom <= button.top + 0.5, isTrue, reason: key);
        }
      });
    });
  }
}

/// Fable D-3 FIX 2: with the keyboard open no text is partly hidden by the
/// button (each text is fully above it or not on screen); the bottom note
/// and the badge are not drawn and come back when it closes; the field does
/// not move.
void noPartlyCoveredText() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final (size, scale, keyboard) in [
      (const Size(320, 568), 1.3, 216.0),
      (const Size(402, 874), 1.0, 336.0),
    ]) {
      testWidgets(
        'FIX 2: keyboard open ${size.width.toInt()}×${size.height.toInt()} ×$scale (${platform.name}): no text cut by the button',
        (tester) async {
          await _withPlatform(platform, () async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            // The long contract consent text (the real length).
            final f = AddFlow(consentText: null);
            final controller = f.controller();
            Future<void> pump() async {
              await tester.pumpWidget(
                MaterialApp(
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: MediaQuery.withClampedTextScaling(
                    minScaleFactor: scale,
                    maxScaleFactor: scale,
                    child: CardSetupPage(
                      key: const ValueKey('page'),
                      controller: controller,
                      cardInput: standInCardInput,
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
            }

            await pump();
            const pci = ValueKey('add-card-pci');
            expect(find.byKey(pci), findsOneWidget);
            final fieldClosed = tester.getRect(
              find.byKey(const ValueKey('add-card-field')),
            );
            tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
            await pump();
            expect(find.byKey(pci), findsNothing);
            expect(
              find.byKey(const ValueKey('stripe-badge-text')),
              findsNothing,
            );
            expect(
              tester.getRect(find.byKey(const ValueKey('add-card-field'))).top,
              fieldClosed.top,
              reason: 'the field does not move',
            );
            final button = tester.getRect(
              find.byKey(const ValueKey('add-card-submit')),
            );
            final inButton = find.descendant(
              of: find.byKey(const ValueKey('add-card-submit')),
              matching: find.byType(Text),
            );
            final cut = <String>[];
            for (final e in find.byType(Text).evaluate()) {
              if (inButton.evaluate().contains(e)) continue;
              final text = e.widget as Text;
              final r = tester.getRect(find.byWidget(text));
              final top = button.top - 8; // the pinned area starts here
              if (r.top < top - 0.5 && r.bottom > top + 0.5) {
                cut.add('${text.data ?? text.textSpan?.toPlainText()}');
              }
            }
            expect(cut, isEmpty, reason: 'partly hidden: $cut');
            // Job 15 (Fable): the grey box itself is never cut either.
            final zero = tester.getRect(
              find.byKey(const ValueKey('add-card-zero')),
            );
            final fold = button.top - 8;
            expect(
              zero.bottom <= fold + 0.5 || zero.top >= fold - 0.5,
              isTrue,
              reason: 'the box is cut: $zero at $fold',
            );
            tester.view.resetViewInsets();
            await pump();
            expect(find.byKey(pci), findsOneWidget, reason: 'back when closed');
          });
        },
      );
    }
  }
}
