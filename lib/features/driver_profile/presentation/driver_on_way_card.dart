import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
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
/// our own design in Movera colours): photo, first
/// name with the verified tick, trips and since-year, the car with its plate
/// on a light blue strip, a black Call and a light blue Chat with an unread
/// dot (redesigned, owner 2026-12-24). A tap on the card opens the driver profile sheet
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
    // At large text and on a narrow phone (320) the plate may stand under
    // the car's name, and the driver's name under the photo; beside them
    // the words had no room.
    final under = large || MediaQuery.sizeOf(context).width < 350;
    final trips = d.tripCount == null
        ? null
        : sinceYear != null
        ? l.dpTripsSince('${d.tripCount}', '$sinceYear')
        : l.driverTripCount(d.tripCount!);
    return Container(
      key: const ValueKey('driver-on-way-card'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: RiderLook.cardShadow,
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      // 185 high at normal text, as the card before it.
      padding: EdgeInsets.fromLTRB(13, 14, 13, inline == null ? 8 : 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: under
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: l.dpOpenProfile,
                  child: InkWell(
                    key: const ValueKey('driver-on-way-open-profile'),
                    onTap: _openProfile,
                    borderRadius: BorderRadius.circular(28),
                    child: _photoAndName(
                      under,
                      _CardPhoto(driver: d),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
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
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -.4,
                                    color: RiderLook.ink,
                                  ),
                                ),
                              ),
                              if (widget.verified)
                                Padding(
                                  padding: const EdgeInsets.only(left: 5),
                                  child: Icon(
                                    Icons.verified_rounded,
                                    size: 20,
                                    color: dpBlue,
                                    semanticLabel: l.dpVerified,
                                  ),
                                ),
                            ],
                          ),
                          if (d.ratingLabel != null || trips != null)
                            _ratingLine(under, d.ratingLabel, trips),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.onMore != null) ...[
                const SizedBox(width: 4),
                // Same label as the old block's ⋯ chip (screen readers and
                // the route tests find it by this label).
                Transform.translate(
                  offset: const Offset(5.5, 0),
                  child: Tooltip(
                    message: l.moreOptions,
                    child: Semantics(
                      button: true,
                      label: l.moreOptions,
                      excludeSemantics: true,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: const ValueKey('waiting-more'),
                          customBorder: const CircleBorder(),
                          onTap: widget.onMore,
                          // 37 to see, 48 to tap.
                          child: Padding(
                            padding: const EdgeInsets.all(5.5),
                            child: Ink(
                              width: 37,
                              height: 37,
                              decoration: const ShapeDecoration(
                                color: RiderLook.card,
                                shape: CircleBorder(),
                              ),
                              child: const Center(
                                child: RiderRideMarkIcon(
                                  RiderRideMark.more,
                                  size: 19.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (d.plate != null || carLine.isNotEmpty) ...[
            const SizedBox(height: 10),
            _carStrip(under, carLine, d.plate),
          ],
          const SizedBox(height: 5),
          Row(
            children: [
              // Same spoken label as the old block's Call chip. Calls off
              // in the trip's zone (0.18.252 callsOn): no Call.
              if (widget.onCall case final onCall?) ...[
                Expanded(
                  child: _PillAction(
                    buttonKey: const ValueKey('waiting-call'),
                    semantics: l.callDriver,
                    label: l.dpCall,
                    fill: RiderLook.ink,
                    words: Colors.white,
                    icon: const RiderRideMarkIcon(
                      RiderRideMark.call,
                      color: Colors.white,
                    ),
                    onTap: onCall,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              // Owner 2026-11-23: "Chatt"; screen readers hear the full word.
              Expanded(
                child: _PillAction(
                  buttonKey: const ValueKey('waiting-chat'),
                  semantics: l.message,
                  label: l.dpChat,
                  fill: const Color(0xFFDCEBFD),
                  words: RiderLook.ink,
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const RiderRideMarkIcon(RiderRideMark.chat),
                      if (unread > 0)
                        Positioned(
                          right: -6,
                          top: -6,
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
              ),
            ],
          ),
          if (inline != null) ...[
            const SizedBox(height: 9),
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

/// The photo and the name column: a row where the name takes the rest. At
/// large text (from 1.6) and on a narrow phone the name stands beside the
/// photo when it fits there, else under it.
Widget _photoAndName(bool under, Widget photo, Widget name) => under
    ? Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [photo, name],
      )
    : Row(
        children: [
          photo,
          const SizedBox(width: 12.5),
          Expanded(child: name),
        ],
      );

/// The gold star, the rating and the trips on one line.
Widget _ratingLine(bool under, String? rating, String? trips) => Row(
  mainAxisSize: under ? MainAxisSize.min : MainAxisSize.max,
  children: [
    if (rating != null) ...[
      const RiderRideMarkIcon(
        RiderRideMark.star,
        size: 14.5,
        color: Color(0xFFFFC83D),
      ),
      const SizedBox(width: 5.5),
    ],
    Flexible(
      child: Text.rich(
        TextSpan(
          children: [
            if (rating != null)
              TextSpan(
                text: rating,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: RiderLook.ink,
                ),
              ),
            if (rating != null && trips != null) const TextSpan(text: ' · '),
            if (trips != null) TextSpan(text: trips),
          ],
        ),
        maxLines: under ? null : 2,
        style: const TextStyle(
          fontSize: 13.3,
          height: 1.3,
          color: RiderLook.sheetSubtitle,
        ),
      ),
    ),
  ],
);

/// The light blue strip: the car's name, and the plate at its right end.
Widget _carStrip(bool under, String carLine, String? plate) {
  final car = Text(
    carLine,
    maxLines: under ? null : 2,
    style: const TextStyle(
      fontSize: 13.7,
      height: 1.25,
      fontWeight: FontWeight.w500,
      color: RiderLook.ink,
    ),
  );
  final badge = plate == null
      ? null
      : FittedBox(
          fit: BoxFit.scaleDown,
          child: SwedishPlate(text: plate),
        );
  return Container(
    constraints: const BoxConstraints(minHeight: 44),
    padding: const EdgeInsets.fromLTRB(14, 6, 7, 6),
    decoration: BoxDecoration(
      color: const Color(0xFFE9F3FE),
      borderRadius: BorderRadius.circular(14.5),
    ),
    child: under
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [if (carLine.isNotEmpty) car, ?badge],
          )
        : Row(
            children: [
              Expanded(child: car),
              if (badge != null) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: badge,
                ),
              ],
            ],
          ),
  );
}

/// A full round button, 38.5 high to see and 48 to tap (Call black, Chat
/// light blue; owner 2026-12-24).
class _PillAction extends StatelessWidget {
  const _PillAction({
    required this.buttonKey,
    required this.semantics,
    required this.label,
    required this.icon,
    required this.fill,
    required this.words,
    required this.onTap,
  });

  final Key buttonKey;
  final String semantics;
  final String label;
  final Widget icon;
  final Color fill;
  final Color words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: semantics,
    excludeSemantics: true,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: buttonKey,
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.75),
          child: Ink(
            decoration: ShapeDecoration(
              color: fill,
              shape: const StadiumBorder(),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38.5),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  // A long word at a large size is written just small enough.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        icon,
                        const SizedBox(width: 8),
                        Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: words,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The card's round photo; without one the first letter, white on blue.
class _CardPhoto extends StatelessWidget {
  const _CardPhoto({required this.driver});

  final MatchedDriver driver;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [RiderLook.blue, Color(0xFF2F7FD6)],
      ),
    ),
    child: DriverPhotoAvatar(
      driver: driver,
      radius: 28,
      backgroundColor: Colors.transparent,
      fallback: Text(
        driver.initial,
        style: const TextStyle(
          fontSize: 21.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    ),
  );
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
