import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' as package;
import 'package:intl/date_time_patterns.dart' as package;
import 'package:intl/intl.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Web size (L-RIDER-WEB-SIZE, 2026-12-22): the app uses the date words
/// Flutter already carries for its calendar. intl's own file has them a
/// second time, for about 120 languages, so the app never loads that file
/// (tool/tests/test_date_words_once.py).
void main() {
  tearDown(() {
    L10n.use('en');
    Intl.defaultLocale = null;
    Intl.systemLocale = 'en_US';
  });

  test('English, French and Swedish are the same as in package:intl', () {
    L10n.use('sv');
    final symbols = package.dateTimeSymbolMap();
    final patterns = package.dateTimePatternMap();
    for (final code in L10n.codes) {
      expect(
        DateFormat('y', code).dateSymbols.serializeToMap(),
        symbols[code]!.serializeToMap(),
        reason: code,
      );
      // jz (a time zone's name) is never shown and differs in Swedish.
      for (final MapEntry(:key, :value) in patterns[code]!.entries) {
        if (key == 'jz') continue;
        expect(DateFormat(key, code).pattern, value, reason: '$code $key');
      }
    }
  });

  test('every date form of the app, in every language', () {
    final at = DateTime(2026, 10, 5, 14, 5);
    List<String> said(String code) {
      L10n.use(code);
      return [
        for (final form in [
          'd MMM yyyy',
          'EEE, d MMM y',
          'EEE, d MMMM',
          'd MMMM',
          'MMMM y',
          'yMd',
          'yMMMd',
        ])
          L10n.formatDate(at, form),
        DateFormat('HH:mm').format(at),
        DateFormat.yMMMd(code).add_Hm().format(at),
        DateFormat.yMMMM(code).format(at),
      ];
    }

    expect(said('en'), [
      '5 Oct 2026',
      'Mon, 5 Oct 2026',
      'Mon, 5 October',
      '5 October',
      'October 2026',
      '10/5/2026',
      'Oct 5, 2026',
      '14:05',
      'Oct 5, 2026 14:05',
      'October 2026',
    ]);
    expect(said('fr'), [
      '5 oct. 2026',
      'lun., 5 oct. 2026',
      'lun., 5 octobre',
      '5 octobre',
      'octobre 2026',
      '05/10/2026',
      '5 oct. 2026',
      '14:05',
      '5 oct. 2026 14:05',
      'octobre 2026',
    ]);
    expect(said('sv'), [
      '5 okt. 2026',
      'mån, 5 okt. 2026',
      'mån, 5 oktober',
      '5 oktober',
      'oktober 2026',
      '2026-10-05',
      '5 okt. 2026',
      '14:05',
      '5 okt. 2026 14:05',
      'oktober 2026',
    ]);
  });

  for (final phone in [const Locale('de', 'DE'), const Locale('ar', 'EG')]) {
    testWidgets('a phone in ${phone.languageCode} still shows dates', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [phone];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      Intl.systemLocale = '$phone';
      final at = DateTime(2026, 10, 5, 14, 5);
      L10n.use('en');
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Column(
              children: [
                Text(L10n.formatDate(at, 'd MMMM')),
                Text(
                  DateFormat.yMMMM(
                    Localizations.localeOf(context).toLanguageTag(),
                  ).format(at),
                ),
                // Written without a language, as the pickup time is.
                Text(DateFormat('HH:mm', null).format(at), key: const Key('t')),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('5 October'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('t'))).data, isNotEmpty);
    });
  }
}
