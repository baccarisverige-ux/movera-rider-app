// L-WEB-DIET-DATES placeholder (red commit): still Flutter's date data of
// every language.
// ignore_for_file: implementation_imports
import 'package:flutter_localizations/src/l10n/generated_date_localizations.dart'
    as flutter;
import 'package:intl/date_symbols.dart';

final Map<String, DateSymbols> riderDateSymbols = flutter.dateSymbols;
const Map<String, Map<String, String>> riderDatePatterns = flutter.datePatterns;
