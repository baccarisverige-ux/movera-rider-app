import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/features/support/presentation/support_robot.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

/// The parts of every support chat (owner 2026-12-25 23:27, the approved
/// pictures chat-2-1 to chat-2-8; their pixels divided by 3). Each is there
/// once, so that all support chats look the same.
abstract final class SupportLook {
  /// Grey words on white and on the grey cards.
  static const muted = RiderLook.muted;
  static const side = 16.0;

  static const ink = Color(0xFF161A22);

  /// The time, the date and the small grey pills.
  static const grey = Color(0xFF6E7683);

  /// His bubble and the circle with a first letter.
  static const mine = Color(0xFFE6F3FF);

  /// The other side's bubble.
  static const theirs = Color(0xFFF4F5F8);
  static const ring = Color(0xFFEDF0F4);
  static const field = Color(0xFFF1F4F8);
  static const hint = Color(0xFF8A93A0);
  static const blue = Color(0xFF0573E0);

  /// The round button, and Send under the stars, when it can be pressed.
  static const ready = Color(0xFFD9EDFF);

  /// The corners of a bubble and of a card, and the small corner.
  static const round = 46 / 3;
  static const corner = 14 / 3;

  /// Between two messages.
  static const gap = 34 / 3;

  /// Under a white card, the top bar and the write bar.
  static const cardShadow = BoxShadow(
    color: Color(0x0A1C355E),
    blurRadius: 22 / 3,
    offset: Offset(0, 8 / 3),
  );
  static const barShadow = BoxShadow(
    color: Color(0x141C355E),
    blurRadius: 22 / 3,
  );

  static BoxDecoration card() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(round),
    border: Border.all(color: ring, width: 2 / 3),
    boxShadow: const [cardShadow],
  );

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

  static TextStyle bubble({Color color = ink}) =>
      text(46 / 3, height: 66 / 46, letterSpacing: -.2, color: color);

  /// From here on words stand under each other, not side by side.
  static bool large(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= 1.4;
}

/// Movera's picture: the car. With a [name] its first letter; [ai]: the robot.
class SupportPicture extends StatelessWidget {
  const SupportPicture({
    super.key,
    this.name,
    this.size = 44,
    this.ai = false,
    this.writing = false,
  });

  final bool ai;

  /// The robot moves.
  final bool writing;

  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (ai) return SupportRobot(size: size, writing: writing);
    final who = name?.trim() ?? '';
    return ExcludeSemantics(
      child: Container(
        key: const ValueKey('support-picture'),
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: SupportLook.mine,
          shape: BoxShape.circle,
        ),
        child: who.isEmpty
            ? RiderStickerIcon(RiderSticker.carHeadset, size: size * .8)
            : Text(
                who.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: SupportLook.text(
                  size * .42,
                  weight: FontWeight.w700,
                  color: SupportLook.blue,
                ),
              ),
      ),
    );
  }
}

/// The card over the first message: the ride with all its lines (owner
/// 2026-12-25 23:42), and what the conversation is about. Long words wrap;
/// nothing is cut.
class SupportRideCard extends StatelessWidget {
  const SupportRideCard({
    super.key,
    this.ride,
    this.line,
    this.topic,
    this.topicBuilder,
  });

  final SupportRideDetails? ride;

  /// The ride's own line where the [ride] is not known.
  final String? line;
  final String? topic;

  /// Round the row of the topic, when it comes after his choice.
  final Widget Function(Widget row)? topicBuilder;

