import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_icons.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// v0.18.186 (contract.json#cancelScreens; owner 2026-11-29 mockups
/// searching-cancel/mockup-v1 "Everything now"): the one black-and-white
/// look of every rider cancel sheet. Title with a grey close button, a grey
/// line under it, reasons as rows (icon box, text, radio), an info note, a
/// black pill and a text button.
abstract final class CancelLook {
  static const ink = Color(0xFF111111);
  static const grey = Color(0xFF6B7075);
  static const line = Color(0xFFEDEEF0);
  static const box = Color(0xFFF4F5F6);
  static const note = Color(0xFFF6F7F8);

  /// Owner 2026-11-29 ("Avboka red colors"): the app's existing red of
  /// cancel actions (reservations, ride details).
  static const danger = Color(0xFFB42318);

  static TextStyle title() => moveraFont(
    fontSize: 21,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.2,
    color: ink,
  );

  static TextStyle sub() =>
      moveraFont(fontSize: 13.5, height: 1.45, color: grey);
}

/// Title, optional subtitle and the grey close button.
class CancelSheetHeader extends StatelessWidget {
  const CancelSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: CancelLook.title()),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: CancelLook.sub()),
              ],
            ],
          ),
        ),
        if (onClose != null)
          IconButton(
            key: const ValueKey('cancel-sheet-close'),
            onPressed: onClose,
            tooltip: context.l10n.close,
            icon: const Icon(
              Icons.cancel_outlined,
              size: 26,
              color: Color(0xFF9AA0A5),
            ),
          ),
      ],
    );
  }
}

/// The cancel sheet's own look (decisions 301 to 304, cancel-ride/d1 to d3
/// and cancel-shape;
/// 402 points wide). EVERY measure and colour of the sheet stands here.
abstract final class CancelSheetLook {
  static const side = 22.0;
  static const sheetRadius = 16.0;

  /// The top corners of these sheets in the look of 2026-12-24.
  static const roundRadius = 26.0;
  static const shade = Color(0x800A0C10);
  static const ink = CancelReasonIcon.ink;
  static const grey = Color(0xFF5C656C);
  static const red = Color(0xFFD93A2F);

  static const grab = Color(0xFFD5D8DF);
  static const grabTop = 9.0;
  static const grabGap = 20.0;
  static const lineGap = 3.0;

  /// Under the grey line: to the box, or to the reasons.
  static const underLine = 18.0;

  static const box = RiderLook.card;
  static const boxHeight = 66.0;
  static const boxRadius = 20.0;
  static const boxLine = grey;
  static const boxGap = 12.0;
  static const boxButton = 36.0;

  static const tileHeight = 50.0;
  static const tileRadius = 16.0;
  static const tileGap = 9.0;
  static const tileFill = RiderLook.card;
  static const tileFillChosen = Colors.white;
  static const tileLine = BorderSide(color: tileFill);
  static const tileChosen = BorderSide(color: RiderLook.blue, width: 2);
  static const tileLeft = 11.5;
  static const tileIconGap = 7.0;
  static const tileCheckGap = 4.4;
  static const tileRight = 7.4;

  static const keepGap = 18.0;
  static const keepHeight = 54.0;

  /// The words "Cancel ride" are 40 high in the picture, 48 to touch.
  static const cancelGap = 2.0;
  static const cancelHeight = 48.0;

  /// Room under "Cancel ride", over the phone's own line; a bigger bar
  /// (Android's buttons) stays free.
  static double bottom(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return inset > 34 ? inset : 28;
  }

