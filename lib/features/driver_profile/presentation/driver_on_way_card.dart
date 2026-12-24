import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/messages/domain/chat_options.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/features/driver_arriving/presentation/driver_photo_avatar.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_profile_sheet.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// v0.18.155 "driver on the way" card (owner 2026-11-20 "Now build all";
/// our own design in Movera colours): photo with a rating badge, first
/// name with the verified tick, trips and since-year, a Swedish-style plate
/// with the car model and colour, a large filled Call and a soft Message
/// with an unread dot. A tap on the card opens the driver profile sheet
/// (one read, cached; no polling); when the zone turns the profile off or
/// the read fails, [onOpenProfile] opens the simple page as before.
///
/// Same parameters as WaitingDriverCard, so the waiting sheet swaps one
/// line (a separate hook change, after rider #676).
class DriverOnWayCard extends StatefulWidget {
  const DriverOnWayCard({
    super.key,
    required this.driver,
    this.rideId,
    required this.onOpenProfile,
    this.onCall,
    this.onMore,
    this.verified = true,
    this.now,
    @visibleForTesting this.messages,
  });

  /// Test seam: the trip's conversation (production: the shared one of
  /// [rideId], on the app's chat transport).
  final MessagesController? messages;

  final MatchedDriver? driver;
  final String? rideId;
  final VoidCallback onOpenProfile;

  /// Null: calls are off in the trip's zone (0.18.252 callsOn), no button.
  final VoidCallback? onCall;
  final VoidCallback? onMore;

  /// A matched driver is an approved one; the profile read says it exactly.
  final bool verified;
  final DateTime? now;

  @override
  State<DriverOnWayCard> createState() => _DriverOnWayCardState();
}

class _DriverOnWayCardState extends State<DriverOnWayCard> {
  late MessagesController _messages = _controllerFor(widget.rideId);
  bool _opening = false;

  /// Driver messages the rider dismissed with a quick reply (by id).
  final Set<String> _dismissed = <String>{};

  bool get _ownsMessages => widget.messages == null;

  MessagesController _controllerFor(String? rideId) {
    final given = widget.messages;
    if (given != null) return given;
    final id = rideId?.trim() ?? '';
    return MessagesController.forRide(
      id,
      transport: id.isEmpty ? null : AppScope.instance.tripMessages,
    );
  }

  @override
  void initState() {
    super.initState();
    _messages.addListener(_changed);
    // Owner 2026-11-23: the server's quick replies (chat options) for the
    // inline message card.
    unawaited(_messages.loadOptions());
  }

  @override
  void didUpdateWidget(DriverOnWayCard old) {
    super.didUpdateWidget(old);
    if (old.rideId == widget.rideId) return;
    _messages.removeListener(_changed);
    if (_ownsMessages) _messages.dispose();
    _messages = _controllerFor(widget.rideId)..addListener(_changed);
    unawaited(_messages.loadOptions());
  }

