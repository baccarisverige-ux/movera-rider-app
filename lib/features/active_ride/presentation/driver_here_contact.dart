import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/domain/chat_options.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Call and chat; a new message of the driver comes from the right and
/// pushes them out, and they push it back once it is answered or closed
/// (as RidePushCard in the driver app).
class HereContact extends StatefulWidget {
  const HereContact({
    super.key,
    required this.driver,
    required this.rideId,
    required this.onCall,
    this.onChanged,
    this.messages,
  });

  final MatchedDriver driver;
  final String? rideId;

  /// Null: calls are off in the trip's zone (0.18.252 callsOn).
  final VoidCallback? onCall;

  /// Another card is shown, true for a message (the sheet makes room for
  /// it).
  final ValueChanged<bool>? onChanged;

  /// The page's own conversation; null: read here, by [rideId].
  final MessagesController? messages;

  @override
  State<HereContact> createState() => _HereContactState();
}

class _HereContactState extends State<HereContact> {
  late MessagesController _messages = _controllerFor(widget.rideId);
  bool _openingChat = false;

  /// Messages he answered or closed.
  final Set<String> _done = <String>{};
  String? _shown;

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
    unawaited(_messages.loadOptions());
    _shown = switch (_message) {
      final m? => _idOf(m),
      null => null,
    };
  }

  @override
  void didUpdateWidget(HereContact old) {
    super.didUpdateWidget(old);
    if (old.rideId == widget.rideId && old.messages == widget.messages) return;
    _messages.removeListener(_changed);
    if (old.messages == null) _messages.dispose();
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
    if (!mounted) return;
    setState(() {});
    final m = _message;
    final now = m == null ? null : _idOf(m);
    if (now == _shown) return;
    _shown = now;
    widget.onChanged?.call(now != null);
  }

  static String _idOf(ChatMessage m) => m.messageId ?? m.localId ?? m.text;

  /// The newest unread message of the driver or Support, until he answered
  /// or closed it.
  ChatMessage? get _message {
    if (_messages.unreadCount == 0) return null;
    for (final m in _messages.messages.reversed) {
      if (m.sender == ChatMessageSender.rider || m.isSystem) continue;
      return _done.contains(_idOf(m)) ? null : m;
    }
    return null;
  }

  void _close(ChatMessage message) {
    _done.add(_idOf(message));
    _changed();
  }

  void _reply(ChatMessage message, ChatQuickReply reply) {
    if (!_messages.sendQuickReply(reply)) return;
    _close(message);
  }

  Future<void> _openChat() async {
    if (_openingChat) return;
    _openingChat = true;
    try {
      await Navigator.push(
        context,
        BottomToTopTransition(
          chatScreen(
            driverName: widget.driver.displayFirstName,
            rideId: widget.rideId,
            driver: widget.driver,
          ),
        ),
      );
    } finally {
      _openingChat = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    return HerePushCard(
      id: message == null ? 'buttons' : 'message-${_idOf(message)}',
      level: message == null ? 0 : 1,
      child: message == null
          ? _Buttons(
              onCall: widget.onCall,
              onChat: _openChat,
              unread: _messages.unreadCount > 0,
            )
          : HereMessage(
              driver: widget.driver,
              text: message.text,
              replies: _messages.canSendMessages
                  ? _messages.options.shownQuickReplies
                  : const [],
              onReply: (reply) => _reply(message, reply),
              onOpen: _openChat,
              onClose: () => _close(message),
            ),
    );
  }
}

/// A card whose content is pushed out by the next one: a higher [level]
/// comes from the right, a lower one from the left.
class HerePushCard extends StatefulWidget {
  const HerePushCard({
    super.key,
    required this.id,
    required this.level,
    required this.child,
  });

  final String id;
  final int level;
  final Widget child;

  static const time = Duration(milliseconds: 420);
  static const curve = Curves.easeInOutCubic;

  @override
  State<HerePushCard> createState() => _HerePushCardState();
}

