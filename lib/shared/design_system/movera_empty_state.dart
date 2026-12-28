import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

class MoveraEmptyState extends StatelessWidget {
  const MoveraEmptyState({
    super.key,
    required this.drawing,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
    this.dense = false,
  });

  /// From [RiderSticker.asset], [RiderDrawing.asset] or
  /// [RiderPlainDrawing.asset]; the same look as [RiderEmptyState].
  final String drawing;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  /// The Wallet tab (Payments type scale, picture 1a): a 40 pt circle and
  /// 14 / 12 pt text. Only with [compact].
  final bool dense;

  /// D7 (V39-4b): a title that already ends a sentence (. ! ? … in any
  /// language) gets no extra full stop.
  static String _sentence(String title) {
    final trimmed = title.trimRight();
    return RegExp(r'[.!?…。！？؟]$').hasMatch(trimmed) ? trimmed : '$trimmed.';
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '${_sentence(title)} $message',
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 24,
            vertical: compact ? 10 : 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (compact && !dense)
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: RiderLook.card,
                    shape: BoxShape.circle,
                  ),
                  child: RiderIconSpot(drawing, box: 37),
                )
              else
                RiderIconSpot(drawing, box: dense ? 50 : 64),
              SizedBox(height: dense ? 10 : (compact ? 12 : 18)),
              // rider-j8-16: the container label reads title and message once.
              ExcludeSemantics(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: moveraFont(
                    fontSize: dense ? 14 : (compact ? 15 : 19),
                    fontWeight: FontWeight.w700,
                    color: RiderLook.ink,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: moveraFont(
                    fontSize: compact ? 12 : 13.5,
                    fontWeight: FontWeight.w500,
                    color: RiderLook.muted,
                    height: 1.45,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: RiderLook.ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 13,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    actionLabel!,
                    style: moveraFont(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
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
}