  @override
  void dispose() {
    _messages.removeListener(_changed);
    if (_ownsMessages) _messages.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _openProfile() async {
    if (_opening) return;
    _opening = true;
    try {
      final rideId = widget.rideId;
      final driver = widget.driver;
      final shown =
          rideId != null &&
          driver != null &&
          await showDriverProfileSheet(context, tripId: rideId, driver: driver);
      if (!shown && mounted) widget.onOpenProfile();
    } finally {
      _opening = false;
    }
  }

  Future<void> _openChat(String name) async {
    await Navigator.push(
      context,
      BottomToTopTransition(
        chatScreen(
          driverName: name,
          rideId: widget.rideId,
          driver: widget.driver,
        ),
      ),
    );
  }

  /// The driver's latest unread message, unless dismissed.
  ChatMessage? get _inlineMessage {
    if (_messages.unreadCount == 0) return null;
    for (final m in _messages.messages.reversed) {
      if (m.sender == ChatMessageSender.rider || m.isSystem) continue;
      final id = m.messageId ?? m.localId ?? m.text;
      return _dismissed.contains(id) ? null : m;
    }
    return null;
  }

  void _reply(ChatMessage message, ChatQuickReply reply) {
    if (!_messages.sendQuickReply(reply)) return;
    setState(
      () =>
          _dismissed.add(message.messageId ?? message.localId ?? message.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final d = widget.driver;
    if (d == null) return const SizedBox.shrink();
    final years = d.yearsOnMovera;
    final sinceYear = years == null
        ? null
        : (widget.now ?? DateTime.now()).year - years;
    final unread = _messages.unreadCount;
    final car = [
      d.vehicleMake,
      d.vehicleModel,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
    final carLine = [
      if (car.isNotEmpty) car,
      if ((d.vehicleColor ?? '').isNotEmpty) d.vehicleColor!,
    ].join(' · ');
    final inline = _inlineMessage;
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    // The plate stands under the driver: at large text, and on a narrow
    // phone (320), where beside him it left no room for his name.
    final under = large || MediaQuery.sizeOf(context).width < 350;
    return Container(
      key: const ValueKey('driver-on-way-card'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
        border: Border.all(color: const Color(0xFFE6EBF1)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // M1 (large text, from 1.6): the plate and the car line stand
          // under the driver at full width; beside him they left the name
          // a few points. A narrow phone the same (320).
          (under ? Column.new : Row.new)(
            crossAxisAlignment: under
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.start,
            children: [
              _expandedUnless(
                under,
                Semantics(
                  button: true,
                  label: l.dpOpenProfile,
                  child: InkWell(
                    key: const ValueKey('driver-on-way-open-profile'),
                    onTap: _openProfile,
                    borderRadius: BorderRadius.circular(14),
                    child: _photoAndName(
                      under,
                      DriverRatedPhoto(driver: d, radius: 30),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: under
                                ? MainAxisSize.min
                                : MainAxisSize.max,
                            children: [
                              Flexible(
                                child: Text(
                                  d.displayFirstName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: dpNavy,
                                  ),
                                ),
                              ),
                              if (widget.verified)
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Icon(
                                    Icons.verified_rounded,
                                    size: 18,
                                    color: dpBlue,
                                    semanticLabel: l.dpVerified,
                                  ),
                                ),
                            ],
                          ),
                          if (d.tripCount != null && sinceYear != null)
                            Text(
                              l.dpTripsSince('${d.tripCount}', '$sinceYear'),
                              maxLines: 2,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: dpMuted,
                              ),
                            )
                          else if (d.tripCount != null)
                            Text(
                              l.driverTripCount(d.tripCount!),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: dpMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (d.plate != null || carLine.isNotEmpty) ...[
                if (under)
                  const SizedBox(height: 10)
                else
                  const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: under ? double.infinity : 150,
                  ),
                  child: Column(
                    crossAxisAlignment: under
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.end,
                    children: [
                      if (d.plate != null)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SwedishPlate(text: d.plate!),
                        ),
                      if (carLine.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          carLine,
                          maxLines: under ? null : 2,
                          textAlign: under ? TextAlign.start : TextAlign.end,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: dpNavy,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._callAndChat(large, [
                // Same spoken label as the old block's Call chip. Calls off
                // in the trip's zone (0.18.252 callsOn): no Call.
                if (widget.onCall case final onCall?)
                  _RoundAction(
                    buttonKey: const ValueKey('waiting-call'),
                    semantics: l.callDriver,
                    label: l.dpCall,
                    icon: const Icon(
                      Icons.call_outlined,
                      size: 22,
                      color: dpNavy,
                    ),
                    onTap: onCall,
                  ),
                // Owner 2026-11-23: "Chatt"; screen readers hear the full word.
                _RoundAction(
                  buttonKey: const ValueKey('waiting-chat'),
                  semantics: l.message,
                  label: l.dpChat,
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 21,
                        color: dpNavy,
                      ),
                      if (unread > 0)
                        Positioned(
                          right: -6,
                          top: -8,
                          child: Semantics(
                            label: l.dpUnreadMessages,
                            child: Container(
                              key: const ValueKey('waiting-chat-unread'),
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5484D),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  onTap: () => _openChat(d.displayFirstName),
                ),
              ]),
              if (widget.onMore != null)
                // Same label as the old block's ⋯ chip (screen readers and
                // the route tests find it by this label).
                _RoundAction(
                  buttonKey: const ValueKey('waiting-more'),
                  semantics: l.moreOptions,
                  tooltip: l.moreOptions,
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    size: 24,
                    color: dpNavy,
                  ),
                  onTap: widget.onMore!,
                ),
            ],
          ),
          if (inline != null) ...[
            const SizedBox(height: 14),
            DriverMessageCard(
              from: l.dpFromDriver(d.displayFirstName),
              text: inline.text,
              replies: _messages.canSendMessages
                  ? _messages.options.shownQuickReplies
                  : const [],
              language: l.localeName,
              onOpen: () => _openChat(d.displayFirstName),
              onReply: (reply) => _reply(inline, reply),
            ),
          ],
        ],
      ),
    );
  }
}

/// The photo and the name column. Below 1.6 a row where the name takes
/// the rest; M1 (large text, from 1.6) the name stands beside the photo
/// when it fits there, else under it. A function, not a widget, so the
/// tree below 1.6 is the same as before.
Widget _photoAndName(bool large, Widget photo, Widget name) => large
    ? Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [photo, name],
      )
    : Row(
        children: [
          photo,
          const SizedBox(width: 12),
          Expanded(child: name),
        ],
      );

/// Call and Chat, 18 apart, then the room up to ⋯. M1 (large text, from
/// 1.6): they wrap inside that room, so a long word ("Appeler") does not
/// push the row past the card; ⋯ stays at the right end. Below 1.6 exactly
/// as before. Chat alone when calls are off (0.18.252 callsOn).
List<Widget> _callAndChat(bool large, List<Widget> buttons) => large
    ? [Expanded(child: Wrap(spacing: 18, runSpacing: 10, children: buttons))]
    : [
        for (final (i, button) in buttons.indexed) ...[
          if (i > 0) const SizedBox(width: 18),
          button,
        ],
        const Spacer(),
      ];

/// A round white button with a hair border and an optional small label
/// under it (Ring / Chatt / ⋯, owner 2026-11-23 B2).
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.buttonKey,
    required this.semantics,
    required this.icon,
    required this.onTap,
    this.label,
    this.tooltip,
  });

  final Key buttonKey;
  final String semantics;
  final String? label;
  final String? tooltip;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: Color(0xFFE7EBEE))),
        child: InkWell(
          key: buttonKey,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(dimension: 48, child: Center(child: icon)),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tooltip != null)
          Tooltip(message: tooltip!, child: button)
        else
          button,
        if (label != null) ...[
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: Text(
              label!,
              maxLines: 1,
              style: const TextStyle(fontSize: 13, color: dpNavy),
            ),
          ),
        ],
      ],
    );
  }
}

