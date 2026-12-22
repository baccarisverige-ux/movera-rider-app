import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/movera_balance_section.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_badge.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_tab_header.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';

/// Job C7 (2026-12-22): a fixed height never cuts a text. At 320 wide, in
/// English, Swedish and French, at text 1.0, 1.6, 2.0 and 3.12.
class _Confirmer implements CardActionConfirmer {
  @override
  Future<CardActionResult> confirm(String id) async =>
      const CardActionSucceeded();
}

CardDebtPayer _payer() => CardDebtPayer(
  api: ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient((r) async => http.Response('{}', 500)),
  ),
  confirmer: _Confirmer(),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required String language,
  required double text,
  double width = 320,
}) async {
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
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pump();
}

/// "50,00 kr", "1 234,50 kr": the number and its "kr".
final _amount = RegExp(r'-?\d[\d \u00A0]*(?:[.,]\d+)?[ \u00A0]kr');

/// Amounts on the screen that leave one line or lose a letter.
List<String> _amountFaults(WidgetTester tester) {
  final faults = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize) continue;
    final text = box.text.toPlainText(includePlaceholders: false);
    for (final match in _amount.allMatches(text)) {
      if (box.didExceedMaxLines) {
        faults.add('dots "${match[0]}" in "$text"');
        continue;
      }
      final tops = box
          .getBoxesForSelection(
            TextSelection(baseOffset: match.start, extentOffset: match.end),
          )
          .map((b) => b.top.round())
          .toSet();
      if (tops.length > 1) faults.add('two lines "${match[0]}" in "$text"');
    }
  }
  return faults;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  // (a) The debt row's "Pay now" (a 32 pt pill) inside the balance card:
  // 20 pt page margin and 16 pt card padding on each side.
  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('(a) debt row "Pay now" whole at 320, text $text', (
      tester,
    ) async {
      final faults = <String>[];
      for (final language in const ['en', 'sv', 'fr']) {
        final errors = await collectFlutterErrors(() async {
          await _pump(
            tester,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: CardDebtBalanceRow(
                debt: CardDebt(
                  tripId: 'trp_1',
                  amount: const Money(17900, 'SEK'),
                  status: CardDebtStatus.open,
                  createdAt: DateTime.utc(2026, 12, 10, 8),
                ),
                payer: _payer(),
                walletMethod: null,
                savedCardId: 'pm_card_1',
                savedCardName: 'VISA •••• 4242',
                onPaid: () {},
              ),
            ),
            language: language,
            text: text,
          );
          final pay = find.byKey(const ValueKey('card-debt-balance-pay-trp_1'));
          final fault = controlFault(tester, pay);
          if (fault != null) faults.add('$language: Pay now $fault');
          for (final f in faultsIn(tester, pay)) {
            faults.add('$language: Pay now $f');
          }
        });
        for (final e in errors) {
          faults.add('$language: ${e.split('\n').first}');
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  // (d) The reader (17:50): at 320 above 2.0 a real balance broke inside
  // "kr" ("50,00 k/r" at 2.76). The Wallet tab card (20 pt page margin)
  // and the Payment page's line, with 50,00 kr and "You owe 35,00 kr".
  for (final text in const [1.0, 1.6, 2.0, 2.4, 2.76, 3.12]) {
    testWidgets('(d) a real balance stays on one line at 320, text $text', (
      tester,
    ) async {
      final faults = <String>[];
      for (final language in const ['en', 'sv', 'fr']) {
        for (final minor in const [5000, -3500, 123450]) {
          for (final walletTab in const [true, false]) {
            final where =
                '$language ${walletTab ? 'wallet' : 'payment'} '
                '$minor';
            final section = MoveraBalanceSection(
              walletTab: walletTab,
              showHeading: !walletTab,
              balance: Money(minor, 'SEK'),
              walletFirst: true,
              onWalletFirstChanged: (_) {},
              paidWith: 'Visa •••• 4242',
              onAddVoucher: () {},
            );
            final errors = await collectFlutterErrors(() async {
              await _pump(
                tester,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: walletTab ? WalletTabCard(child: section) : section,
                ),
                language: language,
                text: text,
              );
              for (final f in _amountFaults(tester)) {
                faults.add('$where: $f');
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
          }
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  // (d) H's NO (19:28): from text 1.6 the amount sat in a WidgetSpan, and
  // Flutter scales a WidgetSpan's child by the text size too: "50,00 kr"
  // stood about 1.6 (2.0) times bigger than "Movera credit:". The amount is
  // never taller than its words; where it fits, it is as tall as they are.
  for (final text in const [1.6, 2.0, 2.4, 3.12]) {
    for (final width in const [320.0, 390.0]) {
      testWidgets('(d) the amount is the size of its words, text $text, '
          '$width', (tester) async {
        final faults = <String>[];
        for (final language in const ['en', 'sv', 'fr']) {
          for (final walletTab in const [true, false]) {
            final section = MoveraBalanceSection(
              walletTab: walletTab,
              showHeading: !walletTab,
              balance: const Money(5000, 'SEK'),
              walletFirst: true,
              onWalletFirstChanged: (_) {},
              paidWith: 'Visa •••• 4242',
              onAddVoucher: () {},
            );
            await _pump(
              tester,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: walletTab ? WalletTabCard(child: section) : section,
              ),
              language: language,
              text: text,
              width: width,
            );
            final line = find.byKey(const ValueKey('movera-credit-line'));
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: line, matching: find.byType(RichText)).first,
            );
            final all = paragraph.text.toPlainText();
            final amount = find.descendant(
              of: line,
              matching: find.byWidgetPredicate(
                (w) => w is RichText && _amount.hasMatch(w.text.toPlainText()),
              ),
            );
            if (amount.evaluate().isEmpty) {
              faults.add(
                '$language ${walletTab ? 'wallet' : 'payment'}: '
                'no amount of its own in "$all"',
              );
              continue;
            }
            final words = paragraph
                .getBoxesForSelection(
                  TextSelection(
                    baseOffset: 0,
                    extentOffset: !all.contains('\uFFFC')
                        ? all.length
                        : all.indexOf('\uFFFC'),
                  ),
                )
                .map((b) => b.toRect().height)
                .reduce((a, b) => a > b ? a : b);
            // Drawn size on the screen (after every scaling).
            final drawn = tester.getRect(amount.last).height;
            final where = '$language ${walletTab ? 'wallet' : 'payment'}';
            if (drawn > words * 1.1) {
              faults.add(
                '$where: amount ${drawn.toStringAsFixed(1)} pt '
                'high, its words ${words.toStringAsFixed(1)} pt',
              );
            }
            final fits = width == 390 && text <= 2.0;
            if (fits && drawn < words * 0.9) {
              faults.add(
                '$where: amount made smaller though it fits '
                '(${drawn.toStringAsFixed(1)} < '
                '${words.toStringAsFixed(1)})',
              );
            }
          }
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }

  // The ride badge (session A 18:45): the chosen ride's word is whole
  // inside its pill at 2.0 and 3.12; the pill may grow, never "…"; made
  // smaller only when it is wider than the card. The card's inside on 320
  // is about 254 pt. Up to 1.5 the badge is as before (held at 1.3).
  for (final text in const [1.0, 1.3, 1.6, 2.0, 3.12]) {
    testWidgets('ride badge word whole at 320, text $text', (tester) async {
      const room = 254.0;
      final faults = <String>[];
      for (final language in const ['en', 'sv', 'fr']) {
        L10n.use(language);
        final words = [
          L10n.current.rideSortFastest,
          L10n.current.rideSortRecommended,
          L10n.current.rideSortRecommended.toUpperCase(),
        ];
        for (final word in words) {
          final where = '$language "$word"';
          final errors = await collectFlutterErrors(() async {
            await _pump(
              tester,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 33),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: RideBadge(
                    word: word,
                    colour: const Color(0xFFEDEDED),
                    always: true,
                    variant: RideBadgeVariant.line,
                  ),
                ),
              ),
              language: language,
              text: text,
            );
            final shown = find.text(word);
            final paragraph = tester.renderObject<RenderParagraph>(shown);
            final grown = paragraph.textScaler.scale(1);
            if (text < 1.6) {
              // As before: held at 1.3.
              if (grown != (text < 1.3 ? text : 1.3)) {
                faults.add('$where: changed below 1.6 ($grown)');
              }
              return;
            }
            if (paragraph.didExceedMaxLines) faults.add('$where: ends in "…"');
            for (final f in faultsIn(tester, shown)) {
              faults.add('$where: $f');
            }
            if (grown < text) faults.add('$where: held at $grown');
            final drawn = tester.getRect(shown).width;
            final natural = paragraph.size.width;
            // Smaller than its own size only when it would be wider than
            // the card's inside.
            if (drawn < natural - 0.5 && natural < room - 20) {
              faults.add('$where: made smaller without need');
            }
          });
          for (final e in errors) {
            faults.add('$where: ${e.split('\n').first}');
          }
        }
      }
      L10n.use('en');
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
