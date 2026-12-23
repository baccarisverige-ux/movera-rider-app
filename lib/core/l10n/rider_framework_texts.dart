import 'package:flutter/foundation.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/intl.dart' as intl;
import 'package:movera_rider/core/l10n/rider_date_data.g.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// L-WEB-DIET (as the driver app): Flutter's own words (buttons, the date
/// and time pickers, text selection, screen-reader labels) for the app's
/// three languages only. Flutter's delegates pick a class among ~80
/// languages with one big switch, so the web file carried every one of
/// them; these delegates name the en, fr and sv classes directly, built
/// with exactly the dates and numbers Flutter's own build them with
/// (test/l10n/framework_texts_test.dart compares each language).
abstract final class RiderFrameworkTexts {
  static const LocalizationsDelegate<MaterialLocalizations> material =
      _MaterialTexts();
  static const LocalizationsDelegate<CupertinoLocalizations> cupertino =
      _CupertinoTexts();
  static const LocalizationsDelegate<WidgetsLocalizations> widgets =
      _WidgetsTexts();

  /// What MaterialApp gets: the app's own words, then Flutter's.
  static const List<LocalizationsDelegate<dynamic>> appDelegates =
      <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        material,
        cupertino,
        widgets,
      ];

  /// Fills in the month and weekday names (intl) for the app's languages
  /// only, from Flutter's own data (L-WEB-DIET-DATES, rider_date_data.dart).
  static void loadDates() {
    if (_datesLoaded) return;
    _datesLoaded = true;
    for (final entry in riderDateSymbols.entries) {
      initializeDateFormattingCustom(
        locale: entry.key,
        symbols: entry.value,
        patterns: riderDatePatterns[entry.key],
      );
    }
  }

  static bool _datesLoaded = false;

  static bool _supported(Locale locale) =>
      const {'en', 'fr', 'sv'}.contains(locale.languageCode);

  /// The intl locale Flutter's own delegates would format with.
  static String? _intlLocale(Locale locale, bool Function(String) exists) {
    final name = intl.Intl.canonicalizedLocale(locale.toString());
    if (exists(name)) return name;
    if (exists(locale.languageCode)) return locale.languageCode;
    return null;
  }
}

class _MaterialTexts extends LocalizationsDelegate<MaterialLocalizations> {
  const _MaterialTexts();

  static final _loaded = <Locale, Future<MaterialLocalizations>>{};

  @override
  bool isSupported(Locale locale) => RiderFrameworkTexts._supported(locale);

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      _loaded.putIfAbsent(locale, () {
        RiderFrameworkTexts.loadDates();
        final d = RiderFrameworkTexts._intlLocale(
          locale,
          intl.DateFormat.localeExists,
        );
        final n = RiderFrameworkTexts._intlLocale(
          locale,
          intl.NumberFormat.localeExists,
        );
        final fullYear = intl.DateFormat.y(d);
        final compactDate = intl.DateFormat.yMd(d);
        final shortDate = intl.DateFormat.yMMMd(d);
        final mediumDate = intl.DateFormat.MMMEd(d);
        final longDate = intl.DateFormat.yMMMMEEEEd(d);
        final yearMonth = intl.DateFormat.yMMMM(d);
        final shortMonthDay = intl.DateFormat.MMMd(d);
        final decimal = intl.NumberFormat.decimalPattern(n);
        final twoDigits = intl.NumberFormat('00', n);
        final MaterialLocalizations texts = switch (locale.languageCode) {
          'fr' => MaterialLocalizationFr(
            fullYearFormat: fullYear,
            compactDateFormat: compactDate,
            shortDateFormat: shortDate,
            mediumDateFormat: mediumDate,
            longDateFormat: longDate,
            yearMonthFormat: yearMonth,
            shortMonthDayFormat: shortMonthDay,
            decimalFormat: decimal,
            twoDigitZeroPaddedFormat: twoDigits,
          ),
          'sv' => MaterialLocalizationSv(
            fullYearFormat: fullYear,
            compactDateFormat: compactDate,
            shortDateFormat: shortDate,
            mediumDateFormat: mediumDate,
            longDateFormat: longDate,
            yearMonthFormat: yearMonth,
            shortMonthDayFormat: shortMonthDay,
            decimalFormat: decimal,
            twoDigitZeroPaddedFormat: twoDigits,
          ),
          _ => MaterialLocalizationEn(
            fullYearFormat: fullYear,
            compactDateFormat: compactDate,
            shortDateFormat: shortDate,
            mediumDateFormat: mediumDate,
            longDateFormat: longDate,
            yearMonthFormat: yearMonth,
            shortMonthDayFormat: shortMonthDay,
            decimalFormat: decimal,
            twoDigitZeroPaddedFormat: twoDigits,
          ),
        };
        return SynchronousFuture<MaterialLocalizations>(texts);
      });

