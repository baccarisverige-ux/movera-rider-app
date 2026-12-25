import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

/// Words on the support pages (the approved pictures of 2026-12-25).
abstract final class SupportLook {
  /// Grey words on white and on the grey cards.
  static const muted = RiderLook.muted;
  static const side = 16.0;

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = RiderLook.ink,
    double? height,
    double letterSpacing = 0,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  /// From here on words stand under each other, not side by side.
  static bool large(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= 1.4;
}

/// The grey card at the top of a conversation and of a new message: the car,
/// what it is about, the ride, its places, price and payment, and the status.
class SupportRideCard extends StatelessWidget {
  const SupportRideCard({
    super.key,
    required this.title,
    this.below,
    this.when,
    this.status,
    this.ride,
    this.money,
  });

  final String title;

  /// The line under the title; the ride's own when there is a [ride].
  final String? below;

  /// In place of the ride's own line, where [title] is its name already.
  final String? when;
  final String? status;
  final SupportRideDetails? ride;

  /// In place of the ride's own price and payment.
  final String? money;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final trip = ride;
    final under = when ?? trip?.below ?? below;
    final paid = trip?.money ?? money;
    final state = status == null
        ? null
        : Text(
            status!,
            key: const ValueKey('support-card-status'),
            style: SupportLook.text(13, color: SupportLook.muted),
          );
    final large = SupportLook.large(context);
    return Container(
      key: const ValueKey('support-ride-card'),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 15),
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Row(
              children: [
                const RiderStickerIcon(RiderSticker.carHeadset, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RiderWholeWords(
                        title,
                        style: SupportLook.text(
                          16,
                          weight: FontWeight.w600,
                          letterSpacing: -.13,
                        ),
                      ),
                      if (under != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          under,
                          style: SupportLook.text(13, color: SupportLook.muted),
                        ),
                      ],
                      if (large) ?state,
                    ],
                  ),
                ),
                if (!large && state != null) ...[
                  const SizedBox(width: 8),
                  // Beside the title, not the whole head.
                  SizedBox(
                    height: 44,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 90),
                      child: Align(
                        alignment: const Alignment(1, -.75),
                        widthFactor: 1,
                        child: state,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trip != null || paid != null) ...[
            Container(
              height: 1,
              margin: const EdgeInsets.only(top: 11, bottom: 6),
              color: RiderLook.cardLine,
            ),
            if (trip != null) ...[
              _place(context, trip.from, l.rideHelpLineFrom, round: true),
              _place(context, trip.to, l.rideHelpLineTo, round: false),
            ],
            if (paid != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  paid,
                  style: SupportLook.text(13, color: SupportLook.muted),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _place(
    BuildContext context,
    String place,
    String Function(String) said, {
    required bool round,
  }) => Padding(
    padding: const EdgeInsets.only(top: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // In the middle of the first line, also with large text.
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(13.3) * 1.25,
          child: Center(
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                border: Border.all(color: RiderLook.ink, width: 1.7),
                borderRadius: BorderRadius.circular(round ? 3.5 : 1.2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            place,
            semanticsLabel: said(place),
            style: SupportLook.text(13.3, height: 1.25),
          ),
        ),
      ],
    ),
  );
}

/// The writing field and the round send button, as in the driver chat.
class SupportWriteField extends StatelessWidget {
  const SupportWriteField({
    super.key,
    required this.fieldKey,
    required this.sendKey,
    required this.controller,
    required this.hint,
    required this.sendLabel,
    required this.sending,
    required this.onSend,
    this.enabled = true,
    this.maxLength,
    this.onDone,
    this.closedLook = false,
  });

  final Key fieldKey;
  final Key sendKey;
  final TextEditingController controller;
  final String hint;
  final String sendLabel;
  final bool sending;

  /// Null: nothing to send yet.
  final VoidCallback? onSend;
  final bool enabled;
  final int? maxLength;

  /// The button is grey, as in the driver chat, while [onSend] is null
  /// (not while it sends).
  final bool closedLook;

  /// The keyboard's own Done key; null: it only closes the keyboard.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) =>
      _row(closed: closedLook && onSend == null && !sending);

  Widget _row({required bool closed}) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: TextField(
          keyboardAppearance: MoveraKeyboard.appearance,
          autocorrect: MoveraKeyboard.autocorrect,
          enableSuggestions: MoveraKeyboard.enableSuggestions,
          textInputAction: MoveraKeyboard.action,
          key: fieldKey,
          controller: controller,
          enabled: enabled,
          maxLength: maxLength,
          minLines: 1,
          maxLines: 4,
          onSubmitted: onDone == null ? null : (_) => onDone!(),
          style: SupportLook.text(15),
          decoration: supportFieldLook(hint),
        ),
      ),
      const SizedBox(width: 9),
      Semantics(
        button: true,
        enabled: onSend != null,
        label: sendLabel,
        onTap: onSend,
        child: ExcludeSemantics(
          child: Material(
            color: closed ? RiderLook.softButton : RiderLook.ink,
            shape: const CircleBorder(),
            child: InkWell(
              key: sendKey,
              customBorder: const CircleBorder(),
              onTap: onSend,
              child: SizedBox.square(
                dimension: 48,
                child: sending
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        Icons.arrow_upward_rounded,
                        size: 24,
                        color: closed ? const Color(0xFF8A909B) : Colors.white,
                      ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// White, with a thin grey line round it.
InputDecoration supportFieldLook(String hint) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: SupportLook.text(15, color: SupportLook.muted),
    hintMaxLines: 3,
    counterText: '',
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    border: border(RiderLook.fieldFrame),
    enabledBorder: border(RiderLook.fieldFrame),
    disabledBorder: border(RiderLook.fieldFrame),
    focusedBorder: border(RiderLook.fieldFrame),
  );
}

/// One message: the rider's black at the right, Movera's grey at the left;
/// [below] is who wrote it and when.
class SupportBubble extends StatelessWidget {
  const SupportBubble({
    super.key,
    required this.text,
    this.mine = true,
    this.below,
    this.opening = false,
  });

  final String text;

  /// The rider wrote it.
  final bool mine;
  final String? below;

  /// In "Get help with this ride" (its approved film): larger words, and
  /// Movera's small corner is beside the car picture.
  final bool opening;

  static const _round = Radius.circular(18);
  static const _corner = Radius.circular(5);

  @override
  Widget build(BuildContext context) {
    final line = below;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: opening ? 15.3 : 10),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Container(
              padding: opening
                  ? const EdgeInsets.symmetric(horizontal: 14.7, vertical: 10.7)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              constraints: BoxConstraints(maxWidth: opening ? 283 : 290),
              decoration: BoxDecoration(
                color: mine ? RiderLook.ink : RiderLook.card,
                borderRadius: BorderRadius.only(
                  topLeft: mine || !opening ? _round : _corner,
                  topRight: _round,
                  bottomLeft: mine || opening ? _round : _corner,
                  bottomRight: mine ? _corner : _round,
                ),
              ),
              child: Text(
                text,
                textWidthBasis: opening
                    ? TextWidthBasis.longestLine
                    : TextWidthBasis.parent,
                style: SupportLook.text(
                  opening ? 14.7 : 14.5,
                  height: opening ? 1.41 : 1.3,
                  color: mine ? Colors.white : RiderLook.ink,
                ),
              ),
            ),
            if (line != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Text(
                  line,
                  style: SupportLook.text(11.5, color: SupportLook.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Contract 0.18.305 `supportDesk.joinedLine` (approved picture
/// admin-support-chat-5): the server's sentence in the middle, no bubble;
/// the first name in it is darker.
class SupportJoinedLine extends StatelessWidget {
  const SupportJoinedLine({super.key, required this.text, this.name});

  final String text;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final who = name?.trim() ?? '';
    final at = who.isEmpty ? -1 : text.indexOf(who);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 16),
      child: Text.rich(
        key: const ValueKey('support-joined-line'),
        TextSpan(
          children: at < 0
              ? [TextSpan(text: text)]
              : [
                  TextSpan(text: text.substring(0, at)),
                  TextSpan(
                    text: who,
                    style: SupportLook.text(13, weight: FontWeight.w600),
                  ),
                  TextSpan(text: text.substring(at + who.length)),
                ],
        ),
        textAlign: TextAlign.center,
        style: SupportLook.text(13, color: SupportLook.muted),
      ),
    );
  }
}
