import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Colours and type for the sign-in flow ("Moving to a new era").
///
/// The rider look (owner, 2026-12-24): black text and buttons on white and
/// on the blue sky; blue for "era", the accent word of a headline, links and
/// the resend timer.
abstract final class AuthColors {
  /// The sky behind the top of a page, up to the very edge of the screen,
  /// and what it fades to at the card.
  static const ground = RiderLook.sky;
  static const groundEnd = Color(0xFFEAF3FD);

  /// The sign-in black: text, the wordmark, buttons, the pin.
  static const ink = Color(0xFF111214);
  static const muted = Color(0xFF5C656C);
  // UI-6: at least 4.5:1 on [ground].
  static const faint = Color(0xFF5C656C);

  /// Accent words, links and the timer.
  static const blueText = RiderLook.blueText;

  /// "era" and the pin's dot in the wordmark.
  static const logoBlue = Color(0xFF2E9BFF);
  static const field = RiderLook.card;
  static const line = Color(0xFFE1E5EB);
  static const hint = Color(0xFF8A909B);

  /// Underline of a resting input.
  static const underline = Color(0xFFD5DAE2);
  static const stepIdle = Colors.white;
  static const stepDone = RiderLook.blue;

  /// Quiet grey for chips and the chosen row of a list.
  static const chip = RiderLook.card;
  static const noteGround = RiderLook.blueFill;
  static const noteText = Color(0xFF3A414A);
  static const error = Color(0xFFB3261E);

  /// A disabled primary button.
  static const disabled = Color(0xFFE9ECF2);
  static const disabledText = Color(0xFF9AA1AD);
}

abstract final class AuthText {
  static TextStyle headline(double size) => moveraFont(
    fontSize: size,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.1,
    color: AuthColors.ink,
  );

  static TextStyle lede() =>
      moveraFont(fontSize: 15, height: 1.45, color: AuthColors.muted);

  static TextStyle cardTitle() => moveraFont(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: AuthColors.ink,
  );

  static TextStyle cardSub() =>
      moveraFont(fontSize: 13.5, height: 1.4, color: AuthColors.muted);

  static TextStyle label() => moveraFont(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    color: AuthColors.ink,
  );

  static TextStyle input() => moveraFont(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AuthColors.ink,
  );

  static TextStyle small() =>
      moveraFont(fontSize: 12, height: 1.45, color: AuthColors.faint);

  /// Body text in the sign-in font, for the few places that style inline.
  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color color = AuthColors.ink,
    double? height,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
  );
}

/// The look of a second button beside the black one: a grey pill, no line.
/// Its size stays with the button that uses it.
ButtonStyle authGreyButtonStyle() => OutlinedButton.styleFrom(
  foregroundColor: AuthColors.ink,
  backgroundColor: RiderLook.card,
  side: BorderSide.none,
  shape: const StadiumBorder(),
);
