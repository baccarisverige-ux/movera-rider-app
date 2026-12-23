import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// L-WEB-DIET placeholder (red commit): still Flutter's delegates of every
/// language.
abstract final class RiderFrameworkTexts {
  static const LocalizationsDelegate<MaterialLocalizations> material =
      GlobalMaterialLocalizations.delegate;
  static const LocalizationsDelegate<CupertinoLocalizations> cupertino =
      GlobalCupertinoLocalizations.delegate;
  static const LocalizationsDelegate<WidgetsLocalizations> widgets =
      GlobalWidgetsLocalizations.delegate;

  static const List<LocalizationsDelegate<dynamic>> appDelegates =
      AppLocalizations.localizationsDelegates;
}
