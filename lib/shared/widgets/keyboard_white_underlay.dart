import 'package:flutter/material.dart';

/// Owner 2026-12-04 (Fable D): a dialog floats over a dark barrier, so the
/// iOS 26 glass keyboard under it sampled grey. This paints white exactly
/// where the keyboard is (nothing when it is down) and lets every touch
/// through. Wrap a dialog that holds a text field
/// (tool/tests/test_movera_keyboard.py checks).
class KeyboardWhiteUnderlay extends StatelessWidget {
  const KeyboardWhiteUnderlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: MediaQuery.viewInsetsOf(context).bottom,
          child: const IgnorePointer(
            child: ColoredBox(
              key: ValueKey('keyboard-white-underlay'),
              color: Colors.white,
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}
