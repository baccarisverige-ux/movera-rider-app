import 'package:flutter/material.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_style.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Owner 2026-12-04 (Fable): the iOS number pad has no return key, so the
/// SMS code screen shows this solid white bar with one done tick on top of
/// the keyboard. Used only there (tool/tests/test_movera_keyboard.py).
class KeyboardDoneBar extends StatelessWidget {
  const KeyboardDoneBar({super.key, required this.onDone});

  final VoidCallback onDone;

  /// The bar's height (the tick's touch target).
  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: Colors.white,
      // The hairline is painted over the bar, so the tick keeps its 44.
      foregroundDecoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AuthColors.line, width: 1)),
      ),
      alignment: Alignment.centerRight,
      child: Semantics(
        button: true,
        label: context.l10n.done,
        excludeSemantics: true,
        child: IconButton(
          onPressed: onDone,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          icon: const Icon(Icons.check_rounded, color: AuthColors.ink),
        ),
      ),
    );
  }
}