  static final title = moveraFont(
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    color: ink,
  );
  static final line = moveraFont(
    fontSize: 14.2,
    height: 20 / 14.2,
    letterSpacing: -0.12,
    color: grey,
  );
  static final boxTitle = moveraFont(
    fontSize: 14.5,
    height: 19 / 14.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.25,
    color: ink,
  );
  static final boxText = moveraFont(
    fontSize: 12.8,
    height: 17 / 12.8,
    letterSpacing: -0.1,
    color: boxLine,
  );
  static final boxAction = moveraFont(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: ink,
  );
  static final tile = moveraFont(
    fontSize: 14.6,
    height: 18 / 14.6,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.15,
    color: ink,
  );
  static final keep = moveraFont(
    fontSize: 16.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: Colors.white,
  );
  static final cancel = moveraFont(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: red,
  );
}

/// Words that never break inside: with very large letters they are as large as
/// their longest word lets them be.
class CancelSheetText extends StatelessWidget {
  const CancelSheetText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    if (!CancelSheetFrame.large(context)) return Text(text, style: style);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout();
        final word = painter.minIntrinsicWidth;
        painter.dispose();
        return Text(
          text,
          style: style,
          textScaler: word <= box.maxWidth
              ? scaler
              : TextScaler.linear(
                  scaler.scale(10) / 10 * (box.maxWidth - 1) / word,
                ),
        );
      },
    );
  }
}

/// The grab line, the bold title and the small grey line under it.
class CancelSheetTop extends StatelessWidget {
  const CancelSheetTop({
    super.key,
    required this.title,
    this.line,
    this.note,
    this.noteKey,
  });

  final String title;
  final String? line;

  /// The server's own sentence about the fee, in the line's place or under it.
  final String? note;
  final Key? noteKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: CancelSheetLook.grabTop),
      Center(
        child: Container(
          key: const ValueKey('cancel-sheet-grab'),
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: CancelSheetLook.grab,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
      const SizedBox(height: CancelSheetLook.grabGap),
      Semantics(
        header: true,
        child: CancelSheetText(title, style: CancelSheetLook.title),
      ),
      const SizedBox(height: CancelSheetLook.lineGap),
      if (line case final line?)
        CancelSheetText(
          line,
          key: const ValueKey('cancel-sheet-line'),
          style: CancelSheetLook.line,
        ),
      if (note case final note?)
        CancelSheetText(note, key: noteKey, style: CancelSheetLook.line),
    ],
  );
}

/// The box over the reasons (decision 302): the upgrade offer, or the change
/// that keeps the ride. Always in the same place, one height.
class CancelSheetBox extends StatelessWidget {
  const CancelSheetBox({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    required this.action,
    required this.actionKey,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String line;
  final String action;
  final Key actionKey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: CancelSheetLook.boxHeight),
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    decoration: BoxDecoration(
      color: CancelSheetLook.box,
      borderRadius: BorderRadius.circular(CancelSheetLook.boxRadius),
    ),
    child: _content(context),
  );

  Widget _content(BuildContext context) {
    final words = Row(
      children: [
        icon,
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CancelSheetText(title, style: CancelSheetLook.boxTitle),
              const SizedBox(height: 1),
              CancelSheetText(line, style: CancelSheetLook.boxText),
            ],
          ),
        ),
      ],
    );
    final button = _RoundButton(key: actionKey, label: action, onTap: onTap);
    // Large words: the button under them, so no word is broken.
    return CancelSheetFrame.large(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [words, const SizedBox(height: 6), button],
          )
        : Row(
            children: [
              Expanded(child: words),
              const SizedBox(width: 8),
              button,
            ],
          );
  }
}

/// White and round; 48 high to touch.
class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: CancelSheetLook.boxButton,
            ),
            decoration: const ShapeDecoration(
              color: Colors.white,
              shape: StadiumBorder(),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const StadiumBorder(),
                excludeFromSemantics: true,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 8,
                  ),
                  child: Text(label, style: CancelSheetLook.boxAction),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The reasons as tiles, two in a row and the odd last one over the full
/// width; one in a row when a word does not fit. A tap chooses, a second tap
/// takes it back ([onSelect] with null).
class CancelReasonTiles extends StatelessWidget {
  const CancelReasonTiles({
    super.key,
    required this.reasons,
    required this.selected,
    required this.onSelect,
  });

