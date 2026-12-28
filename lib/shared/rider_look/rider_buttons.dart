import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';

enum RiderButtonKind {
  /// The page's one main step.
  black(RiderLook.ink, Colors.white),

  /// "I understand" on the big card.
  blue(RiderLook.blueButton, Colors.white),

  /// Beside the main step, on white.
  grey(RiderLook.card, RiderLook.ink),

  /// Beside the main step, on a grey card.
  white(Colors.white, RiderLook.ink);

  const RiderButtonKind(this.fill, this.words);

  final Color fill;
  final Color words;
}

/// The full round button. It grows with large text; [busy] shows the wheel
/// in place of the words and takes no tap.
class RiderRoundButton extends StatelessWidget {
  const RiderRoundButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = RiderButtonKind.black,
    this.height = 164 / 3,
    this.fontSize = 18,
    this.icon,
    this.busy = false,
  });

  /// The lower button inside a card (Rebook, Receipt).
  const RiderRoundButton.small({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = RiderButtonKind.black,
    this.icon,
    this.busy = false,
  }) : height = 44,
       fontSize = 44 / 3;

  final String label;
  final VoidCallback? onPressed;
  final RiderButtonKind kind;
  final double height;
  final double fontSize;
  final Widget? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    style: riderRoundButtonStyle(
      kind: kind,
      height: height,
      fontSize: fontSize,
      busy: busy,
    ),
    child: busy
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: kind.words,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 16 / 3)],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
  );
}

/// Only the look, for a page that keeps its own button and states.
ButtonStyle riderRoundButtonStyle({
  RiderButtonKind kind = RiderButtonKind.black,
  double height = 164 / 3,
  double fontSize = 18,
  bool busy = false,
}) => FilledButton.styleFrom(
  backgroundColor: kind.fill,
  foregroundColor: kind.words,
  disabledBackgroundColor: busy ? kind.fill : const Color(0xFFDFE2E9),
  disabledForegroundColor: busy ? kind.words : RiderLook.heading,
  minimumSize: Size(0, height),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  elevation: 0,
  shadowColor: Colors.transparent,
  shape: const StadiumBorder(),
  textStyle: moveraFont(
    fontSize: fontSize,
    fontWeight: FontWeight.w600,
    letterSpacing: -.25,
  ),
);

/// Two or more choices in one round bar; the chosen one is white.
class RiderSegments extends StatelessWidget {
  const RiderSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.segmentKeys,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  /// The keys today's page has on its choices, in order.
  final List<Key>? segmentKeys;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: RiderLook.card,
      borderRadius: BorderRadius.circular(24),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, label) in labels.indexed)
            Expanded(child: _segment(i, label)),
        ],
      ),
    ),
  );

  Widget _segment(int i, String label) {
    final on = i == selected;
    return Semantics(
      key: segmentKeys?[i],
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(i),
        child: ConstrainedBox(
          // The whole bar takes the tap, 48 points high; the white part is
          // drawn a little smaller.
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.all(10 / 3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: on ? Colors.white : null,
                borderRadius: BorderRadius.circular(21),
                boxShadow: on
                    ? const [
                        BoxShadow(
                          color: Color(0x24282C38),
                          blurRadius: 16 / 3,
                          offset: Offset(0, 4 / 3),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: moveraFont(
                      fontSize: 44 / 3,
                      letterSpacing: 0,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: on ? RiderLook.ink : RiderLook.heading,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
