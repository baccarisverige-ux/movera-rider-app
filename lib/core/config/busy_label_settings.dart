/// Contract v0.18.200 `RiderAppConfig.busyLabel` (owner 2026-12-03 "Busy but
/// still can book", "V1 grey Busy pill", `contract.json#busyCategory`): the
/// switch and the text of the grey busy pill on Choose your ride. The server
/// always serves it complete; the app still reads every value defensively (a
/// missing or bad one = the default).
class BusyLabelSettings {
  const BusyLabelSettings({this.on = true, this.text = defaultText});

  static const maxLength = 24;
  static const defaultText = <String, String>{
    'sv': 'Upptagen',
    'fr': 'Occupé',
    'en': 'Busy',
  };

  /// Off = no pill (the row looks as before v0.18.200).
  final bool on;
  final Map<String, String> text;

  /// The text in [lang]; else English; else the built-in default.
  String textIn(String lang) =>
      text[lang] ?? defaultText[lang] ?? text['en'] ?? defaultText['en']!;

  factory BusyLabelSettings.fromWire(Object? raw) {
    if (raw is! Map) return const BusyLabelSettings();
    final own = raw['text'];
    final text = <String, String>{
      for (final entry in defaultText.entries)
        entry.key: switch (own is Map ? own[entry.key] : null) {
          final String s when s.trim().isNotEmpty && s.length <= maxLength => s,
          _ => entry.value,
        },
    };
    return BusyLabelSettings(
      on: raw['on'] is bool ? raw['on'] as bool : true,
      text: text,
    );
  }
}