  /// (code, text) pairs, in order.
  final List<(String, String)> reasons;
  final String? selected;
  final ValueChanged<String?> onSelect;

  /// What stands beside the words of a tile, the check's room included.
  static const _beside =
      CancelSheetLook.tileLeft +
      CancelReasonIcon.size +
      CancelSheetLook.tileIconGap +
      CancelSheetLook.tileCheckGap +
      CancelReasonCheck.width +
      CancelSheetLook.tileRight;

  bool _twoFit(BuildContext context, double tile) {
    final room = tile - _beside;
    if (room <= 0) return false;
    final style = DefaultTextStyle.of(
      context,
    ).style.merge(CancelSheetLook.tile);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    try {
      // The odd last one has the whole width.
      for (final (_, text) in reasons.take(reasons.length & ~1)) {
        painter
          ..text = TextSpan(text: text, style: style)
          ..layout(maxWidth: room);
        if (painter.minIntrinsicWidth > room ||
            painter.computeLineMetrics().length > 2) {
          return false;
        }
      }
      return true;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = CancelSheetLook.tileGap;
      final two = _twoFit(context, (box.maxWidth - gap) / 2);
      Widget tile(int i) => _tile(reasons[i].$1, reasons[i].$2, two);
      final rows = <Widget>[];
      for (var i = 0; i < reasons.length; i++) {
        if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
        if (!two || i == reasons.length - 1) {
          rows.add(tile(i));
          continue;
        }
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tile(i)),
                const SizedBox(width: gap),
                Expanded(child: tile(++i)),
              ],
            ),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      );
    },
  );

  Widget _tile(String code, String text, bool two) {
    final on = selected == code;
    final radius = BorderRadius.circular(CancelSheetLook.tileRadius);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? CancelSheetLook.tileFillChosen : CancelSheetLook.tileFill,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: on ? CancelSheetLook.tileChosen : CancelSheetLook.tileLine,
        ),
        child: InkWell(
          key: ValueKey('cancel-reason-$code'),
          borderRadius: radius,
          splashColor: const Color(0x0F0D111A),
          highlightColor: const Color(0x080D111A),
          onTap: () => onSelect(on ? null : code),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: CancelSheetLook.tileHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                CancelSheetLook.tileLeft,
                5,
                CancelSheetLook.tileRight,
                5,
              ),
              child: Row(
                children: [
                  CancelReasonIcon(code),
                  const SizedBox(width: CancelSheetLook.tileIconGap),
                  Expanded(
                    // Two in a row fit as they are ([_twoFit]).
                    child: two
                        ? Text(text, style: CancelSheetLook.tile)
                        : CancelSheetText(text, style: CancelSheetLook.tile),
                  ),
                  const SizedBox(width: CancelSheetLook.tileCheckGap),
                  // Its room is always there, so a choice moves no words.
                  SizedBox(
                    width: CancelReasonCheck.width,
                    child: on ? const CancelReasonCheck() : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The box and the reasons. The box always has the same place; when it comes
/// or goes the sheet grows upwards, the tiles stay under the finger.
class CancelSheetMiddle extends StatelessWidget {
  const CancelSheetMiddle({
    super.key,
    required this.box,
    required this.reasons,
    required this.selected,
    required this.onSelect,
  });

  final Widget? box;
  final List<(String, String)> reasons;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (box != null || reasons.isNotEmpty)
        const SizedBox(height: CancelSheetLook.underLine),
      if (box case final box?) ...[
        box,
        if (reasons.isNotEmpty) const SizedBox(height: CancelSheetLook.boxGap),
      ],
      if (reasons.isNotEmpty)
        CancelReasonTiles(
          reasons: reasons,
          selected: selected,
          onSelect: onSelect,
        ),
    ],
  );
}

/// "Keep ride": black and round.
class CancelSheetKeep extends StatelessWidget {
  const CancelSheetKeep({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ButtonMinHeight(
    width: double.infinity,
    height: CancelSheetLook.keepHeight,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: CancelSheetLook.ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CancelSheetLook.keepHeight / 2),
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: CancelSheetLook.keep,
      ),
    ),
  );
}

