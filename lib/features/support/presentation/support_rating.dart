import 'package:movera_rider/shared/rider_look/rider_look_colors.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

/// Plan job 19 (approved picture "chat end", contract 0.18.231
/// `supportDesk.feedback`): 1–5 stars and an optional comment under a
/// finished chat.
class SupportRating extends StatelessWidget {
  const SupportRating({
    super.key,
    required this.stars,
    required this.onStars,
    required this.comment,
    required this.sending,
    required this.onSend,
  });

  /// 0: not chosen yet.
  final int stars;
  final ValueChanged<int> onStars;
  final TextEditingController comment;
  final bool sending;
  final VoidCallback onSend;

  static const _dark = RiderLook.ink;
  static const _line = RiderLook.fieldFrame;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.supportRatingTitle,
          textAlign: TextAlign.center,
          style: moveraFont(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _dark,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var n = 1; n <= 5; n++)
              Semantics(
                label: l.ratingStarsValue(n),
                button: true,
                selected: n == stars,
                excludeSemantics: true,
                onTap: sending ? null : () => onStars(n),
                child: InkResponse(
                  key: ValueKey('support-ticket-star-$n'),
                  radius: 24,
                  onTap: sending ? null : () => onStars(n),
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      n <= stars
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 40,
                      color: n <= stars
                          ? const Color(0xFFF5B301)
                          : const Color(0xFFB9C2C9),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          keyboardAppearance: MoveraKeyboard.appearance,
          autocorrect: MoveraKeyboard.autocorrect,
          enableSuggestions: MoveraKeyboard.enableSuggestions,
          textInputAction: MoveraKeyboard.action,
          key: const ValueKey('support-ticket-comment'),
          controller: comment,
          maxLength: 2000,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: l.supportCommentHint,
            hintStyle: moveraFont(fontSize: 14, color: RiderLook.muted),
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: border(_line),
            enabledBorder: border(_line),
            focusedBorder: border(_dark),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('support-ticket-comment-send'),
          style: FilledButton.styleFrom(
            backgroundColor: _dark,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(47),
            shape: const StadiumBorder(),
          ),
          onPressed: sending || stars == 0 ? null : onSend,
          child: Text(
            l.supportReplySend,
            style: moveraFont(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}
