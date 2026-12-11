import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../contracts/contract_fixtures.dart';

/// Lane B job 1 (contract 0.18.209 `contract.json#moveraCredit.labels`, tax
/// research 2026-12-11): Movera's part of a fare is a promotion paid by
/// Movera on behalf of the rider, part of the fare. It is never called a
/// bonus, a gift or driver pay, and no longer "Credit from Movera
/// (discount)". The app's texts are the contract's, word for word, in sv,
/// en and fr.
const _langs = ['sv', 'en', 'fr'];

/// The texts of the feature's l10n area, read as data (bytes).
Map<String, String> _area(String lang) => {
  for (final MapEntry(:key, :value)
      in (jsonDecode(
                utf8.decode(
                  File(
                    'lib/l10n/parts/movera_credit.$lang.arb',
                  ).readAsBytesSync(),
                ),
              )
              as Map<String, dynamic>)
          .entries)
    if (!key.startsWith('@')) key: value as String,
};

void main() {
  final texts =
      (contract['moveraCredit'] as Map<String, dynamic>)['texts']
          as Map<String, dynamic>;
  String contractText(String key, String lang) =>
      (texts[key] as Map<String, dynamic>)[lang] as String;

  test('the receipt rows and the long label are the contract\'s texts, '
      'word for word (sv, en, fr)', () {
    for (final lang in _langs) {
      final l10n = lookupAppLocalizations(Locale(lang));
      expect(
        l10n.receiptFareInclVat,
        contractText('receiptFare', lang),
        reason: lang,
      );
      expect(
        l10n.receiptMoveraPromotion,
        contractText('line', lang),
        reason: lang,
      );
      expect(
        l10n.receiptPaidToDriver,
        contractText('receiptPaidToDriver', lang),
        reason: lang,
      );
      expect(
        l10n.receiptMoveraPromotionNote('trp_1'),
        contractText('ledgerLine', lang).replaceAll('{trip}', 'trp_1'),
        reason: lang,
      );
    }
    final en = lookupAppLocalizations(const Locale('en'));
    expect(en.receiptFareInclVat, 'Fare incl. VAT');
    expect(en.receiptMoveraPromotion, 'Movera promotion');
    expect(en.receiptPaidToDriver, 'Paid to driver');
    expect(
      en.receiptMoveraPromotionNote('X'),
      'Promotion paid by Movera on behalf of the rider, part of the fare '
      'for trip X',
    );
  });

  test('no text of the feature says bonus, gift or the earlier wording '
      '(sv, en, fr)', () {
    final banned = [
      'bonus',
      'gift',
      'gåva',
      'cadeau',
      'credit from movera',
      'movera credits you',
      'discount from movera',
      'rabatt från movera',
      'remise de movera',
    ];
    for (final lang in _langs) {
      final area = _area(lang);
      expect(area.keys.toSet(), {
        'receiptFareInclVat',
        'receiptMoveraPromotion',
        'receiptPaidToDriver',
        'receiptMoveraPromotionNote',
        // Owner 2026-12-11 (contract moveraCredit.receiptNumber.texts.label).
        'receiptNumberLabel',
      }, reason: lang);
      final l10n = lookupAppLocalizations(Locale(lang));
      final shown = [
        ...area.values,
        // What the screens print, through gen-l10n.
        l10n.receiptFareInclVat,
        l10n.receiptMoveraPromotion,
        l10n.receiptPaidToDriver,
        l10n.receiptMoveraPromotionNote('trp_1'),
        l10n.receiptNumberLabel,
        // The trip screen's line and the wallet row reuse older texts.
        l10n.payDriverInCar('135,00 kr'),
        l10n.moveraWallet,
      ];
      for (final text in shown) {
        for (final word in banned) {
          expect(
            text.toLowerCase().contains(word),
            isFalse,
            reason: '$lang "$text" says "$word"',
          );
        }
      }
    }
  });

  test('the contract\'s own Movera texts never say bonus', () {
    for (final entry in texts.entries) {
      for (final lang in _langs) {
        expect(
          ((entry.value as Map)[lang] as String).toLowerCase(),
          isNot(contains('bonus')),
          reason: '${entry.key} $lang',
        );
      }
    }
  });
}