/// "Cancel ride": red words only (with the turning ring while it is sent).
class CancelSheetWords extends StatelessWidget {
  const CancelSheetWords({
    super.key,
    required this.label,
    required this.onPressed,
    this.busyLabel,
    this.busy = false,
    this.color = CancelSheetLook.red,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? busyLabel;
  final bool busy;
  final Color color;

  @override
  Widget build(BuildContext context) => ButtonMinHeight(
    width: double.infinity,
    height: CancelSheetLook.cancelHeight,
    child: TextButton(
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(
              busy ? busyLabel ?? label : label,
              textAlign: TextAlign.center,
              style: CancelSheetLook.cancel.copyWith(color: color),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The whole sheet: [top] and [buttons] stay, [middle] scrolls between them;
/// with very large words all of it scrolls. Never under the status bar.
class CancelSheetFrame extends StatelessWidget {
  const CancelSheetFrame({
    super.key,
    required this.top,
    required this.middle,
    required this.buttons,
    this.scrollKey,
  });

  final Widget top;
  final List<Widget> middle;
  final List<Widget> buttons;
  final Key? scrollKey;

  static bool large(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) > 15;

  @override
  Widget build(BuildContext context) {
    // Bug 2026-11-30 (owner TestFlight screenshot): the sheet never goes
    // under the status bar / Dynamic Island: at most the screen minus the
    // top safe area minus 20. The modal route removes the top padding from
    // MediaQuery, so the device's own safe area is read from the view.
    final view = MediaQueryData.fromView(View.of(context));
    final safe = view.padding.top > view.viewPadding.top
        ? view.padding.top
        : view.viewPadding.top;
    final max = (view.size.height - safe - 20).clamp(0.0, double.infinity);
    final large = CancelSheetFrame.large(context);
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: middle,
    );
    final all = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        top,
        if (large)
          body
        else
          Flexible(
            child: SingleChildScrollView(key: scrollKey, child: body),
          ),
        const SizedBox(height: CancelSheetLook.keepGap),
        ...buttons,
      ],
    );
    final padding = EdgeInsets.fromLTRB(
      CancelSheetLook.side,
      0,
      CancelSheetLook.side,
      CancelSheetLook.bottom(context),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: max),
      child: DecoratedBox(
        // The sheet itself keeps its corners.
        decoration: riderSheetGround(radius: 0),
        child: large
            ? SingleChildScrollView(
                key: scrollKey,
                padding: padding,
                child: all,
              )
            : Padding(padding: padding, child: all),
      ),
    );
  }
}

/// The black pill.
class CancelMainButton extends StatelessWidget {
  const CancelMainButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ButtonMinHeight(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: CancelLook.ink,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: Colors.white),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: moveraFont(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The text button under the pill (with a spinner while busy).
class CancelTextButton extends StatelessWidget {
  const CancelTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busyLabel,
    this.busy = false,
    this.destructive = false,
  });

  /// The cancel action itself: red text (owner 2026-11-29).
  final bool destructive;

  final String label;
  final VoidCallback? onPressed;
  final String? busyLabel;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final style = moveraFont(
      fontSize: 15.5,
      fontWeight: FontWeight.w500,
      color: destructive ? CancelLook.danger : CancelLook.ink,
    );
    return ButtonMinHeight(
      width: double.infinity,
      height: 46,
      child: TextButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: destructive ? CancelLook.danger : CancelLook.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(busyLabel ?? label, style: style),
                ],
              )
            : Text(label, style: style),
      ),
    );
  }
}