  @override
  bool shouldReload(_MaterialTexts old) => false;
}

class _CupertinoTexts extends LocalizationsDelegate<CupertinoLocalizations> {
  const _CupertinoTexts();

  static final _loaded = <Locale, Future<CupertinoLocalizations>>{};

  @override
  bool isSupported(Locale locale) => RiderFrameworkTexts._supported(locale);

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      _loaded.putIfAbsent(locale, () {
        RiderFrameworkTexts.loadDates();
        final d = RiderFrameworkTexts._intlLocale(
          locale,
          intl.DateFormat.localeExists,
        );
        final fullYear = intl.DateFormat.y(d);
        final day = intl.DateFormat.d(d);
        final weekday = intl.DateFormat.E(d);
        final mediumDate = intl.DateFormat.MMMEd(d);
        final hour = intl.DateFormat('HH', d);
        final minute = intl.DateFormat.m(d);
        final twoDigitMinute = intl.DateFormat('mm', d);
        final second = intl.DateFormat.s(d);
        final decimal = intl.NumberFormat.decimalPattern(d);
        final CupertinoLocalizations texts = switch (locale.languageCode) {
          'fr' => CupertinoLocalizationFr(
            fullYearFormat: fullYear,
            dayFormat: day,
            weekdayFormat: weekday,
            mediumDateFormat: mediumDate,
            singleDigitHourFormat: hour,
            singleDigitMinuteFormat: minute,
            doubleDigitMinuteFormat: twoDigitMinute,
            singleDigitSecondFormat: second,
            decimalFormat: decimal,
          ),
          'sv' => CupertinoLocalizationSv(
            fullYearFormat: fullYear,
            dayFormat: day,
            weekdayFormat: weekday,
            mediumDateFormat: mediumDate,
            singleDigitHourFormat: hour,
            singleDigitMinuteFormat: minute,
            doubleDigitMinuteFormat: twoDigitMinute,
            singleDigitSecondFormat: second,
            decimalFormat: decimal,
          ),
          _ => CupertinoLocalizationEn(
            fullYearFormat: fullYear,
            dayFormat: day,
            weekdayFormat: weekday,
            mediumDateFormat: mediumDate,
            singleDigitHourFormat: hour,
            singleDigitMinuteFormat: minute,
            doubleDigitMinuteFormat: twoDigitMinute,
            singleDigitSecondFormat: second,
            decimalFormat: decimal,
          ),
        };
        return SynchronousFuture<CupertinoLocalizations>(texts);
      });

  @override
  bool shouldReload(_CupertinoTexts old) => false;
}

class _WidgetsTexts extends LocalizationsDelegate<WidgetsLocalizations> {
  const _WidgetsTexts();

  @override
  bool isSupported(Locale locale) => RiderFrameworkTexts._supported(locale);

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture<WidgetsLocalizations>(switch (locale.languageCode) {
        'fr' => const WidgetsLocalizationFr(),
        'sv' => const WidgetsLocalizationSv(),
        _ => const WidgetsLocalizationEn(),
      });

  @override
  bool shouldReload(_WidgetsTexts old) => false;
}
