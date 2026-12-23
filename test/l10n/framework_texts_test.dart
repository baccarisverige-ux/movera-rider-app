import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/l10n/rider_framework_texts.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// L-WEB-DIET: the web file carries Flutter's own words (buttons, date
/// picker, text selection, screen-reader labels) only for the app's three
/// languages, not for Flutter's ~80. For each of en, fr and sv the rider's
/// delegates give exactly what Flutter's own give: the same class (so the
/// same words) and the same dates and numbers.
void main() {
  final when = DateTime(2026, 12, 23, 9, 5);

  for (final code in ['en', 'fr', 'sv']) {
    final locale = Locale(code);

    test('$code: Material words as Flutter\'s own', () async {
      final ours = await RiderFrameworkTexts.material.load(locale);
      final theirs = await GlobalMaterialLocalizations.delegate.load(locale);
      expect(ours.runtimeType, theirs.runtimeType);
      expect(ours.okButtonLabel, theirs.okButtonLabel);
      expect(ours.cancelButtonLabel, theirs.cancelButtonLabel);
      expect(ours.formatFullDate(when), theirs.formatFullDate(when));
      expect(ours.formatMediumDate(when), theirs.formatMediumDate(when));
      expect(ours.formatMonthYear(when), theirs.formatMonthYear(when));
      expect(ours.formatShortDate(when), theirs.formatShortDate(when));
      expect(ours.formatCompactDate(when), theirs.formatCompactDate(when));
      expect(ours.formatYear(when), theirs.formatYear(when));
      expect(ours.formatDecimal(1234567), theirs.formatDecimal(1234567));
      const time = TimeOfDay(hour: 9, minute: 5);
      expect(ours.formatTimeOfDay(time), theirs.formatTimeOfDay(time));
    });

    test('$code: Cupertino words as Flutter\'s own', () async {
      final ours = await RiderFrameworkTexts.cupertino.load(locale);
      final theirs = await GlobalCupertinoLocalizations.delegate.load(locale);
      expect(ours.runtimeType, theirs.runtimeType);
      expect(ours.datePickerYear(2026), theirs.datePickerYear(2026));
      expect(
        ours.datePickerMediumDate(when),
        theirs.datePickerMediumDate(when),
      );
      expect(ours.datePickerDayOfMonth(23), theirs.datePickerDayOfMonth(23));
      expect(ours.timerPickerMinute(5), theirs.timerPickerMinute(5));
      expect(ours.copyButtonLabel, theirs.copyButtonLabel);
    });

    test('$code: Widgets words as Flutter\'s own', () async {
      final ours = await RiderFrameworkTexts.widgets.load(locale);
      final theirs = await GlobalWidgetsLocalizations.delegate.load(locale);
      expect(ours.runtimeType, theirs.runtimeType);
      expect(ours.textDirection, theirs.textDirection);
    });
  }

  test('only the app\'s languages are supported', () {
    for (final d in <LocalizationsDelegate<dynamic>>[
      RiderFrameworkTexts.material,
      RiderFrameworkTexts.cupertino,
      RiderFrameworkTexts.widgets,
    ]) {
      for (final code in ['en', 'fr', 'sv']) {
        expect(d.isSupported(Locale(code)), isTrue);
      }
      expect(d.isSupported(const Locale('de')), isFalse);
    }
  });

  test('the app uses these, never Flutter\'s delegates of every language', () {
    final used = RiderFrameworkTexts.appDelegates;
    expect(used, contains(RiderFrameworkTexts.material));
    expect(used, contains(RiderFrameworkTexts.cupertino));
    expect(used, contains(RiderFrameworkTexts.widgets));
    expect(used, isNot(contains(GlobalMaterialLocalizations.delegate)));
    expect(used, isNot(contains(GlobalCupertinoLocalizations.delegate)));
    expect(used, isNot(contains(GlobalWidgetsLocalizations.delegate)));
    expect(used, contains(AppLocalizations.delegate));
  });
}
