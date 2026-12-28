import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/domain/chat_options.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/features/messages/domain/trip_call_transport.dart';
import 'package:movera_rider/features/messages/presentation/chat_appbar.dart';
import 'package:movera_rider/features/messages/presentation/chat_extras.dart';
import 'package:movera_rider/features/messages/presentation/trip_call.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/custom_textfield.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_empty_state.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

class Chat extends StatefulWidget {
  const Chat({
    super.key,
    this.driverName,
    this.rideId,
    this.controller,
    this.callTransport,
    this.driver,
  });

  /// Owner 2026-11-23 (chat v2): the driver, for the photo and the plate
  /// in the header. Null: the name only.
  final MatchedDriver? driver;

  final String? driverName;
  final String? rideId;

  /// Optional injection seam for widget tests. Without it the screen opens
  /// the ride's shared conversation, on the live wire's transport where
  /// there is one (contract v0.5.4) and read-only in the demo.
  final MessagesController? controller;

  /// Test seam for the masked call; defaults to the app's.
  final TripCallTransport? callTransport;

  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final MessagesController _chat;

  /// The call answer ("Calls coming soon – use the chat"), above the write
  /// field for a few seconds: never over the field or the send button.
  String? _callNotice;
  Timer? _callNoticeTimer;

  void _showCallNotice(String text) {
    if (!mounted) return;
    _callNoticeTimer?.cancel();
    setState(() => _callNotice = text);
    _callNoticeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _callNotice = null);
    });
  }

  late final bool _ownsController = widget.controller == null;
  int _shownCount = 0;

  @override
  void initState() {
    super.initState();
    final rideId = widget.rideId?.trim() ?? '';
    _chat =
        widget.controller ??
        MessagesController.forRide(
          rideId,
          transport: rideId.isEmpty ? null : AppScope.instance.tripMessages,
        );
    _shownCount = _chat.messages.length;
    _chat.addListener(_onConversationChanged);
    _chat.onSendFailed = _onSendFailed;
    // v0.18.56 §78 `chat.stream`: the page is read once; new messages come
    // from the trip stream's `message` events (no poll).
    unawaited(_chat.refresh());
    unawaited(_chat.loadOptions());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The read mark notifies the trip's shared conversation at once, and
      // its other listeners (the driver card's unread badge) rebuild. In
      // initState that ran while the chat was building ("setState() called
      // during build"), so it lands right after the chat's first frame.
      if (!mounted) return;
      _chat.markAllRead();
      _scrollToEnd(jump: true);
    });
  }

  @override
  void dispose() {
    _chat.removeListener(_onConversationChanged);
    _chat.onSendFailed = null;
    if (_ownsController) _chat.dispose();
    _callNoticeTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onConversationChanged() {
    if (!mounted) return;
    // The rider is looking at the conversation: what arrives is read.
    if (_chat.unreadCount > 0) {
      _chat.markAllRead();
      return;
    }
    final grew = _chat.messages.length > _shownCount;
    _shownCount = _chat.messages.length;
    setState(() {});
    if (grew) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
    }
  }

  void _onSendFailed(ChatMessage message, Object error) {
    if (!mounted) return;
    MoveraToast.show(context, context.l10n.chatSendFailed);
  }

  void _send() {
    if (!_chat.send(_messageController.text)) return;
    _messageController.clear();
  }

  void _sendQuickReply(ChatQuickReply reply) {
    if (_chat.sendQuickReply(reply)) HapticFeedback.selectionClick();
  }

  Future<void> _translate(ChatMessage message) async {
    final answer = await _chat.translate(message);
    if (!mounted || answer == null) return;
    switch (answer) {
      case ChatTranslated():
        break;
      case ChatTranslationComingSoon():
        MoveraToast.show(context, context.l10n.chatTranslationComingSoon);
      case ChatTranslationFailed() || ChatTranslationOff():
        MoveraToast.show(context, context.l10n.chatTranslateFailed);
    }
  }

  /// Q81: "Problem? Use Support or SOS" — the server's line in the app
  /// language, else the app's own text.
  String _headerLine(BuildContext context) =>
      _chat.options.headerLine[context.l10n.localeName] ??
      context.l10n.chatHeaderLine;

  void _scrollToEnd({bool jump = false}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if (jump) {
      _scrollController.jumpTo(target);
      return;
    }
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  TripCallTransport? _defaultCallTransport() => AppScope.instance.tripCall;

  @override
  Widget build(BuildContext context) {
    final closed = _chat.isClosed;
    final canSend = _chat.canSendMessages;
    final phoneBar = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.white,
      // The blue of the body goes on behind the bar and the clock.
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(ResSize.h * 75),
        child: ChatAppBar(
          driverName: widget.driverName,
          driver: widget.driver,
          rideId: widget.rideId,
          onCall: () => callTripPeer(
            context,
            rideId: widget.rideId,
            transport: widget.callTransport ?? _defaultCallTransport(),
            onSay: _showCallNotice,
          ),
        ),
      ),
      body: Builder(
        builder: (context) => MediaQuery(
          // In here the chat's own bar counts as the phone's bar; the blue
          // follows the phone's alone, or it would come down too far.
          data: MediaQuery.of(context).copyWith(
            padding: MediaQuery.paddingOf(context).copyWith(top: phoneBar),
          ),
          child: RiderBlueTop(
            // The messages end under the bar, never at the clock.
            coverStatusBar: false,
            child: Padding(
              // As high as the bar: the messages begin where they did.
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HeightShare(
                      share: 0.25,
                      child: ChatHeaderLine(text: _headerLine(context)),
                    ),
                    Expanded(
                      child: _chat.messages.isEmpty
                          ? PullEndRoom.middle(
                              child: RiderEmptyState(
                                sticker: RiderSticker.chat,
                                title: context.l10n.chatNoMessages,
                                message: context.l10n.chatEmptyBody,
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.only(bottom: 8),
                              itemCount: _chat.messages.length,
                              itemBuilder: (context, index) {
                                final message = _chat.messages[index];
                                if (message.isSystem) {
                                  return SystemMessageBubble(message: message);
                                }
                                return message.fromRider
                                    ? RiderMessageBubble(
                                        message: message,
                                        onRetry: () => _chat.retry(message),
                                      )
                                    : DriverMessageBubble(
                                        message: message,
                                        translated: _chat.translationOf(
                                          message,
                                        ),
                                        translating: _chat.isTranslating(
                                          message,
                                        ),
                                        onTranslate:
                                            _chat.options.translation &&
                                                message.messageId != null
                                            ? () => _translate(message)
                                            : null,
                                        onSeeOriginal: () =>
                                            _chat.showOriginal(message),
                                      );
                              },
                            ),
                    ),
                    // 3B job 3: at the largest text the line on top and this box
                    // are taller than a small phone together; each keeps a share of
                    // the height and scrolls inside it.
                    HeightShare(
                      share: 0.45,
                      child: Container(
                        width: double.infinity,
                        color: AppColor.white,
                        padding: EdgeInsets.fromLTRB(
                          screenHorizPadding,
                          10,
                          screenHorizPadding,
                          12,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_callNotice case final notice?) ...[
                              Container(
                                key: const ValueKey<String>('chat-call-notice'),
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: RiderLook.ink,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  notice,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              8.height,
                            ],
                            if (canSend &&
                                _chat.options.shownQuickReplies.isNotEmpty) ...[
                              ChatQuickReplies(
                                replies: _chat.options.shownQuickReplies,
                                onTap: _sendQuickReply,
                              ),
                              8.height,
                            ],
                            if (closed || !canSend) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: RiderLook.card,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Text(
                                  closed
                                      ? context.l10n.chatClosedAfterTrip
                                      : MessagesController
                                            .sendUnavailableMessage,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFF5C656C),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              8.height,
                            ],
                            SizedBox(
                              height: ResSize.h * 48,
                              child: Row(
                                children: [
                                  Expanded(
                                    // Test name for the device suite; no visual change.
                                    child: KeyedSubtree(
                                      key: const ValueKey('chat-field'),
                                      child: customTextfield(
                                        // Owner 2026-11-23 (chat v2): white, outlined.
                                        borderColor: RiderLook.fieldFrame,
                                        borderWidth: 1,
                                        textColor: AppColor.black,
                                        controller: _messageController,
                                        enabled: !closed,
                                        fontSize: 14,
                                        hint: context.l10n.chatSendHint,
                                        fillColor: Colors.white,
                                        borderRadius: 32,
                                        hintTextColor: const Color(0xFF8A909B),
                                        contentHorizPadding: 14,
                                        contentVertPadding: 14,
                                        textInputAction: MoveraKeyboard.action,
                                        onFieldSubmitted: canSend
                                            ? (_) => _send()
                                            : null,
                                        // §78 CountryRules.chat.maxLength: the server
                                        // refuses longer text (400 message_too_long).
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                            _chat.options.maxLength,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  10.width,
                                  Semantics(
                                    button: true,
                                    enabled: !closed,
                                    label: canSend
                                        ? context.l10n.chatSendSemantics
                                        : context
                                              .l10n
                                              .chatSendUnavailableSemantics,
                                    child: ExcludeSemantics(
                                      child: Material(
                                        color: canSend
                                            ? RiderLook.ink
                                            : RiderLook.softButton,
                                        shape: const CircleBorder(),
                                        child: InkWell(
                                          key: const ValueKey('chat-send'),
                                          onTap: canSend ? _send : null,
                                          customBorder: const CircleBorder(),
                                          child: SizedBox(
                                            height: ResSize.h * 48,
                                            width: ResSize.w * 48,
                                            child: Icon(
                                              Icons.arrow_upward_rounded,
                                              size: 24,
                                              color: canSend
                                                  ? Colors.white
                                                  : const Color(0xFF8A909B),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// rider-48: the app's 24-hour clock ('15:05'), as on the ride sheet,
/// not Material's 12-hour English default.
String? _messageTime(BuildContext context, DateTime? sentAt) {
  if (sentAt == null) return null;
  return L10n.formatTime(sentAt.toLocal());
}

class RiderMessageBubble extends StatelessWidget {
  const RiderMessageBubble({super.key, required this.message, this.onRetry});

  final ChatMessage message;

  /// Sends a message the server never took again (same message, same
  /// idempotency key). The bubble says so and takes the tap.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final time = _messageTime(context, message.sentAt);
    final failed = message.delivery == ChatDelivery.failed;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ResSize.w * 80,
        ResSize.h * 10,
        screenHorizPadding,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Semantics(
            button: failed && onRetry != null,
            child: InkWell(
              onTap: failed ? onRetry : null,
              borderRadius: BorderRadius.circular(14),
              // Owner 2026-11-23 (chat v2): dark, white text, the time inside.
              child: Container(
                key: ValueKey(
                  'chat-bubble-${message.messageId ?? message.localId}',
                ),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                decoration: BoxDecoration(
                  color: failed
                      ? _riderBubble.withValues(alpha: 0.55)
                      : _riderBubble,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TextWidget(
                      text: message.text,
                      color: AppColor.whiteText,
                      fontSize: 15,
                      fontWeight: fwNormal,
                    ),
                    if (!failed && time != null) ...[
                      2.height,
                      TextWidget(
                        text: time,
                        color: const Color(0xB3FFFFFF),
                        fontSize: 11.5,
                        fontWeight: fwNormal,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (failed) ...[
            5.height,
            TextWidget(
              text: context.l10n.chatNotSentRetry,
              color: const Color(0xffC62828),
              fontSize: 12,
              fontWeight: fwMedium,
            ),
          ],
        ],
      ),
    );
  }
}

/// The bubble colours of the new look (owner 2026-12-24).
const Color _riderBubble = RiderLook.ink;
const Color _driverBubble = RiderLook.card;

class DriverMessageBubble extends StatelessWidget {
  const DriverMessageBubble({
    super.key,
    required this.message,
    this.translated,
    this.translating = false,
    this.onTranslate,
    this.onSeeOriginal,
  });

  final ChatMessage message;

  /// v0.18.56 §78: the translation shown instead of the text, with a
  /// "See original" link under it.
  final String? translated;
  final bool translating;

  /// "Translate to `language`"; null when translation is off.
  final VoidCallback? onTranslate;
  final VoidCallback? onSeeOriginal;

  @override
  Widget build(BuildContext context) {
    final time = _messageTime(context, message.sentAt);
    // Contract `from: support` is Movera's support team, not the driver.
    final fromSupport = message.sender == ChatMessageSender.support;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        screenHorizPadding,
        ResSize.h * 10,
        ResSize.w * 80,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fromSupport) ...[
            TextWidget(
              text: context.l10n.chatSupportSender,
              color: const Color(0xff5C656C),
              fontSize: 12,
              fontWeight: fwMedium,
            ),
            4.height,
          ],
          Container(
            key: ValueKey(
              'chat-bubble-${message.messageId ?? message.localId}',
            ),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            decoration: const BoxDecoration(
              color: _driverBubble,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(6),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextWidget(
                  text: translated ?? message.text,
                  fontSize: 15,
                  color: RiderLook.ink,
                  fontWeight: fwNormal,
                ),
                if (time != null) ...[
                  2.height,
                  TextWidget(
                    text: time,
                    color: const Color(0xff858F94),
                    fontSize: 11.5,
                    fontWeight: fwNormal,
                  ),
                ],
              ],
            ),
          ),
          if (translated != null)
            ChatTranslateLink(
              key: ValueKey<String>('chat-see-original-${message.messageId}'),
              text: context.l10n.chatSeeOriginal,
              onTap: onSeeOriginal,
            )
          else if (onTranslate != null)
            ChatTranslateLink(
              key: ValueKey<String>('chat-translate-${message.messageId}'),
              text: context.l10n.chatTranslate,
              onTap: translating ? null : onTranslate,
            ),
        ],
      ),
    );
  }
}

class SystemMessageBubble extends StatelessWidget {
  const SystemMessageBubble({super.key, required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final time = _messageTime(context, message.sentAt);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        screenHorizPadding,
        ResSize.h * 12,
        screenHorizPadding,
        0,
      ),
      child: Semantics(
        label: context.l10n.chatSystemMessage(message.text),
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: ResSize.w * 14,
                vertical: ResSize.h * 9,
              ),
              decoration: BoxDecoration(
                color: RiderLook.card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: TextWidget(
                text: message.text,
                fontSize: 12.5,
                color: RiderLook.ink,
                fontWeight: fwMedium,
              ),
            ),
            if (time != null) ...[
              4.height,
              TextWidget(
                text: time,
                color: const Color(0xff858F94),
                fontSize: 11,
                fontWeight: fwNormal,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
