import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/presentation/safety_ui.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';

/// The approved look (owner, 2026-12-24) of the pages behind Safety: the
/// blue top, grey cards, blue switches. Only colours, shapes and drawings;
/// every size is the one these pages had.
abstract final class SafetyLook {
  static const ink = RiderLook.ink;
  static const muted = Color(0xFF5C656C);

  /// The words under the drawing, on the blue.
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

/// The page behind a Safety row: the blue top up to the edge of the phone,
/// the back arrow and the title, then [child] and [footer].
class SafetyLookScaffold extends StatelessWidget {
  const SafetyLookScaffold({
    super.key,
    required this.title,
    required this.child,
    this.footer,
  });

  final String title;
  final Widget child;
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
      child: Scaffold(
        backgroundColor: SafetyUi.canvas,
        body: RiderBlueTop(
          // The list ends under the title row, so nothing scrolls up there.
          coverStatusBar: false,
          child: SafeArea(
            child: Column(
              children: [
                // 3B job 3: the title row keeps at most a quarter of a small
                // phone at the largest text.
                HeightShare(
                  share: 0.25,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const RiderBackMark(size: 18),
                          tooltip: context.l10n.back,
                        ),
                        Expanded(
                          child: MediaQuery.withClampedTextScaling(
                            // A title word is never broken in two (3B job 3).
                            maxScaleFactor: 2,
                            child: Text(
                              title,
                              style: SafetyLook.text(
                                17,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: child),
                // 3B job 3: at the largest text the footer keeps at most
                // 45 % of a small phone and scrolls inside it.
                if (footer != null) HeightShare(share: 0.45, child: footer!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The ground of a sheet on these pages: blue at the top, fading to white,
/// and the same switches. The sheet itself keeps its corners and its size.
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
      // The rows' ink needs a Material above the blue.
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Nothing here yet: today's compact empty state in the new look, with the
/// same words, sizes and what a screen reader says.
class SafetyEmptyState extends StatelessWidget {
  const SafetyEmptyState({
    super.key,
    required this.sticker,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final RiderSticker sticker;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '${title.trimRight()}. $message',
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: RiderLook.blueFill,
                shape: BoxShape.circle,
              ),
              child: RiderStickerIcon(sticker, size: 37),
            ),
            const SizedBox(height: 12),
            // The label above reads the title and the message once.
            ExcludeSemantics(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: SafetyLook.text(15, weight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: SafetyLook.text(
                  12,
                  weight: FontWeight.w500,
                  color: SafetyLook.muted,
                  height: 1.45,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: SafetyLook.ink,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 13,
                  ),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  actionLabel!,
                  style: SafetyLook.text(
                    13.5,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