  static const _icon = Color(0xFF3E4550);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final trip = ride;
    final about = topic;
    final rows = [
      if (trip != null) ...[
        if (trip.name.isNotEmpty)
          _row(_sign(Icons.directions_car_outlined), trip.name),
        if (trip.when.isNotEmpty) _row(_sign(Icons.schedule), trip.when),
        if (trip.from.trim().isNotEmpty)
          _row(
            _place(round: true),
            trip.from,
            said: l.rideHelpLineFrom(trip.from),
          ),
        if (trip.to.trim().isNotEmpty)
          _row(_place(round: false), trip.to, said: l.rideHelpLineTo(trip.to)),
        if (trip.money.isNotEmpty)
          _row(_sign(Icons.payments_outlined), trip.money),
      ] else if (line case final words?)
        _row(_sign(Icons.directions_car_outlined), words),
    ];
    final second = about == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (rows.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: ColoredBox(
                    color: SupportLook.ring,
                    child: SizedBox(height: 2 / 3),
                  ),
                ),
              _row(_sign(Icons.sell_outlined), about),
            ],
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        key: const ValueKey('support-ride-card'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: SupportLook.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...rows,
            if (second != null) topicBuilder?.call(second) ?? second,
          ],
        ),
      ),
    );
  }

  static Widget _sign(IconData icon) => Icon(icon, size: 16, color: _icon);

  static Widget _place({required bool round}) => Center(
    child: Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        border: Border.all(color: _icon, width: 1.6),
        borderRadius: BorderRadius.circular(round ? 4 : 1.2),
      ),
    ),
  );

  Widget _row(Widget sign, String words, {String? said}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox.square(dimension: 16, child: sign),
        const SizedBox(width: 28 / 3),
        Expanded(
          child: Text(
            words,
            semanticsLabel: said,
            style: SupportLook.text(
              40 / 3,
              height: 1.35,
              letterSpacing: -.1,
              color: _icon,
            ),
          ),
        ),
      ],
    ),
  );
}

/// "Friday 25 December", in the middle, over the first message of a day.
class SupportDateLine extends StatelessWidget {
  const SupportDateLine(this.day, {super.key});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final words = L10n.formatDate(day, 'EEEE d MMMM');
    final thisYear = day.year == ServerClock.now().year;
    return Padding(
      padding: const EdgeInsets.only(top: 44 / 3),
      child: Text(
        thisYear ? words : '$words ${day.year}',
        key: const ValueKey('support-date-line'),
        textAlign: TextAlign.center,
        style: SupportLook.text(12, color: SupportLook.grey),
      ),
    );
  }
}

/// What nobody wrote: "Muhammad has joined the conversation", "Closed".
class SupportSystemPill extends StatelessWidget {
  const SupportSystemPill(this.text, {super.key, this.textKey});

  final String text;
  final Key? textKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 44 / 3),
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 38 / 3, vertical: 6),
        decoration: BoxDecoration(
          color: SupportLook.theirs,
          borderRadius: BorderRadius.circular(40 / 3),
        ),
        child: Text(
          text,
          key: textKey,
          textAlign: TextAlign.center,
          style: SupportLook.text(12, color: SupportLook.grey, height: 1.3),
        ),
      ),
    ),
  );
}

/// The time under a bubble; [sent]: the two ticks, only on a message the
/// server has.
class SupportTimeLine extends StatelessWidget {
  const SupportTimeLine(this.text, {super.key, this.sent = false});

  final String text;
  final bool sent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // As high as the ticks: nothing moves when they come.
        const SizedBox(height: 44 / 3),
        Flexible(
          child: Text(
            text,
            style: SupportLook.text(11, color: SupportLook.grey, height: 1.2),
          ),
        ),
        if (sent) ...[
          const SizedBox(width: 10 / 3),
          const ExcludeSemantics(
            child: CustomPaint(
              key: ValueKey('support-sent-ticks'),
              size: Size.square(44 / 3),
              painter: _Ticks(),
            ),
          ),
        ],
      ],
    ),
  );
}

class _Ticks extends CustomPainter {
  const _Ticks();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 24)
      ..drawPath(
        Path()
          ..moveTo(2.5, 12.5)
          ..lineTo(7, 17)
          ..lineTo(15.5, 8)
          ..moveTo(11, 16)
          ..lineTo(12, 17)
          ..lineTo(21, 8),
        Paint()
          ..color = const Color(0xFF7DB9F0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_Ticks old) => false;
}

/// One message: his very light blue at the right, the others' light grey at
/// the left; [below] is the time.
class SupportBubble extends StatelessWidget {
  const SupportBubble({
    super.key,
    required this.text,
    this.mine = true,
    this.below,
    this.sent = false,
    this.near = false,
  });

  final String text;

  /// The same person goes on: closer to the message above.
  final bool near;

  /// The rider wrote it.
  final bool mine;
  final String? below;

  /// The server has it.
  final bool sent;

  static const inside = EdgeInsets.symmetric(horizontal: 46 / 3, vertical: 12);

  static BorderRadius shape({required bool mine}) {
    const round = Radius.circular(SupportLook.round);
    const corner = Radius.circular(SupportLook.corner);
    return BorderRadius.only(
      topLeft: round,
      topRight: round,
      bottomLeft: mine ? round : corner,
      bottomRight: mine ? corner : round,
    );
  }

