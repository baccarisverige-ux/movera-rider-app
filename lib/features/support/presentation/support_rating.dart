import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.supportRatingTitle,
          textAlign: TextAlign.center,
          style: SupportLook.text(
            52 / 3,
            weight: FontWeight.w700,
            letterSpacing: -.3,
            color: SupportLook.ink,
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
                    child: Center(
                      child: CustomPaint(
                        size: const Size.square(104 / 3),
                        painter: _Star(chosen: n <= stars),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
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
          style: SupportLook.text(15),
          decoration: supportFieldLook(l.supportCommentHint),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('support-ticket-comment-send'),
          style: FilledButton.styleFrom(
            backgroundColor: SupportLook.ready,
            foregroundColor: SupportLook.blue,
            disabledBackgroundColor: const Color(0xFFE4E9F0),
            disabledForegroundColor: const Color(0xFF98A1AE),
            elevation: 0,
            minimumSize: const Size.fromHeight(128 / 3),
            shape: const StadiumBorder(),
          ),
          onPressed: sending || stars == 0 ? null : onSend,
          child: Text(
            l.supportReplySend,
            // Its colour is the button's.
            style: moveraFont(fontSize: 44 / 3, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// A thin line star; gold once it is chosen.
class _Star extends CustomPainter {
  const _Star({required this.chosen});

  final bool chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final star = Path()
      ..addPolygon(const [
        Offset(12, 3.2),
        Offset(14.7, 8.8),
        Offset(20.8, 9.6),
        Offset(16.3, 13.8),
        Offset(17.5, 19.9),
        Offset(12, 16.9),
        Offset(6.5, 19.9),
        Offset(7.7, 13.8),
        Offset(3.2, 9.6),
        Offset(9.3, 8.8),
      ], true);
    const gold = Color(0xFFF5B301);
    canvas.scale(size.width / 24);
    if (chosen) canvas.drawPath(star, Paint()..color = gold);
    canvas.drawPath(
      star,
      Paint()
        ..color = chosen ? gold : const Color(0xFFA9B4C2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Star old) => old.chosen != chosen;
}
