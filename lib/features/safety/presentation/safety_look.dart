import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';

/// The approved look (owner, 2026-12-24) of the pages behind Safety: the
/// fixed top, grey cards, blue switches. Only colours, shapes and drawings;
/// every size is the one these pages had.
abstract final class SafetyLook {
  static const ink = RiderLook.ink;
  static const muted = Color(0xFF5C656C);

  /// The words under the drawing.
  static const lead = RiderLook.sheetSubtitle;
  static const line = RiderLook.cardLine;

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = ink,
    double? height,
    double? letterSpacing,
  }) => SafetyUi.text(
    size,
    weight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  /// The grey card. Its edge has the card's own colour: it cannot be seen,
  /// but keeps the inside as wide as it was with the old grey line.
  static BoxDecoration card({double radius = 24}) => BoxDecoration(
    color: RiderLook.card,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: RiderLook.card),
  );
}

/// The colours of a switch on these pages: blue when on, grey when off, a
/// white knob, no line around it. The switch itself stays the phone's own.
ThemeData safetySwitchLook(ThemeData theme) => theme.copyWith(
  adaptations: const [_SwitchLook()],
  switchTheme: SwitchThemeData(
    thumbColor: const WidgetStatePropertyAll(Colors.white),
    trackColor: WidgetStateProperty.resolveWith((states) {
      final color = states.contains(WidgetState.selected)
          ? RiderLook.blue
          : const Color(0xFFD6DAE2);
      // An iPhone switch that is off limits is already made paler.
      final pale =
          states.contains(WidgetState.disabled) && !_apple(theme.platform);
      return pale ? color.withValues(alpha: .55) : color;
    }),
    trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
  ),
);

bool _apple(TargetPlatform platform) =>
    platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

/// Without this an iPhone switch would not read the colours above.
class _SwitchLook extends Adaptation<SwitchThemeData> {
  const _SwitchLook();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) =>
      defaultValue;
}

/// The page behind a Safety row: the fixed top of the Account style, then
/// [children] and [footer].
class SafetyLookScaffold extends StatelessWidget {
  const SafetyLookScaffold({
    super.key,
    required this.title,
    required this.children,
    this.footer,
  });

  final String title;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final light = safetySwitchLook(Theme.of(context)).copyWith(
      brightness: Brightness.light,
      scaffoldBackgroundColor: SafetyUi.canvas,
      canvasColor: SafetyUi.canvas,
      colorScheme: const ColorScheme.light(
        primary: RiderLook.blueText,
        surface: SafetyUi.card,
        onSurface: SafetyLook.ink,
      ),
    );
    return Theme(
      data: light,
      child: RiderInsidePage(title: title, footer: footer, children: children),
    );
  }
}

/// The ground of a sheet on these pages, as the kit has it, and the same
/// switches. The sheet itself keeps its corners and its size.
class SafetySheetLook extends StatelessWidget {
  const SafetySheetLook({
    super.key,
    required this.padding,
    required this.child,
  });

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: safetySwitchLook(Theme.of(context)),
    child: DecoratedBox(
      decoration: const BoxDecoration(gradient: RiderSky.sheet),
      // The rows' ink needs a Material above the ground.
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}