class _HerePushCardState extends State<HerePushCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _push =
      AnimationController(vsync: this, duration: HerePushCard.time, value: 1)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && _old != null) {
            setState(() => _old = null);
          }
        });

  /// What goes out.
  (String, Widget)? _old;
  bool _forward = true;

  @override
  void didUpdateWidget(HerePushCard old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    _forward = widget.level >= old.level;
    if (MediaQuery.disableAnimationsOf(context)) {
      _old = null;
      _push.value = 1;
      return;
    }
    _old = (old.id, old.child);
    _push.forward(from: 0);
  }

  @override
  void dispose() {
    _push.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side =
        (_forward ? 1.0 : -1.0) *
        (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    Widget moving(double Function(double t) at, Widget child) =>
        AnimatedBuilder(
          animation: _push,
          child: child,
          builder: (_, child) => FractionalTranslation(
            translation: Offset(
              at(HerePushCard.curve.transform(_push.value)),
              0,
            ),
            child: child,
          ),
        );
    final cards = Stack(
      key: const ValueKey('here-contact-cards'),
      children: [
        if (_old case (final id, final child))
          Positioned(
            key: ValueKey<String>('here-card-$id'),
            top: 0,
            left: 0,
            right: 0,
            child: moving(
              (t) => -side * t,
              IgnorePointer(child: ExcludeSemantics(child: child)),
            ),
          ),
        KeyedSubtree(
          key: ValueKey<String>('here-card-${widget.id}'),
          child: moving((t) => side * (1 - t), widget.child),
        ),
      ],
    );
    return HereCard(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(HereLook.cardRadius),
        child: MediaQuery.disableAnimationsOf(context)
            ? cards
            : AnimatedSize(
                duration: HerePushCard.time,
                curve: HerePushCard.curve,
                alignment: Alignment.topCenter,
                child: cards,
              ),
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.onCall,
    required this.onChat,
    required this.unread,
  });

  final VoidCallback? onCall;
  final VoidCallback onChat;
  final bool unread;

  static Widget _icon(String name) =>
      Image.asset('assets/icons/$name.png', height: 25);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SizedBox(
      height: 90,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onCall != null) ...[
              HereRoundButton(
                tapKey: const ValueKey('waiting-call'),
                label: l.callDriver,
                size: 52,
                onTap: onCall,
                child: _icon('ride_call'),
              ),
              const SizedBox(width: 84),
            ],
            HereRoundButton(
              tapKey: const ValueKey('waiting-chat'),
              label: unread ? '${l.message}, ${l.dpUnreadMessages}' : l.message,
              size: 52,
              onTap: onChat,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _icon('ride_message'),
                  if (unread)
                    const PositionedDirectional(
                      top: -4,
                      end: -5,
                      child: _BlueDot(key: ValueKey('waiting-chat-unread')),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlueDot extends StatelessWidget {
  const _BlueDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 11,
    height: 11,
    decoration: BoxDecoration(
      color: const Color(0xFF058CFF),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
  );
}

/// The driver's words with the server's quick replies in one row that
/// slides; "Write" at its end opens the chat.
class HereMessage extends StatelessWidget {
  const HereMessage({
    super.key,
    required this.driver,
    required this.text,
    required this.replies,
    required this.onReply,
    required this.onOpen,
    required this.onClose,
  });

  final MatchedDriver driver;
  final String text;
  final List<ChatQuickReply> replies;
  final ValueChanged<ChatQuickReply> onReply;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.45;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      key: const ValueKey('driver-msg-card'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 0, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      HerePhoto(driver: driver, size: 36, letter: 15),
                      const PositionedDirectional(
                        start: 27,
                        top: -1,
                        child: _BlueDot(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    button: true,
                    child: GestureDetector(
                      key: const ValueKey('driver-msg-open'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onOpen,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${driver.displayFirstName} · ${l.dmNow}',
                              style: HereLook.text(
                                13,
                                line: 18,
                                color: HereLook.quiet,
                              ),
                            ),
                            Text(
                              text,
                              maxLines: large ? 6 : 3,
                              overflow: TextOverflow.ellipsis,
                              style: HereLook.text(
                                16.5,
                                line: 23,
                                weight: FontWeight.w600,
                                spacing: -.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: HereRoundButton(
                    tapKey: const ValueKey('driver-msg-close'),
                    label: MaterialLocalizations.of(context).closeButtonTooltip,
                    size: 32,
                    onTap: onClose,
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: HereLook.closeMark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (box) => LinearGradient(
              begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
              end: rtl ? Alignment.centerLeft : Alignment.centerRight,
              colors: const [Colors.black, Colors.black, Colors.transparent],
              stops: const [0, .88, 1],
            ).createShader(box),
            child: SingleChildScrollView(
              key: const ValueKey('driver-msg-replies'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.only(end: 44),
              child: Row(
                children: [
                  for (final (i, reply) in replies.indexed)
                    _Answer(
                      key: ValueKey('driver-msg-reply-${reply.id}'),
                      text: reply.textIn(l.localeName),
                      strong: i == 0,
                      onTap: () => onReply(reply),
                    ),
                  _Answer(
                    key: const ValueKey('driver-msg-write'),
                    text: l.hereWrite,
                    strong: replies.isEmpty,
                    onTap: onOpen,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 40 high to see, 48 to tap.
class _Answer extends StatelessWidget {
  const _Answer({
    super.key,
    required this.text,
    required this.strong,
    required this.onTap,
  });

  final String text;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8),
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: ShapeDecoration(
              color: strong ? HereLook.blue : HereLook.paleBlue,
              shape: const StadiumBorder(),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                text,
                maxLines: 1,
                style: HereLook.text(
                  14.5,
                  weight: FontWeight.w500,
                  color: strong ? Colors.white : RiderLook.blueText,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
