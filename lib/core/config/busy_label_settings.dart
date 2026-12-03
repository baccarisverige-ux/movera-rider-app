/// Contract v0.18.200 `RiderAppConfig.busyLabel` (owner 2026-12-03 "Busy but
/// still can book", "V1 grey Busy pill", `contract.json#busyCategory`): the
/// switch and the admin text of the grey busy pill on Choose your ride. The
/// server always serves it complete; the app still reads every value
/// defensively. A missing language falls back to the app's own translation
/// (l10n `busyCategoryPill`: Upptagen / Occupé / Busy).
class BusyLabelSettings {
  const BusyLabelSettings({this.on = true, this.text = const {}});

  static const maxLength = 24;
  static const languages = ['sv', 'fr', 'en'];

  /// Off = no pill (the row looks as before v0.18.200).
  final bool on;
  final Map<String, String> text;

  /// The admin text in [lang], or null (then the app's translation).
  String? textIn(String lang) => text[lang];

  factory BusyLabelSettings.fromWire(Object? raw) {
    if (raw is! Map) return const BusyLabelSettings();
    final own = raw['text'];
    final text = <String, String>{
      for (final lang in languages)
        if (own is Map &&
            own[lang] is String &&
            (own[lang] as String).trim().isNotEmpty &&
            (own[lang] as String).length <= maxLength)
          lang: own[lang] as String,
    };
    return BusyLabelSettings(
      on: raw['on'] is bool ? raw['on'] as bool : true,
      text: text,
    );
  }
}
