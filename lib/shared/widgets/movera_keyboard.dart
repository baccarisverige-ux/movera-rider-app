import 'package:flutter/material.dart';

/// Owner 2026-12-04: every text field in the rider app asks iOS for the same
/// keyboard: the flat light classic keyboard (target screenshot in Rules
/// plan/screens-2026-12-04-keyboard/target.png). The solid, edge-to-edge
/// style itself comes from ios/Runner/Info.plist
/// (UIDesignRequiresCompatibility); these are the per-field parts.
/// test/keyboard/every_field_uses_movera_keyboard_test.dart fails if a field
/// does not use them.
abstract final class MoveraKeyboard {
  /// Always the light keyboard, whatever the theme around it.
  static const Brightness appearance = Brightness.light;

  /// Search / address fields: capital first letter, "done" return key.
  static const TextCapitalization addressCapitalization =
      TextCapitalization.sentences;
  static const TextInputAction addressAction = TextInputAction.done;
}
