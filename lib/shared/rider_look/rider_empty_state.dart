import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';
import 'rider_sticker.dart';

/// "Nothing here yet" in the new look, with the sizes of the app's empty
/// state before it and the same words for a screen reader.
class RiderEmptyState extends StatelessWidget {
  const RiderEmptyState({
    super.key,
    required this.sticker,
    required this.title,
    required this.message,
    this.compact = false,
    this.actionLabel,
    this.onAction,
  });

  final RiderSticker sticker;
  final String title;
  final String message;

  /// Inside a page or a card: a small drawing in a blue round.
  final bool compact;
  final String? actionLabel;
  final VoidCallback? onAction;

  static const _muted = Color(0xFF5C656C);

  static TextStyle _text(double size, FontWeight weight, Color color) =>
      moveraFont(fontSize: size, fontWeight: weight, color: color);

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '${title.trimRight()}. $message',
    child: SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 24,
          vertical: compact ? 10 : 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact)
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: RiderLook.blueFill,
                  shape: BoxShape.circle,
                ),
                child: RiderStickerIcon(sticker, size: 37),
              )
            else
              RiderStickerIcon(sticker, size: 64),
            SizedBox(height: compact ? 12 : 18),
            // The label above reads the title and the message once.
            ExcludeSemantics(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: _text(compact ? 15 : 19, FontWeight.w700, RiderLook.ink),
              ),
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: _text(
                  compact ? 12 : 13.5,
                  FontWeight.w500,
                  _muted,
                ).copyWith(height: 1.45),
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
                  style: _text(13.5, FontWeight.w600, Colors.white),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
