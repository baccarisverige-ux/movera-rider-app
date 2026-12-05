import 'package:flutter/material.dart';

/// Owner 2026-12-04: every text field in the rider app asks iOS for the same
/// keyboard: the light iOS 26 glass keyboard with no suggestion strip
/// (target in Rules plan/screens-2026-12-04-keyboard/target-v2-glass.png).
/// The page behind it must be white so the glass reads light.
/// test/keyboard/every_field_uses_movera_keyboard_test.dart fails if a field
/// does not use them.
abstract final class MoveraKeyboard {
  /// Always the light keyboard, whatever the theme around it.
  static const Brightness appearance = Brightness.light;

  /// No QuickType / predictive strip above the keys (owner target). The
  /// Flutter iOS engine (FlutterTextInputPlugin.mm:1090-1095, 3.47.7) maps
  /// autocorrect: false to UITextAutocorrectionTypeNo + SpellCheckingTypeNo,
  /// which is what makes iOS drop the strip. enableSuggestions is the
  /// Android side of the same thing.
  static const bool autocorrect = false;
  static const bool enableSuggestions = false;

  /// Owner 2026-12-04: the blue done key on every field. Flutter treats
  /// done like search/send (EditableText.performAction -> onSubmitted), so
  /// each field's submit (first row, send message) is unchanged.
  static const TextInputAction action = TextInputAction.done;

  /// Search / address fields: capital first letter, "done" return key.
  static const TextCapitalization addressCapitalization =
      TextCapitalization.sentences;
  static const TextInputAction addressAction = action;
}