/// The driver's photo, plain round (no ring), with the ★ rating badge.
class DriverRatedPhoto extends StatelessWidget {
  const DriverRatedPhoto({
    super.key,
    required this.driver,
    this.radius = 30,
    this.photoKey,
  });

  final MatchedDriver driver;
  final double radius;
  final Key? photoKey;

  @override
  Widget build(BuildContext context) {
    final d = driver;
    // M1 (large text, from 1.6): the ★ badge grows wider than the photo,
    // so it takes its own room under it instead of lying over the name.
    // Below 1.6 exactly as before.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final avatar = DriverPhotoAvatar(
      driver: d,
      radius: radius,
      fallback: Text(
        d.initial,
        style: TextStyle(
          fontSize: radius * 0.6,
          fontWeight: FontWeight.w700,
          color: dpNavy,
        ),
      ),
    );
    final badge = d.ratingLabel == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: dpNavy,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(
              '★ ${d.ratingLabel}',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          );
    if (large) {
      return Column(
        key: photoKey,
        mainAxisSize: MainAxisSize.min,
        children: [
          avatar,
          if (badge != null)
            Transform.translate(offset: const Offset(0, -9), child: badge),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: badge != null ? 8 : 0),
      child: Stack(
        key: photoKey,
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          avatar,
          if (badge != null) Positioned(bottom: -9, child: badge),
        ],
      ),
    );
  }
}

