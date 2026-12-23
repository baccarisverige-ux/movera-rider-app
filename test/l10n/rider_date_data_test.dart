// ignore_for_file: implementation_imports
import 'package:flutter_localizations/src/l10n/generated_date_localizations.dart'
    as flutter;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbols.dart';
import 'package:movera_rider/core/l10n/rider_date_data.g.dart';

/// L-WEB-DIET-DATES (as the driver app): the web file carries month and
/// weekday names only for the app's languages (en, fr, sv, and en_US,
/// intl's own default before a language is chosen), not for Flutter's
/// ~120. Each language's date data is exactly Flutter's own, so every
/// date the app writes stays the same; a Flutter update that changes one
/// turns this test red.
void main() {
  List<Object?> fields(DateSymbols s) => [
    s.NAME,
    s.ERAS,
    s.ERANAMES,
    s.NARROWMONTHS,
    s.STANDALONENARROWMONTHS,
    s.MONTHS,
    s.STANDALONEMONTHS,
    s.SHORTMONTHS,
    s.STANDALONESHORTMONTHS,
    s.WEEKDAYS,
    s.STANDALONEWEEKDAYS,
    s.SHORTWEEKDAYS,
    s.STANDALONESHORTWEEKDAYS,
    s.NARROWWEEKDAYS,
    s.STANDALONENARROWWEEKDAYS,
    s.SHORTQUARTERS,
    s.QUARTERS,
    s.AMPMS,
    s.DATEFORMATS,
    s.TIMEFORMATS,
    s.DATETIMEFORMATS,
    s.FIRSTDAYOFWEEK,
    s.WEEKENDRANGE,
    s.FIRSTWEEKCUTOFFDAY,
    s.ZERODIGIT,
  ];

  test('only the app\'s languages', () {
    expect(riderDateSymbols.keys.toSet(), {'en', 'en_US', 'fr', 'sv'});
    expect(riderDatePatterns.keys.toSet(), {'en', 'en_US', 'fr', 'sv'});
  });

  for (final code in ['en', 'en_US', 'fr', 'sv']) {
    test('$code: month and weekday names exactly Flutter\'s own', () {
      expect(
        fields(riderDateSymbols[code]!),
        fields(flutter.dateSymbols[code]!),
      );
    });

    test('$code: date patterns exactly Flutter\'s own', () {
      expect(riderDatePatterns[code], flutter.datePatterns[code]);
    });
  }
}