  @override
  Widget build(BuildContext context) {
    final line = below;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(top: near ? 4 : SupportLook.gap),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Container(
              padding: inside,
              constraints: const BoxConstraints(maxWidth: 880 / 3),
              decoration: BoxDecoration(
                color: mine ? SupportLook.mine : SupportLook.theirs,
                borderRadius: shape(mine: mine),
              ),
              child: Text(
                text,
                textWidthBasis: TextWidthBasis.longestLine,
                style: SupportLook.bubble(),
              ),
            ),
            if (line != null || (mine && sent))
              SupportTimeLine(line ?? '', sent: mine && sent),
          ],
        ),
      ),
    );
  }
}

/// One choice: a white pill with a thin line. [his] of the way it is his
/// message ([SupportBubble]) already.
class SupportChoicePill extends StatelessWidget {
  const SupportChoicePill({super.key, required this.label, this.his = 0});

  final String label;
  final double his;

  static const _high = 112 / 3;

  /// [_high] to the eye, 44 to the finger: this much above and below.
  static const touch = (44 - _high) / 2;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      minHeight: _high + his * 9,
      minWidth: 44,
      maxWidth: his == 0 ? double.infinity : 880 / 3,
    ),
    padding: EdgeInsets.lerp(
      const EdgeInsets.symmetric(horizontal: 44 / 3, vertical: 7),
      SupportBubble.inside,
      his,
    ),
    decoration: BoxDecoration(
      color: Color.lerp(Colors.white, SupportLook.mine, his),
      border: Border.all(
        color: Color.lerp(const Color(0xFFE1E5EB), SupportLook.mine, his)!,
      ),
      borderRadius: BorderRadius.lerp(
        BorderRadius.circular(56 / 3),
        SupportBubble.shape(mine: true),
        his,
      ),
    ),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        label,
        textAlign: his == 0 ? TextAlign.center : TextAlign.start,
        style: TextStyle.lerp(
          SupportLook.text(
            44 / 3,
            weight: FontWeight.w500,
            letterSpacing: -.2,
            color: SupportLook.ink,
          ),
          SupportLook.bubble(),
          his,
        ),
      ),
    ),
  );
}

/// The white bar at the foot: [error] and the field over a soft shadow.
class SupportWriteBar extends StatelessWidget {
  const SupportWriteBar({super.key, required this.field, this.error});

  final Widget field;
  final Widget? error;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      boxShadow: [SupportLook.barShadow],
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40 / 3, 40 / 3, 40 / 3, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [?error, field],
        ),
      ),
    ),
  );
}

/// Why something did not go through, over the field.
class SupportErrorLine extends StatelessWidget {
  const SupportErrorLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: SupportLook.text(13, color: const Color(0xFFB42318)),
      ),
    ),
  );
}

/// The light grey field and the round send button: grey, and light blue once
/// there is something to send.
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
    this.empty = false,
    this.maxLength,
    this.onDone,
  });

  /// Nothing is written yet: the button is grey.
  final bool empty;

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

  /// The keyboard's own Done key; null: it only closes the keyboard.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final ready = sending || (onSend != null && !empty);
    return Row(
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
            style: SupportLook.text(15, color: SupportLook.ink),
            decoration: supportFieldLook(hint),
          ),
        ),
        const SizedBox(width: 34 / 3),
        Semantics(
          button: true,
          enabled: onSend != null && !empty,
          label: sendLabel,
          onTap: onSend,
          child: ExcludeSemantics(
            child: Material(
              color: ready ? SupportLook.ready : const Color(0xFFF1F3F6),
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
                            color: SupportLook.blue,
                          ),
                        )
                      : Icon(
                          Icons.arrow_upward_rounded,
                          size: 24,
                          color: ready
                              ? SupportLook.blue
                              : const Color(0xFFA3ABB7),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The button over the whole foot, where nothing can be written.
class SupportWideButton extends StatelessWidget {
  const SupportWideButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: SupportLook.ready,
      foregroundColor: SupportLook.blue,
      elevation: 0,
      minimumSize: const Size.fromHeight(48),
      shape: const StadiumBorder(),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: moveraFont(fontSize: 15, fontWeight: FontWeight.w600),
    ),
  );
}

/// A light grey pill without a line round it.
InputDecoration supportFieldLook(String hint) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: SupportLook.text(15, color: SupportLook.hint),
    hintMaxLines: 3,
    counterText: '',
    filled: true,
    fillColor: SupportLook.field,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: border,
  );
}
