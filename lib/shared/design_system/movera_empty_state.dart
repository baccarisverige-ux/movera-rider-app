import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

class MoveraEmptyState extends StatelessWidget {
  const MoveraEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
    this.dense = false,
    this.riderLook = false,
    this.sticker,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  /// The Wallet tab (Payments type scale, picture 1a): a 40 pt circle and
  /// 14 / 12 pt text. Only with [compact].
  final bool dense;

  /// The colours of the rider look, for a page that has it.
  final bool riderLook;

  /// A drawing in place of the icon in its circle.
  final RiderSticker? sticker;

  static const _ink = Color(0xFF1D252C);
  static const _muted = Color(0xFF5C656C);
  static const _soft = Color(0xFFF1F5F7);
  static const _accent = Color(0xFF2D5878);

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
              if (sticker case final sticker?)
                RiderStickerIcon(sticker, size: dense ? 50 : 64)
              else
                Container(
                  width: dense ? 40 : (compact ? 48 : 64),
                  height: dense ? 40 : (compact ? 48 : 64),
                  decoration: BoxDecoration(
                    color: riderLook ? RiderLook.blueFill : _soft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: riderLook ? RiderLook.blueText : _accent,
                    size: dense ? 20 : (compact ? 24 : 30),
                  ),
                ),
              SizedBox(height: dense ? 10 : (compact ? 12 : 18)),
              // rider-j8-16: the container label reads title and message once.
              ExcludeSemantics(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: moveraFont(
                    fontSize: dense ? 14 : (compact ? 15 : 19),
                    fontWeight: FontWeight.w700,
                    color: riderLook ? RiderLook.ink : _ink,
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
                    color: riderLook ? RiderLook.muted : _muted,
                    height: 1.45,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: riderLook ? RiderLook.ink : _ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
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