/// Owner 2026-11-23: a new driver message, inline under the buttons — the
/// driver app's TripChatCard look (#202A30, `Från <name>`, two lines, an
/// arrow that opens the chat) with the server's quick replies as dark
/// chips that send and dismiss.
class DriverMessageCard extends StatelessWidget {
  const DriverMessageCard({
    super.key,
    required this.from,
    required this.text,
    required this.replies,
    required this.language,
    required this.onOpen,
    required this.onReply,
  });

  final String from;
  final String text;
  final List<ChatQuickReply> replies;
  final String language;
  final VoidCallback onOpen;
  final ValueChanged<ChatQuickReply> onReply;

  static const Color background = Color(0xFFFFFFFF);

  // Owner 2026-11-30 (arrived-final-v6.png): a white card with a thin
  // border and a soft shadow; a green dot + "Meddelande från föraren" + the
  // time; the driver text in a grey bubble (tap opens the chat); "Svara med
  // ett tryck" and the quick replies as two equal pills (black, then
  // white with a black border). Same replies and behaviour as before.
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget pill(ChatQuickReply reply, bool first) => Material(
      color: first ? const Color(0xFF111111) : Colors.white,
      shape: StadiumBorder(
        side: first
            ? BorderSide.none
            : const BorderSide(color: Color(0xFF111111), width: 1.4),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => onReply(reply),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                reply.textIn(language),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: first ? Colors.white : const Color(0xFF111111),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      label: from,
      container: true,
      child: Container(
        key: const ValueKey('driver-msg-card'),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE6E8EB)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x12000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF16A34A),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.dmHeader,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4B5563),
                    ),
                  ),
                ),
                Text(
                  l.dmNow,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              key: const ValueKey('driver-msg-open'),
              onTap: onOpen,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFF1F3F5),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                    bottomLeft: Radius.circular(4),
                  ),
                ),
                child: Text(
                  text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF111111),
                    height: 1.3,
                  ),
                ),
              ),
            ),
            if (replies.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                l.dmReplyOneTap,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF6B7280),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var k = 0; k < replies.length && k < 2; k++) ...[
                    if (k > 0) const SizedBox(width: 10),
                    Expanded(child: pill(replies[k], k == 0)),
                  ],
                ],
              ),
              if (replies.length > 2) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final reply in replies.skip(2)) pill(reply, false),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Owner 2026-11-30 (other-sheets mockups, "Now build all"): the number
/// plate as a small premium badge: white, thin black border, black text
/// (was the EU-style plate of 2026-11-23).
class SwedishPlate extends StatelessWidget {
  const SwedishPlate({super.key, required this.text, this.small = false});
  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) => PlateBadge(text: text, small: small);
}

/// White badge, 1.4 px black border, black bold text (plate and PIN).
class PlateBadge extends StatelessWidget {
  const PlateBadge({
    super.key,
    required this.text,
    this.small = false,
    this.label,
  });

  final String text;
  final bool small;

  /// A small grey word before the text ("PIN").
  final String? label;

  @override
  Widget build(BuildContext context) {
    final h = small ? 24.0 : 32.0;
    // M1: from text 1.6 the plate grows with its letters (at 32 high they
    // were cut). Below 1.6 exactly as before.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    return Container(
      key: const ValueKey('swedish-plate'),
      height: large ? null : h,
      constraints: large ? BoxConstraints(minHeight: h) : null,
      padding: EdgeInsets.symmetric(
        horizontal: small ? 8 : 12,
        vertical: large ? 2 : 0,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(small ? 7 : 9),
        border: Border.all(color: const Color(0xFF111111), width: 1.4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: TextStyle(
                fontSize: small ? 9 : 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: const Color(0xFF6B7280),
              ),
            ),
            SizedBox(width: small ? 4 : 6),
          ],
          Text(
            text.toUpperCase(),
            style: TextStyle(
              fontSize: small ? 12.5 : 16,
              fontWeight: FontWeight.w800,
              letterSpacing: small ? 1 : 1.6,
              color: const Color(0xFF111111),
            ),
          ),
        ],
      ),
    );
  }
}

/// [child] in an [Expanded] inside the row, as it is at ordinary text; in
/// the column of large text it takes its own height.
Widget _expandedUnless(bool large, Widget child) =>
    large ? child : Expanded(child: child);
