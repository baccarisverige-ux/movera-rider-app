import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A name the rider picked from the phone's contacts (nothing else).
typedef PickedName = ({String first, String last});

/// Guest booking R5 (owner 2026-12-06, Option 1): the phone's own contact
/// picker over the app's own channel, no plugin and no contacts
/// permission. iOS: CNContactPickerViewController (given + family name);
/// Android: ACTION_PICK, DISPLAY_NAME only, split here at the first space.
/// The name is never stored or logged.
class ContactNamePicker {
  const ContactNamePicker();

  static const channelName = 'movera/contact_name_picker';
  static const _channel = MethodChannel(channelName);

  /// Whether "Choose from contacts" is offered: iOS and Android only.
  static bool shownOn({required bool isWeb, required String platform}) =>
      !isWeb && (platform == 'ios' || platform == 'android');

  static bool get shown =>
      shownOn(isWeb: kIsWeb, platform: defaultTargetPlatform.name);

  /// The picked name, or null (cancelled, no picker, any error).
  Future<PickedName?> pick() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('pick');
      if (raw == null) return null;
      final given = raw['givenName'];
      if (given is String) {
        final family = raw['familyName'];
        return _name(given, family is String ? family : '');
      }
      final display = raw['displayName'];
      if (display is! String) return null;
      final text = display.trim();
      final space = text.indexOf(' ');
      return space < 0
          ? _name(text, '')
          : _name(text.substring(0, space), text.substring(space + 1));
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static PickedName? _name(String first, String last) {
    final f = first.trim();
    final l = last.trim();
    if (f.isEmpty && l.isEmpty) return null;
    return f.isEmpty ? (first: l, last: '') : (first: f, last: l);
  }
}
